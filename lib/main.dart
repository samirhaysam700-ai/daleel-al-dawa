import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/favorites_screen.dart';
import 'screens/history_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/splash_screen.dart';
import 'services/app_update_service.dart';
import 'services/local_storage_service.dart';
import 'services/theme_service.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DaleelAlDawaApp());
}

class DaleelAlDawaApp extends StatefulWidget {
  const DaleelAlDawaApp({super.key});

  @override
  State<DaleelAlDawaApp> createState() => _DaleelAlDawaAppState();
}

class _DaleelAlDawaAppState extends State<DaleelAlDawaApp> {
  final LocalStorageService _storage = LocalStorageService();
  final AppUpdateService _updater = AppUpdateService();
  final ThemeService _themeService = ThemeService();
  final ValueNotifier<String?> _externalQuery = ValueNotifier<String?>(null);

  bool _showSplash = true;
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _themeService.load();
    _storage.load();
    _updater.checkForUpdates(manual: false);
  }

  @override
  void dispose() {
    _externalQuery.dispose();
    _storage.dispose();
    _updater.dispose();
    _themeService.dispose();
    super.dispose();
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
                      if (mounted) setState(() => _showSplash = false);
                    },
                  )
                : Scaffold(
                    key: const ValueKey('home'),
                    body: IndexedStack(
                      index: _tabIndex,
                      children: [
                        SearchScreen(storage: _storage, externalQuery: _externalQuery),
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
                      builder: (_, __) => NavigationBar(
                        selectedIndex: _tabIndex,
                        onDestinationSelected: (i) => setState(() => _tabIndex = i),
                        destinations: [
                          const NavigationDestination(
                            icon: Icon(Icons.search_rounded),
                            label: 'الرئيسية',
                          ),
                          const NavigationDestination(
                            icon: Icon(Icons.favorite_outline_rounded),
                            selectedIcon: Icon(Icons.favorite_rounded),
                            label: 'المفضلة',
                          ),
                          const NavigationDestination(
                            icon: Icon(Icons.history_rounded),
                            label: 'سجل البحث',
                          ),
                          NavigationDestination(
                            icon: Badge(
                              isLabelVisible: _updater.hasUpdate,
                              child: const Icon(Icons.settings_outlined),
                            ),
                            selectedIcon: Badge(
                              isLabelVisible: _updater.hasUpdate,
                              child: const Icon(Icons.settings_rounded),
                            ),
                            label: 'الإعدادات',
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
