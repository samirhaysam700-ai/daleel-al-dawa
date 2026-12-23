class AppVersion {
  AppVersion._();

  static const String versionName = '2.4.0';
  static const int buildNumber = 18;
  static const String _owner = 'samirhaysam700-ai';
  static const String _repo = 'daleel-al-dawa';

  static String get displayLabel => 'v$versionName';
  static String get latestManifestEndpoint =>
      'https://github.com/$_owner/$_repo/releases/latest/download/daleel-delta-manifest.json';
  static String releaseAssetUrl(String version, String fileName) {
    final cleanVer = version.replaceFirst(RegExp(r'^[vV]'), '');
    return 'https://github.com/$_owner/$_repo/releases/download/v$cleanVer/$fileName';
  }
  static String get latestReleaseEndpoint =>
      'https://api.github.com/repos/$_owner/$_repo/releases/latest';
  static String get directDownloadLink =>
      'https://github.com/$_owner/$_repo/releases/latest/download/daleel-al-dawa-latest.apk';
}
