class AppVersion {
  AppVersion._();

  static const String versionName = '2.1.0';
  static const int buildNumber = 13;
  static const String _owner = 'samirhaysam700-ai';
  static const String _repo = 'daleel-al-dawa';

  static String get displayLabel => 'v$versionName';
  static String get latestReleaseEndpoint =>
      'https://api.github.com/repos/$_owner/$_repo/releases/latest';
  static String get directDownloadLink =>
      'https://github.com/$_owner/$_repo/releases/latest/download/daleel-al-dawa-latest.apk';
}
