import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/theme_registry.dart';
import '../features/levels/progress_cubit.dart';
import '../features/settings/application/settings_cubit.dart';
import '../features/settings/data/settings_repository.dart';
import '../features/store/application/entitlement_cubit.dart';
import 'app_services.dart';
import 'routes.dart';

class MergePathApp extends StatelessWidget {
  const MergePathApp({
    super.key,
    required this.services,
    this.initialRoute = Routes.splash,
  });

  final AppServices services;
  final String initialRoute;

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
            ),
          ),
          BlocProvider(create: (_) => ProgressCubit(services.progress)),
          BlocProvider(
            create: (_) => EntitlementCubit(
              repository: services.entitlements,
              store: services.storeService,
            )..loadPrice(),
          ),
        ],
        child: BlocSelector<SettingsCubit, AppSettings, String>(
          selector: (s) => s.themeId,
          builder: (context, themeId) {
            final theme = ThemeRegistry.byId(themeId);
            return GameThemeScope(
              theme: theme,
              child: MaterialApp(
                title: 'Merge Path',
                debugShowCheckedModeBanner: false,
                theme: buildAppTheme(theme),
                initialRoute: initialRoute,
                onGenerateRoute: Routes.generate,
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
