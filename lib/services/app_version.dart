class AppVersion {
  AppVersion._();

  static const String versionName = '1.4.0';
  static const int buildNumber = 5;
  static const String _owner = 'samirhaysam700-ai';
  static const String _repo = 'daleel-al-dawa';

  static String get displayLabel => 'v$versionName';
  static String get latestReleaseEndpoint =>
      'https://api.github.com/repos/$_owner/$_repo/releases/latest';
}
