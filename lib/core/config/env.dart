/// Public runtime configuration passed via `--dart-define`.
/// NEVER embed `service_role` or any private server key in this file.
class Env {
  const Env._();

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://yikahanyqniligjlakpd.supabase.co',
  );

  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_7ClEc8H7zMSMUt76tsP3Mw_cDFcz6g2',
  );

  static const String tmdbApiKey = String.fromEnvironment(
    'TMDB_API_KEY',
    defaultValue: '1b8a3449f6d8552fec379606753dd7b7',
  );

  static const String siteUrl = String.fromEnvironment(
    'SITE_URL',
    defaultValue: 'https://kawaihost.qzz.io',
  );

  static const String authCallbackUrl = String.fromEnvironment(
    'AUTH_CALLBACK_URL',
    defaultValue: 'cinestream://login-callback',
  );

  static const String nguoncApiBase = 'https://phim.nguonc.com/api';
  static const String kkphimApiBase = 'https://phimapi.com/phim';
  static const String tmdbApiBase = 'https://api.themoviedb.org/3';
}
