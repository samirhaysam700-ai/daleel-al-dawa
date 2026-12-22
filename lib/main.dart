import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/doses_screen.dart';
import 'screens/favorites_screen.dart';
import 'screens/history_screen.dart';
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
  bool _updateDialogShown = false;
  bool _readyDialogShown = false;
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
    if (state == AppLifecycleState.resumed) {
      _updater.syncNativeState();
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
    if (_showSplash || !_updater.hasUpdate) return;
    final ctx = _navKey.currentContext;
    if (ctx == null) return;

    // If a background download just finished, show the "Ready to install" dialog once!
    final isReady = _updater.isLatestAlreadyDownloaded;
    if (isReady) {
      if (_readyDialogShown) return;
      _readyDialogShown = true;
      _updateDialogShown = true;
    } else {
      // When auto-background download is actively downloading silently, don't interrupt
      // the user with a modal dialog; wait until it finishes downloading!
      if (_updater.downloading) return;
      if (_updateDialogShown) return;
      _updateDialogShown = true;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final dialogCtx = _navKey.currentContext;
      if (dialogCtx == null || !mounted || !_updater.hasUpdate) return;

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
                      ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: Image.asset(
                          'assets/images/app_logo.png',
                          width: 40,
                          height: 40,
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
      );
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
                : Scaffold(
                    key: const ValueKey('home'),
                    body: IndexedStack(
                      index: _tabIndex,
                      children: [
                        SearchScreen(storage: _storage, externalQuery: _externalQuery),
                        DosesScreen(
                          storage: _storage,
                          onActiveCountChanged: (cnt) {
                            if (mounted && cnt != _activeDosesCount) {
                              setState(() => _activeDosesCount = cnt);
                            }
                          },
                        ),
                        FavoritesScreen(
                          storage: _storage,
                          onSearchAlternatives: _jumpToSearch,
                        ),
                        HistoryScreen(
                          storage: _storage,
                          onSelectQuery: _jumpToSearch,
                        ),
                        SettingsScreen(
                          updater: _updater,
                          themeService: _themeService,
                        ),
                      ],
                    ),
                    bottomNavigationBar: AnimatedBuilder(
                      animation: _updater,
                      builder: (_, __) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const AdBannerWidget(),
                          NavigationBar(
                            selectedIndex: _tabIndex,
                            onDestinationSelected: (i) => setState(() => _tabIndex = i),
                            destinations: [
                              const NavigationDestination(
                                icon: Icon(Icons.search_rounded),
                                label: 'الرئيسية',
                              ),
                              NavigationDestination(
                                icon: Badge(
                                  isLabelVisible: _activeDosesCount > 0,
                                  backgroundColor: AppPalette.waitingAccent,
                                  label: Text('$_activeDosesCount'),
                                  child: const Icon(Icons.medication_liquid_outlined),
                                ),
                                selectedIcon: Badge(
                                  isLabelVisible: _activeDosesCount > 0,
                                  backgroundColor: AppPalette.waitingAccent,
                                  label: Text('$_activeDosesCount'),
                                  child: const Icon(Icons.medication_liquid_rounded),
                                ),
                                label: 'جرعتي',
                              ),
                              const NavigationDestination(
                                icon: Icon(Icons.favorite_outline_rounded),
                                selectedIcon: Icon(Icons.favorite_rounded),
                                label: 'المفضلة',
                              ),
                              const NavigationDestination(
                                icon: Icon(Icons.history_rounded),
                                label: 'السجل',
                              ),
                              NavigationDestination(
                                icon: Badge(
                                  isLabelVisible: _updater.hasUpdate,
                                  backgroundColor: _updater.hasReadyUpdate
                                      ? AppPalette.takenAccent
                                      : null,
                                  child: const Icon(Icons.settings_outlined),
                                ),
                                selectedIcon: Badge(
                                  isLabelVisible: _updater.hasUpdate,
                                  backgroundColor: _updater.hasReadyUpdate
                                      ? AppPalette.takenAccent
                                      : null,
                                  child: const Icon(Icons.settings_rounded),
                                ),
                                label: 'الإعدادات',
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
