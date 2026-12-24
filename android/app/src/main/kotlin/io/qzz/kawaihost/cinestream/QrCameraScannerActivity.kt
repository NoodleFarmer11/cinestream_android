package io.qzz.kawaihost.cinestream

import android.Manifest
import android.animation.ValueAnimator
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.ScaleGestureDetector
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.view.animation.AccelerateDecelerateInterpolator
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.ExperimentalGetImage
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import com.google.mlkit.vision.barcode.BarcodeScanner
import com.google.mlkit.vision.barcode.BarcodeScannerOptions
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.common.InputImage
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.min

class QrCameraScannerActivity : ComponentActivity() {

    companion object {
        const val EXTRA_ACCENT_COLOR = "accentColor"
        const val EXTRA_QR_VALUE = "qr_value"
        const val EXTRA_QR_MODE = "qr_mode"
        const val MODE_MANUAL = "manual"
        private const val DEFAULT_ACCENT = 0xFFF5B800.toInt()
    }

    private lateinit var previewView: PreviewView
    private lateinit var overlayView: QrOverlayView
    private lateinit var topBar: LinearLayout
    private lateinit var bottomBar: LinearLayout
    private lateinit var permissionOverlay: LinearLayout
    private lateinit var torchBtn: TextView

    private lateinit var cameraExecutor: ExecutorService
    private lateinit var barcodeScanner: BarcodeScanner
    private var cameraProvider: ProcessCameraProvider? = null
    private var activeCamera: Camera? = null

    private var accentColor: Int = DEFAULT_ACCENT
    private var lensFacing: Int = CameraSelector.LENS_FACING_BACK
    private var torchEnabled: Boolean = false
    private val hasDeliveredResult = AtomicBoolean(false)

