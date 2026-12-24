package io.qzz.kawaihost.cinestream

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.AudioManager
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Base64
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.min

class MainActivity : FlutterActivity() {
    private val channelName = "io.qzz.kawaihost.cinestream/device_controls"
    private val otaChannelName = "io.qzz.kawaihost.cinestream/ota_updater"
    private val mediaPickerChannelName = "io.qzz.kawaihost.cinestream/media_picker"
    private val qrChannelName = "cinestream/qr"
    private val reqPickAvatar = 4201
    private val reqScanQr = 4202
    private var pendingAvatarResult: MethodChannel.Result? = null
    private var pendingQrResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getBrightness" -> {
                        try {
                            val current = window.attributes.screenBrightness
                            val value = if (current >= 0f) {
                                current.toDouble()
                            } else {
                                Settings.System.getInt(
                                    contentResolver,
                                    Settings.System.SCREEN_BRIGHTNESS,
                                    128
                                ).toDouble() / 255.0
                            }
                            result.success(value.coerceIn(0.01, 1.0))
                        } catch (e: Exception) {
                            result.success(0.5)
                        }
                    }

                    "setBrightness" -> {
                        try {
                            val value = (call.argument<Double>("value") ?: 0.5).coerceIn(0.01, 1.0)
                            val lp = window.attributes
                            lp.screenBrightness = value.toFloat()
                            window.attributes = lp
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }

                    "resetBrightness" -> {
                        try {
                            val lp = window.attributes
                            lp.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                            window.attributes = lp
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }

                    "getVolume" -> {
                        try {
                            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                            val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                            val cur = am.getStreamVolume(AudioManager.STREAM_MUSIC)
                            result.success(cur.toDouble() / max.toDouble())
                        } catch (e: Exception) {
                            result.success(0.5)
                        }
                    }

                    "setVolume" -> {
                        try {
                            val value = (call.argument<Double>("value") ?: 0.5).coerceIn(0.0, 1.0)
                            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                            val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                            val target = (value * max).toInt().coerceIn(0, max)
                            am.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, otaChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppInfo" -> {
                        try {
                            val pkg = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                packageManager.getPackageInfo(
                                    packageName,
                                    PackageManager.PackageInfoFlags.of(0)
                                )
                            } else {
                                @Suppress("DEPRECATION")
                                packageManager.getPackageInfo(packageName, 0)
                            }
                            val versionCodeLong = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                pkg.longVersionCode
                            } else {
                                @Suppress("DEPRECATION")
                                pkg.versionCode.toLong()
                            }
                            result.success(
                                mapOf(
                                    "versionName" to (pkg.versionName ?: "1.0.2"),
                                    "versionCode" to versionCodeLong,
                                    "supportedAbis" to Build.SUPPORTED_ABIS.toList(),
                                    "cacheDir" to cacheDir.absolutePath
                                )
                            )
                        } catch (e: Exception) {
                            result.error("APP_INFO_ERROR", e.message, null)
                        }
                    }

                    "canRequestPackageInstalls" -> {
                        try {
                            val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                packageManager.canRequestPackageInstalls()
                            } else {
                                true
                            }
                            result.success(allowed)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }

                    "openInstallSettings" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                val intent = Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName")
                                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(intent)
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }

                    "installApk" -> {
                        try {
                            val path = call.argument<String>("path")
                            if (path.isNullOrBlank()) {
                                result.error("INVALID_PATH", "Đường dẫn APK trống.", null)
                                return@setMethodCallHandler
                            }
                            val file = File(path)
                            if (!file.exists() || file.length() <= 0L) {
                                result.error("FILE_NOT_FOUND", "Không tìm thấy file APK đã tải.", null)
                                return@setMethodCallHandler
                            }
                            val uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.ota.fileprovider",
                                file
                            )
                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(
                                    Intent.FLAG_ACTIVITY_NEW_TASK or
                                        Intent.FLAG_GRANT_READ_URI_PERMISSION
                                )
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("INSTALL_ERROR", e.message, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, mediaPickerChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickAndCompressAvatar" -> {
                        if (pendingAvatarResult != null) {
                            result.error("BUSY", "Đang mở bộ chọn ảnh.", null)
                            return@setMethodCallHandler
                        }
                        try {
                            pendingAvatarResult = result
                            val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                                type = "image/*"
                                addCategory(Intent.CATEGORY_OPENABLE)
                            }
                            @Suppress("DEPRECATION")
                            startActivityForResult(
                                Intent.createChooser(intent, "Chọn ảnh đại diện"),
                                reqPickAvatar
                            )
                        } catch (e: Exception) {
                            pendingAvatarResult = null
                            result.error("PICKER_ERROR", e.message, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, qrChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "scanQrCode" -> {
                        if (pendingQrResult != null) {
                            result.error("BUSY", "Đang mở trình quét QR.", null)
                            return@setMethodCallHandler
                        }
                        try {
                            pendingQrResult = result
                            val accent = call.argument<Number>("accentColor")?.toInt()
                                ?: 0xFFF5B800.toInt()
                            val intent = Intent(this, QrCameraScannerActivity::class.java).apply {
                                putExtra(QrCameraScannerActivity.EXTRA_ACCENT_COLOR, accent)
                            }
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, reqScanQr)
                        } catch (e: Exception) {
                            pendingQrResult = null
                            result.error("UNAVAILABLE", e.message ?: "QR scanner unavailable", null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == reqScanQr) {
            val pending = pendingQrResult
            pendingQrResult = null
            if (pending == null) return
            if (resultCode == Activity.RESULT_OK && data != null) {
                val mode = data.getStringExtra(QrCameraScannerActivity.EXTRA_QR_MODE)
                if (mode == QrCameraScannerActivity.MODE_MANUAL) {
                    pending.success(mapOf("status" to "manual"))
                    return
                }
                val raw = data.getStringExtra(QrCameraScannerActivity.EXTRA_QR_VALUE) ?: ""
                if (raw.isNotBlank()) {
                    pending.success(mapOf("status" to "ok", "value" to raw))
                    return
                }
            }
            pending.success(mapOf("status" to "cancelled"))
            return
        }
        if (requestCode != reqPickAvatar) return

        val pending = pendingAvatarResult
        pendingAvatarResult = null
        if (pending == null) return

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            pending.success(null)
            return
        }

        val uri = data.data!!
        Thread {
            try {
                val dataUrl = compressAvatarToDataUrl(uri)
                runOnUiThread { pending.success(dataUrl) }
            } catch (e: Exception) {
                runOnUiThread {
                    pending.error("COMPRESS_ERROR", e.message ?: "Không xử lý được ảnh.", null)
                }
            }
        }.start()
    }

    private fun compressAvatarToDataUrl(uri: Uri): String {
        val orientation = try {
            contentResolver.openInputStream(uri)?.use { stream ->
                val exif = ExifInterface(stream)
                exif.getAttributeInt(
                    ExifInterface.TAG_ORIENTATION,
                    ExifInterface.ORIENTATION_NORMAL
                )
            } ?: ExifInterface.ORIENTATION_NORMAL
        } catch (_: Exception) {
            ExifInterface.ORIENTATION_NORMAL
        }

        val decoded = contentResolver.openInputStream(uri)?.use { stream ->
            BitmapFactory.decodeStream(stream)
        } ?: throw IllegalStateException("Không thể đọc dữ liệu ảnh.")

        var oriented: Bitmap = decoded
        try {
            val matrix = Matrix()
            when (orientation) {
                ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
                ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
                ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.postScale(-1f, 1f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.postScale(1f, -1f)
            }
            if (!matrix.isIdentity) {
                oriented = Bitmap.createBitmap(
                    decoded,
                    0,
                    0,
                    decoded.width,
                    decoded.height,
                    matrix,
                    true
                )
                if (oriented != decoded) decoded.recycle()
            }

            val size = min(oriented.width, oriented.height).coerceAtLeast(1)
            val offsetX = (oriented.width - size) / 2
            val offsetY = (oriented.height - size) / 2
            val cropped = Bitmap.createBitmap(oriented, offsetX, offsetY, size, size)
            if (cropped != oriented) oriented.recycle()

            val scaled = Bitmap.createScaledBitmap(cropped, 96, 96, true)
            if (scaled != cropped) cropped.recycle()

            try {
                val webpStream = ByteArrayOutputStream()
                val webpFormat = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    Bitmap.CompressFormat.WEBP_LOSSY
                } else {
                    @Suppress("DEPRECATION")
                    Bitmap.CompressFormat.WEBP
                }
                val okWebp = scaled.compress(webpFormat, 82, webpStream)
                var bytes = webpStream.toByteArray()
                var mime = "image/webp"

                if (!okWebp || bytes.isEmpty() || bytes.size > 24 * 1024) {
                    val jpgStream = ByteArrayOutputStream()
                    scaled.compress(Bitmap.CompressFormat.JPEG, 82, jpgStream)
                    bytes = jpgStream.toByteArray()
                    mime = "image/jpeg"
                }

                val b64 = Base64.encodeToString(bytes, Base64.NO_WRAP)
                return "data:$mime;base64,$b64"
            } finally {
                scaled.recycle()
            }
        } catch (e: Exception) {
            if (!oriented.isRecycled) oriented.recycle()
            throw e
        }
    }
}
