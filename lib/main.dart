import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/favorites_screen.dart';
import 'screens/history_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'services/app_update_service.dart';
import 'services/local_storage_service.dart';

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
  final ValueNotifier<String?> _externalQuery = ValueNotifier<String?>(null);

  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _storage.load();
    _updater.checkForUpdates(manual: false);
  }

  @override
  void dispose() {
    _externalQuery.dispose();
    _storage.dispose();
    _updater.dispose();
    super.dispose();
  }

  void _jumpToSearch(String query) {
    setState(() => _tabIndex = 0);
    _externalQuery.value = query;
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF14B8A6),
        brightness: Brightness.dark,
        primary: const Color(0xFF14B8A6),
        secondary: const Color(0xFF38BDF8),
        surface: const Color(0xFF141C27),
      ),
      scaffoldBackgroundColor: const Color(0xFF0C1118),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF101722),
        indicatorColor: const Color(0xFF14B8A6).withValues(alpha: 0.2),
      ),
    );

    return MaterialApp(
      title: 'دليل الدواء',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: theme,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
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
              SettingsScreen(updater: _updater),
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
                  label: 'البحث',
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
    );
  }
}