    private val cameraPermissionLauncher = registerForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (granted) {
            permissionOverlay.visibility = View.GONE
            overlayView.visibility = View.VISIBLE
            startCamera()
        } else {
            showPermissionDeniedUi()
        }
    }

    private val pickImageLauncher = registerForActivityResult(
        ActivityResultContracts.GetContent()
    ) { uri: Uri? ->
        if (uri != null) {
            decodeQrFromImageUri(uri)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        accentColor = intent.getIntExtra(EXTRA_ACCENT_COLOR, DEFAULT_ACCENT)

        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        cameraExecutor = Executors.newSingleThreadExecutor()
        val scannerOptions = BarcodeScannerOptions.Builder()
            .setBarcodeFormats(Barcode.FORMAT_QR_CODE)
            .build()
        barcodeScanner = BarcodeScanning.getClient(scannerOptions)

        buildUi()
        setupTouchGestures()

        if (hasCameraPermission()) {
            permissionOverlay.visibility = View.GONE
            startCamera()
        } else {
            cameraPermissionLauncher.launch(Manifest.permission.CAMERA)
        }
    }

    private fun hasCameraPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.CAMERA
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun dp(value: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).toInt()
    }

    private fun buildPillDrawable(fillColor: Int, strokeColor: Int = Color.TRANSPARENT, strokeDp: Int = 0): GradientDrawable {
        return GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = dp(999).toFloat()
            setColor(fillColor)
            if (strokeDp > 0) setStroke(dp(strokeDp), strokeColor)
        }
    }

    private fun buildRoundedDrawable(fillColor: Int, radiusDp: Int, strokeColor: Int = Color.TRANSPARENT, strokeDp: Int = 0): GradientDrawable {
        return GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = dp(radiusDp).toFloat()
            setColor(fillColor)
            if (strokeDp > 0) setStroke(dp(strokeDp), strokeColor)
        }
    }

    private fun buildActionButton(label: String, emphasized: Boolean = false, onClick: () -> Unit): TextView {
        val bg = if (emphasized) accentColor else 0x33FFFFFF
        val fg = if (emphasized) contrastInk(accentColor) else Color.WHITE
        val border = if (emphasized) Color.TRANSPARENT else 0x44FFFFFF
        return TextView(this).apply {
            text = label
            setTextColor(fg)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            gravity = Gravity.CENTER
            setPadding(dp(12), dp(10), dp(12), dp(10))
            background = buildPillDrawable(bg, border, if (emphasized) 0 else 1)
            setOnClickListener { onClick() }
        }
    }

    private fun contrastInk(color: Int): Int {
        val r = Color.red(color) * 0.299
        val g = Color.green(color) * 0.587
        val b = Color.blue(color) * 0.114
        return if (r + g + b > 160) 0xFF10131A.toInt() else Color.WHITE
    }

    private fun buildUi() {
        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.BLACK)
        }

        previewView = PreviewView(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
            implementationMode = PreviewView.ImplementationMode.COMPATIBLE
            scaleType = PreviewView.ScaleType.FILL_CENTER
        }
        root.addView(previewView)

        overlayView = QrOverlayView(this, accentColor).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        }
        root.addView(overlayView)

        // Top Bar
        topBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(16), dp(16), dp(16), dp(12))
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.TOP
            )
        }

        val closeBtn = TextView(this).apply {
            text = "×"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 26f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            gravity = Gravity.CENTER
            background = buildPillDrawable(0x88141824.toInt(), 0x44FFFFFF, 1)
            layoutParams = LinearLayout.LayoutParams(dp(42), dp(42))
            setOnClickListener {
                setResult(Activity.RESULT_CANCELED)
                finish()
            }
        }
        topBar.addView(closeBtn)

        val titleWrap = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(12), 0, 0, 0)
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val titleTv = TextView(this).apply {
            text = "Quét mã QR Watch Together™"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        val subtitleTv = TextView(this).apply {
            text = "Đưa mã QR phòng vào khung hình"
            setTextColor(0xCCFFFFFF.toInt())
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
        }
        titleWrap.addView(titleTv)
        titleWrap.addView(subtitleTv)
        topBar.addView(titleWrap)
        root.addView(topBar)

        // Bottom Glass Controls
        bottomBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(dp(12), dp(12), dp(12), dp(12))
            background = buildRoundedDrawable(0xCC111622.toInt(), 24, 0x33FFFFFF, 1)
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM
            ).apply {
                leftMargin = dp(16)
                rightMargin = dp(16)
                bottomMargin = dp(20)
            }
        }

        torchBtn = buildActionButton("Đèn pin") { toggleTorch() }
        val flipBtn = buildActionButton("Đổi cam") { flipCamera() }
        val galleryBtn = buildActionButton("Ảnh QR") { pickImageLauncher.launch("image/*") }
        val manualBtn = buildActionButton("Nhập mã", emphasized = true) { deliverManualFallback() }

        val btns = listOf(torchBtn, flipBtn, galleryBtn, manualBtn)
        btns.forEachIndexed { idx, btn ->
            val lp = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            if (idx > 0) lp.leftMargin = dp(8)
            btn.layoutParams = lp
            bottomBar.addView(btn)
        }
        root.addView(bottomBar)

        // Permission Denied Overlay
        permissionOverlay = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(0xFF0E121B.toInt())
            setPadding(dp(28), dp(28), dp(28), dp(28))
            visibility = View.GONE
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        }

        val permTitle = TextView(this).apply {
            text = "Cần quyền truy cập Camera"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 19f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            gravity = Gravity.CENTER
        }
        val permDesc = TextView(this).apply {
            text = "Cho phép CineStream sử dụng camera để quét trực tiếp mã QR phòng Watch Together™ từ màn hình web hoặc bạn bè."
            setTextColor(0xB3FFFFFF.toInt())
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13.5f)
            gravity = Gravity.CENTER
            setPadding(0, dp(10), 0, dp(24))
        }
        val grantBtn = buildActionButton("Cấp quyền Camera", emphasized = true) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                !shouldShowRequestPermissionRationale(Manifest.permission.CAMERA)
            ) {
                try {
                    val intent = Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", packageName, null)
                    )
                    startActivity(intent)
                } catch (_: Exception) {
                    cameraPermissionLauncher.launch(Manifest.permission.CAMERA)
                }
            } else {
                cameraPermissionLauncher.launch(Manifest.permission.CAMERA)
            }
        }.apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(46)
            )
        }
        val pickBtn = buildActionButton("Chọn ảnh mã QR") {
            pickImageLauncher.launch("image/*")
        }.apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(44)
            ).apply { topMargin = dp(10) }
        }
        val manualPermBtn = buildActionButton("Nhập mã thủ công") {
            deliverManualFallback()
        }.apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(44)
            ).apply { topMargin = dp(10) }
        }
        val backPermBtn = buildActionButton("Đóng") {
            setResult(Activity.RESULT_CANCELED)
            finish()
        }.apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(42)
            ).apply { topMargin = dp(10) }
        }

        permissionOverlay.addView(permTitle)
        permissionOverlay.addView(permDesc)
        permissionOverlay.addView(grantBtn)
        permissionOverlay.addView(pickBtn)
        permissionOverlay.addView(manualPermBtn)
        permissionOverlay.addView(backPermBtn)
        root.addView(permissionOverlay)

        // Apply safe-area insets for status bar & gesture navigation bar
        ViewCompat.setOnApplyWindowInsetsListener(root) { _, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars())
            topBar.setPadding(dp(16), bars.top + dp(12), dp(16), dp(12))
            val lp = bottomBar.layoutParams as FrameLayout.LayoutParams
            lp.bottomMargin = bars.bottom + dp(16)
            bottomBar.layoutParams = lp
            insets
        }

        setContentView(root)
    }

    private fun setupTouchGestures() {
        val scaleDetector = ScaleGestureDetector(
            this,
            object : ScaleGestureDetector.SimpleOnScaleGestureListener() {
                override fun onScale(detector: ScaleGestureDetector): Boolean {
                    val cam = activeCamera ?: return false
                    val currentZoom = cam.cameraInfo.zoomState.value?.zoomRatio ?: 1f
                    val minZoom = cam.cameraInfo.zoomState.value?.minZoomRatio ?: 1f
                    val maxZoom = cam.cameraInfo.zoomState.value?.maxZoomRatio ?: 4f
                    val nextZoom = (currentZoom * detector.scaleFactor).coerceIn(minZoom, maxZoom)
                    cam.cameraControl.setZoomRatio(nextZoom)
                    return true
                }
            }
        )

        previewView.setOnTouchListener { v, event ->
            scaleDetector.onTouchEvent(event)
            if (event.action == MotionEvent.ACTION_UP && !scaleDetector.isInProgress) {
                v.performClick()
                val cam = activeCamera ?: return@setOnTouchListener true
                try {
                    val factory = previewView.meteringPointFactory
                    val point = factory.createPoint(event.x, event.y)
                    val action = FocusMeteringAction.Builder(point, FocusMeteringAction.FLAG_AF)
                        .setAutoCancelDuration(3, TimeUnit.SECONDS)
                        .build()
                    cam.cameraControl.startFocusAndMetering(action)
                } catch (_: Exception) {
                    // ignore focus metering errors on unsupported sensors
                }
            }
            true
        }
    }

    private fun showPermissionDeniedUi() {
        overlayView.visibility = View.GONE
        permissionOverlay.visibility = View.VISIBLE
    }

    private fun startCamera() {
        val providerFuture = ProcessCameraProvider.getInstance(this)
        providerFuture.addListener({
            try {
                val provider = providerFuture.get()
                cameraProvider = provider
                bindCameraUseCases(provider)
            } catch (e: Exception) {
                Toast.makeText(
                    this,
                    "Không khởi động được camera. Bạn có thể chọn ảnh hoặc nhập mã.",
                    Toast.LENGTH_SHORT
                ).show()
            }
        }, ContextCompat.getMainExecutor(this))
    }

    private fun bindCameraUseCases(provider: ProcessCameraProvider) {
        provider.unbindAll()

        val selector = CameraSelector.Builder()
            .requireLensFacing(lensFacing)
            .build()

        if (!provider.hasCamera(selector)) {
            val fallbackFacing = if (lensFacing == CameraSelector.LENS_FACING_BACK) {
                CameraSelector.LENS_FACING_FRONT
            } else {
                CameraSelector.LENS_FACING_BACK
            }
            val fallbackSelector = CameraSelector.Builder().requireLensFacing(fallbackFacing).build()
            if (!provider.hasCamera(fallbackSelector)) {
                Toast.makeText(this, "Thiết bị không có camera khả dụng.", Toast.LENGTH_SHORT).show()
                return
            }
            lensFacing = fallbackFacing
        }

        val effectiveSelector = CameraSelector.Builder()
            .requireLensFacing(lensFacing)
            .build()

        val preview = Preview.Builder().build().also {
            it.surfaceProvider = previewView.surfaceProvider
        }

        val analysis = ImageAnalysis.Builder()
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .build()

        analysis.setAnalyzer(cameraExecutor) { imageProxy ->
            processImageProxy(imageProxy)
        }

        try {
            val camera = provider.bindToLifecycle(this, effectiveSelector, preview, analysis)
            activeCamera = camera
            torchEnabled = false
            updateTorchButtonState()
        } catch (e: Exception) {
            Toast.makeText(this, "Lỗi gắn kết camera: ${e.message}", Toast.LENGTH_SHORT).show()
        }
    }

    @ExperimentalGetImage
    private fun processImageProxy(imageProxy: ImageProxy) {
        if (hasDeliveredResult.get()) {
            imageProxy.close()
            return
        }
        val mediaImage = imageProxy.image
        if (mediaImage == null) {
            imageProxy.close()
            return
        }
        val inputImage = InputImage.fromMediaImage(mediaImage, imageProxy.imageInfo.rotationDegrees)
        barcodeScanner.process(inputImage)
            .addOnSuccessListener { barcodes ->
                val raw = barcodes.firstOrNull { !it.rawValue.isNullOrBlank() }?.rawValue
                if (!raw.isNullOrBlank()) {
                    deliverQrResult(raw)
                }
            }
            .addOnCompleteListener {
                imageProxy.close()
            }
    }

    private fun decodeQrFromImageUri(uri: Uri) {
        try {
            val image = InputImage.fromFilePath(this, uri)
            barcodeScanner.process(image)
                .addOnSuccessListener { barcodes ->
                    val raw = barcodes.firstOrNull { !it.rawValue.isNullOrBlank() }?.rawValue
                    if (!raw.isNullOrBlank()) {
                        deliverQrResult(raw)
                    } else {
                        Toast.makeText(
                            this,
                            "Không tìm thấy mã QR trong ảnh này.",
                            Toast.LENGTH_SHORT
                        ).show()
                    }
                }
                .addOnFailureListener {
                    Toast.makeText(
                        this,
                        "Không đọc được mã QR từ ảnh đã chọn.",
                        Toast.LENGTH_SHORT
                    ).show()
                }
        } catch (_: Exception) {
            Toast.makeText(this, "Không mở được tệp ảnh đã chọn.", Toast.LENGTH_SHORT).show()
        }
    }

    private fun toggleTorch() {
        val cam = activeCamera ?: return
        if (!cam.cameraInfo.hasFlashUnit()) {
            Toast.makeText(this, "Camera hiện tại không hỗ trợ đèn pin.", Toast.LENGTH_SHORT).show()
            return
        }
        torchEnabled = !torchEnabled
        cam.cameraControl.enableTorch(torchEnabled)
        updateTorchButtonState()
    }

    private fun updateTorchButtonState() {
        val hasFlash = activeCamera?.cameraInfo?.hasFlashUnit() == true
        torchBtn.alpha = if (hasFlash) 1f else 0.45f
        torchBtn.text = if (torchEnabled) "Tắt đèn" else "Đèn pin"
        if (torchEnabled && hasFlash) {
            torchBtn.background = buildPillDrawable(accentColor)
            torchBtn.setTextColor(contrastInk(accentColor))
        } else {
            torchBtn.background = buildPillDrawable(0x33FFFFFF, 0x44FFFFFF, 1)
            torchBtn.setTextColor(Color.WHITE)
        }
    }

    private fun flipCamera() {
        lensFacing = if (lensFacing == CameraSelector.LENS_FACING_BACK) {
            CameraSelector.LENS_FACING_FRONT
        } else {
            CameraSelector.LENS_FACING_BACK
        }
        cameraProvider?.let { bindCameraUseCases(it) }
    }

    private fun deliverQrResult(rawValue: String) {
        if (!hasDeliveredResult.compareAndSet(false, true)) return
        runOnUiThread {
            previewView.performHapticFeedback(HapticFeedbackConstants.CONFIRM)
            val data = Intent().putExtra(EXTRA_QR_VALUE, rawValue)
            setResult(Activity.RESULT_OK, data)
            finish()
        }
    }

    private fun deliverManualFallback() {
        if (!hasDeliveredResult.compareAndSet(false, true)) return
        val data = Intent().putExtra(EXTRA_QR_MODE, MODE_MANUAL)
        setResult(Activity.RESULT_OK, data)
        finish()
    }

    override fun onResume() {
        super.onResume()
        if (hasCameraPermission() && permissionOverlay.visibility == View.VISIBLE) {
            permissionOverlay.visibility = View.GONE
            overlayView.visibility = View.VISIBLE
            startCamera()
        }
    }

    override fun onDestroy() {
        try {
            cameraProvider?.unbindAll()
        } catch (_: Exception) {
        }
        try {
            barcodeScanner.close()
        } catch (_: Exception) {
        }
        cameraExecutor.shutdown()
        super.onDestroy()
    }

    private class QrOverlayView(context: Context, private val accent: Int) : View(context) {
        private val scrimPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = 0x9E06080E.toInt()
        }
        private val clearPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            xfermode = PorterDuffXfermode(PorterDuff.Mode.CLEAR)
        }
        private val frameBorderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = 0x66FFFFFF
            style = Paint.Style.STROKE
            strokeWidth = 2f
        }
        private val cornerPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = accent
            style = Paint.Style.STROKE
            strokeWidth = TypedValue.applyDimension(
                TypedValue.COMPLEX_UNIT_DIP, 4f, resources.displayMetrics
            )
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }
        private val beamPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = accent
            style = Paint.Style.FILL
        }
        private val beamGlowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(72, Color.red(accent), Color.green(accent), Color.blue(accent))
            style = Paint.Style.FILL
        }

        private val holeRect = RectF()
        private val cornerPath = Path()
        private var beamProgress = 0f
        private val animator = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = 1800L
            repeatCount = ValueAnimator.INFINITE
            repeatMode = ValueAnimator.REVERSE
            interpolator = AccelerateDecelerateInterpolator()
            addUpdateListener {
                beamProgress = it.animatedValue as Float
                invalidate()
            }
        }

        init {
            setLayerType(LAYER_TYPE_SOFTWARE, null)
        }

        override fun onAttachedToWindow() {
            super.onAttachedToWindow()
            animator.start()
        }

        override fun onDetachedFromWindow() {
            animator.cancel()
            super.onDetachedFromWindow()
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val w = width.toFloat()
            val h = height.toFloat()
            val boxSize = min(w, h) * 0.66f
            val left = (w - boxSize) / 2f
            val top = (h - boxSize) * 0.45f
            val cornerRadius = TypedValue.applyDimension(
                TypedValue.COMPLEX_UNIT_DIP, 22f, resources.displayMetrics
            )
            holeRect.set(left, top, left + boxSize, top + boxSize)

            // Scrim + cutout
            canvas.drawRect(0f, 0f, w, h, scrimPaint)
            canvas.drawRoundRect(holeRect, cornerRadius, cornerRadius, clearPaint)
            canvas.drawRoundRect(holeRect, cornerRadius, cornerRadius, frameBorderPaint)

            // Corner brackets
            val arm = boxSize * 0.14f
            val r = cornerRadius
            cornerPath.reset()
            // Top-left
            cornerPath.moveTo(left, top + arm)
            cornerPath.lineTo(left, top + r)
            cornerPath.quadTo(left, top, left + r, top)
            cornerPath.lineTo(left + arm, top)
            // Top-right
            cornerPath.moveTo(left + boxSize - arm, top)
            cornerPath.lineTo(left + boxSize - r, top)
            cornerPath.quadTo(left + boxSize, top, left + boxSize, top + r)
            cornerPath.lineTo(left + boxSize, top + arm)
            // Bottom-left
            cornerPath.moveTo(left, top + boxSize - arm)
            cornerPath.lineTo(left, top + boxSize - r)
            cornerPath.quadTo(left, top + boxSize, left + r, top + boxSize)
            cornerPath.lineTo(left + arm, top + boxSize)
            // Bottom-right
            cornerPath.moveTo(left + boxSize - arm, top + boxSize)
            cornerPath.lineTo(left + boxSize - r, top + boxSize)
            cornerPath.quadTo(left + boxSize, top + boxSize, left + boxSize, top + boxSize - r)
            cornerPath.lineTo(left + boxSize, top + boxSize - arm)
            canvas.drawPath(cornerPath, cornerPaint)

            // Scanning laser beam inside cutout
            val pad = dpF(16f)
            val beamY = top + pad + beamProgress * (boxSize - pad * 2f)
            val glowH = dpF(14f)
            canvas.drawRoundRect(
                left + pad,
                beamY - glowH / 2f,
                left + boxSize - pad,
                beamY + glowH / 2f,
                glowH,
                glowH,
                beamGlowPaint
            )
            val lineH = dpF(3f)
            canvas.drawRoundRect(
                left + pad,
                beamY - lineH / 2f,
                left + boxSize - pad,
                beamY + lineH / 2f,
                lineH,
                lineH,
                beamPaint
            )
        }

        private fun dpF(value: Float): Float {
            return TypedValue.applyDimension(
                TypedValue.COMPLEX_UNIT_DIP,
                value,
                resources.displayMetrics
            )
        }
    }
}
