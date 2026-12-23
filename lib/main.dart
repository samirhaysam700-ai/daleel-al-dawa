import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/doses_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/splash_screen.dart';
import 'services/ad_service.dart';
import 'services/app_update_service.dart';
import 'services/app_version.dart';
import 'services/local_storage_service.dart';
import 'services/theme_service.dart';
import 'theme/app_theme.dart';
import 'widgets/ad_banner_widget.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  AdService.initialize();
  runApp(const DaleelAlDawaApp());
}

class DaleelAlDawaApp extends StatefulWidget {
  const DaleelAlDawaApp({super.key});

  @override
  State<DaleelAlDawaApp> createState() => _DaleelAlDawaAppState();
}

class _DaleelAlDawaAppState extends State<DaleelAlDawaApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  final LocalStorageService _storage = LocalStorageService();
  final AppUpdateService _updater = AppUpdateService();
  final ThemeService _themeService = ThemeService();
  final ValueNotifier<String?> _externalQuery = ValueNotifier<String?>(null);

  bool _showSplash = true;
  bool _isUpdateDialogOpen = false;
  String? _shownAvailableVersion;
  String? _shownReadyVersion;
  DateTime? _backgroundedAt;
  int _tabIndex = 0;
  int _activeDosesCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _themeService.load();
    _storage.load();
    _updater.addListener(_maybeShowUpdateDialog);
    _updater.init();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgroundedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final bgAt = _backgroundedAt;
      _backgroundedAt = null;
      // If user left the app and came back, allow showing update prompt again
      if (bgAt != null &&
          DateTime.now().difference(bgAt) >= const Duration(seconds: 8) &&
          !_isUpdateDialogOpen) {
        _shownAvailableVersion = null;
        _shownReadyVersion = null;
      }
      _updater.checkForUpdates(manual: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _updater.removeListener(_maybeShowUpdateDialog);
    _externalQuery.dispose();
    _storage.dispose();
    _updater.dispose();
    _themeService.dispose();
    super.dispose();
  }

  void _maybeShowUpdateDialog() {
    if (_showSplash || !_updater.hasUpdate || _isUpdateDialogOpen) return;
    final ctx = _navKey.currentContext;
    if (ctx == null) return;

    final isReady = _updater.isLatestAlreadyDownloaded;
    final targetVer = isReady
        ? (_updater.readyUpdate?.versionName ?? '')
        : (_updater.availableUpdate?.versionName ??
            _updater.readyUpdate?.versionName ??
            '');
    if (targetVer.isEmpty) return;

    if (isReady) {
      if (_shownReadyVersion == targetVer) return;
      _shownReadyVersion = targetVer;
      _shownAvailableVersion = targetVer;
    } else {
      if (_updater.downloading) return;
      if (_shownAvailableVersion == targetVer) return;
      _shownAvailableVersion = targetVer;
    }

    _isUpdateDialogOpen = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final dialogCtx = _navKey.currentContext;
      if (dialogCtx == null || !mounted || !_updater.hasUpdate) {
        _isUpdateDialogOpen = false;
        return;
      }

      showDialog<void>(
        context: dialogCtx,
        barrierDismissible: true,
        builder: (dCtx) {
          final isDark = Theme.of(dCtx).brightness == Brightness.dark;
          final bg = isDark ? AppPalette.darkSurface : AppPalette.lightSurface;
          final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
          final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;

          return Directionality(
            textDirection: TextDirection.rtl,
            child: AnimatedBuilder(
              animation: _updater,
              builder: (_, __) {
                final ready = _updater.readyUpdate;
                final info = _updater.availableUpdate;
                final readyNow = _updater.isLatestAlreadyDownloaded && ready != null;
                final verLabel = readyNow
                    ? ready.versionName
                    : (info?.versionName ?? ready?.versionName ?? '');
                final notes = readyNow
                    ? (ready.releaseNotes.isNotEmpty
                        ? ready.releaseNotes
                        : (info?.releaseNotes ?? ''))
                    : (info?.releaseNotes ?? '');

                if (verLabel.isEmpty) return const SizedBox.shrink();

                return AlertDialog(
                  backgroundColor: bg,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                  title: Row(
                    children: [
                      ClipOval(
                        child: Image.asset(
                          'assets/images/app_logo_circle.png',
                          width: 42,
                          height: 42,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              readyNow ? 'التحديث جاهز للتثبيت' : 'يتوفر تحديث جديد',
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                color: textPrimary,
                              ),
                            ),
                            Text(
                              '${AppVersion.displayLabel}  ←  v$verLabel',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppPalette.primaryBlue,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (readyNow)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppPalette.pricePillBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                color: AppPalette.pricePillText,
                                size: 18,
                              ),
                              SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'تم التحميل في الخلفية — جاهز للتثبيت فورًا في أي وقت بدون إعادة تحميل',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppPalette.pricePillText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (info != null && info.hasDeltaPatch)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppPalette.pricePillBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.bolt_rounded, color: AppPalette.pricePillText, size: 18),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'تحديث ذكي موفّر للبيانات: ${info.formattedSize} فقط بدل ${info.formattedFullSize}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppPalette.pricePillText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (notes.isNotEmpty)
                        Text(
                          notes,
                          style: TextStyle(fontSize: 13.5, color: textPrimary, height: 1.55),
                        ),
                      if (_updater.downloading) ...[
                        const SizedBox(height: 14),
                        LinearProgressIndicator(
                          value: _updater.downloadProgress > 0 ? _updater.downloadProgress : null,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _updater.statusMessage ?? 'جاري التحميل في الخلفية...',
                          style: TextStyle(fontSize: 12.5, color: textMuted),
                        ),
                      ] else if (_updater.statusMessage != null &&
                          _updater.statusMessage!.contains('تعذّر')) ...[
                        const SizedBox(height: 10),
                        Text(
                          _updater.statusMessage!,
                          style: const TextStyle(fontSize: 12.5, color: AppPalette.danger),
                        ),
                      ],
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dCtx),
                      child: Text(
                        _updater.downloading ? 'إكمال في الخلفية' : 'لاحقًا',
                      ),
                    ),
                    if (!_updater.downloading)
                      FilledButton.icon(
                        onPressed: _updater.installing
                            ? null
                            : _updater.downloadOrInstallUpdate,
                        style: FilledButton.styleFrom(
                          backgroundColor: readyNow
                              ? const Color(0xFF1B8A5A)
                              : AppPalette.primaryBlue,
                          foregroundColor: Colors.white,
                        ),
                        icon: Icon(
                          readyNow
                              ? Icons.install_mobile_rounded
                              : Icons.download_rounded,
                          size: 18,
                        ),
                        label: Text(
                          readyNow
                              ? 'تثبيت الآن'
                              : (info != null && info.formattedSize.isNotEmpty
                                  ? 'تحميل في الخلفية (${info.formattedSize})'
                                  : 'تحميل في الخلفية'),
                        ),
                      ),
                  ],
                );
              },
            ),
          );
        },
      ).whenComplete(() {
        _isUpdateDialogOpen = false;
      });
    });
  }

  void _jumpToSearch(String query) {
    setState(() => _tabIndex = 0);
    _externalQuery.value = query;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _themeService,
      builder: (_, __) => MaterialApp(
        navigatorKey: _navKey,
        title: 'دليل الدواء',
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: _themeService.mode,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            child: _showSplash
                ? SplashScreen(
                    key: const ValueKey('splash'),
                    onFinished: () {
                      if (mounted) {
                        setState(() => _showSplash = false);
                        _maybeShowUpdateDialog();
                      }
                    },
                  )
                : Builder(
                    key: const ValueKey('home'),
                    builder: (homeCtx) {
                      final keyboardOpen =
                          MediaQuery.viewInsetsOf(homeCtx).bottom > 0;
                      return Scaffold(
                        extendBody: false,
                        body: IndexedStack(
                          index: _tabIndex,
                          children: [
                            SearchScreen(
                              storage: _storage,
                              externalQuery: _externalQuery,
                              onSearchAlternatives: _jumpToSearch,
                            ),
                            DosesScreen(
                              storage: _storage,
                              onActiveCountChanged: (cnt) {
                                if (mounted && cnt != _activeDosesCount) {
                                  setState(() => _activeDosesCount = cnt);
                                }
                              },
                            ),
                            SettingsScreen(
                              updater: _updater,
                              themeService: _themeService,
                            ),
                          ],
                        ),
                        bottomNavigationBar: keyboardOpen
                            ? null
                            : AnimatedBuilder(
                                animation: _updater,
                                builder: (_, __) => Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const AdBannerWidget(),
                                    NavigationBar(
                                      selectedIndex: _tabIndex,
                                      onDestinationSelected: (i) =>
                                          setState(() => _tabIndex = i),
                                      destinations: [
                                        const NavigationDestination(
                                          icon: Icon(Icons.search_rounded),
                                          label: 'الرئيسية',
                                        ),
                                        NavigationDestination(
                                          icon: Badge(
                                            isLabelVisible:
                                                _activeDosesCount > 0,
                                            backgroundColor:
                                                AppPalette.waitingAccent,
                                            label: Text('$_activeDosesCount'),
                                            child: const Icon(
                                              Icons.medication_liquid_outlined,
                                            ),
                                          ),
                                          selectedIcon: Badge(
                                            isLabelVisible:
                                                _activeDosesCount > 0,
                                            backgroundColor:
                                                AppPalette.waitingAccent,
                                            label: Text('$_activeDosesCount'),
                                            child: const Icon(
                                              Icons.medication_liquid_rounded,
                                            ),
                                          ),
                                          label: 'جرعتي',
                                        ),
                                        NavigationDestination(
                                          icon: Badge(
                                            isLabelVisible: _updater.hasUpdate,
                                            backgroundColor:
                                                _updater.hasReadyUpdate
                                                    ? AppPalette.takenAccent
                                                    : null,
                                            child: const Icon(
                                              Icons.settings_outlined,
                                            ),
                                          ),
                                          selectedIcon: Badge(
                                            isLabelVisible: _updater.hasUpdate,
                                            backgroundColor:
                                                _updater.hasReadyUpdate
                                                    ? AppPalette.takenAccent
                                                    : null,
                                            child: const Icon(
                                              Icons.settings_rounded,
                                            ),
                                          ),
                                          label: 'الإعدادات',
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }
}
