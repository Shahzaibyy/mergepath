import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/theme_registry.dart';
import '../features/levels/progress_cubit.dart';
import '../features/settings/application/settings_cubit.dart';
import '../features/settings/data/settings_repository.dart';
import 'app_services.dart';
import 'routes.dart';

/// Clears snackbars whenever the visible screen changes, so a message from
/// one screen never sits on top of another (e.g. over the game buttons).
/// Dialogs and sheets don't count: they sit above the same screen.
class SnackBarJanitor extends NavigatorObserver {
  SnackBarJanitor(this.messenger);
  final GlobalKey<ScaffoldMessengerState> messenger;

  void _clear(Route<dynamic>? a, Route<dynamic>? b) {
    if (a is PageRoute || b is PageRoute) {
      messenger.currentState?.clearSnackBars();
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _clear(route, null);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _clear(route, null);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _clear(newRoute, oldRoute);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _clear(route, null);
}

class MergePathApp extends StatefulWidget {
  const MergePathApp({
    super.key,
    required this.services,
    this.initialRoute = Routes.splash,
  });

  final AppServices services;
  final String initialRoute;

  @override
  State<MergePathApp> createState() => _MergePathAppState();
}

class _MergePathAppState extends State<MergePathApp> {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  late final _janitor = SnackBarJanitor(_messenger);

  AppServices get services => widget.services;

  @override
  Widget build(BuildContext context) {
    return RepositoryProvider.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider(
            create: (_) => SettingsCubit(
              repository: services.settings,
              audio: services.audio,
              haptics: services.haptics,
              voice: services.voice,
            ),
          ),
          BlocProvider(create: (_) => ProgressCubit(services.progress)),
        ],
        child: BlocSelector<SettingsCubit, AppSettings, String>(
          selector: (s) => s.themeId,
          builder: (context, themeId) {
            final theme = ThemeRegistry.byId(themeId);
            return GameThemeScope(
              theme: theme,
              child: MaterialApp(
                title: 'Kingtile',
                debugShowCheckedModeBanner: false,
                theme: buildAppTheme(theme),
                initialRoute: widget.initialRoute,
                onGenerateRoute: Routes.generate,
                scaffoldMessengerKey: _messenger,
                navigatorObservers: [_janitor],
                builder: (context, child) =>
                    GameThemeScope(theme: theme, child: child!),
              ),
            );
          },
        ),
      ),
    );
  }
}
