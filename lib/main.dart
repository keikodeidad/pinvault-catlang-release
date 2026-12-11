import 'package:material_ui/material_ui.dart';

import 'core/app_scope.dart';
import 'core/app_state.dart';
import 'core/theme.dart';
import 'screens/downloads_screen.dart';
import 'screens/networks_screen.dart';
import 'screens/pinterest_screen.dart';
import 'screens/settings_screen.dart';
import 'widgets/common.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PinvaultApp());
}

class PinvaultApp extends StatefulWidget {
  const PinvaultApp({super.key});

  @override
  State<PinvaultApp> createState() => _PinvaultAppState();
}

class _PinvaultAppState extends State<PinvaultApp> {
  final app = AppState();

  @override
  void initState() {
    super.initState();
    app.init();
  }

  @override
  void dispose() {
    app.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        return AppScope(
          state: app,
          child: MaterialApp(
            title: 'Pinvault+',
            debugShowCheckedModeBanner: false,
            theme: PinvaultTheme.light(),
            darkTheme: PinvaultTheme.dark(),
            themeMode: themeModeFrom(app.settings.themeMode),
            home: const AppShell(),
          ),
        );
      },
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _lastNotice = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (app.noticeId == _lastNotice) return;
    _lastNotice = app.noticeId;
    final message = app.notice;
    if (message == null || message.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showPinSnack(context, message);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      body: IndexedStack(
        index: app.tabIndex,
        children: const [
          PinterestScreen(),
          NetworksScreen(),
          DownloadsScreen(),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: app.tabIndex,
        onDestinationSelected: app.setTab,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.push_pin_outlined),
            selectedIcon: Icon(Icons.push_pin_rounded),
            label: 'Pinterest',
          ),
          const NavigationDestination(
            icon: Icon(Icons.hub_outlined),
            selectedIcon: Icon(Icons.hub_rounded),
            label: 'Redes',
          ),
          NavigationDestination(
            icon: _BadgeIcon(
              count: app.activeJobs.length,
              icon: const Icon(Icons.download_outlined),
            ),
            selectedIcon: _BadgeIcon(
              count: app.activeJobs.length,
              icon: const Icon(Icons.download_rounded),
            ),
            label: 'Descargas',
          ),
          const NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune_rounded),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
}

class _BadgeIcon extends StatelessWidget {
  const _BadgeIcon({required this.count, required this.icon});

  final int count;
  final Widget icon;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return icon;
    return Badge(
      label: Text('$count'),
      child: icon,
    );
  }
}
