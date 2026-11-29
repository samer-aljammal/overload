import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/di/injector.dart';
import 'core/routing/app_router.dart';
import 'data/settings_repository.dart';
import 'core/theme/app_theme.dart';

class OverloadApp extends StatefulWidget {
  const OverloadApp({super.key});

  @override
  State<OverloadApp> createState() => _OverloadAppState();
}

class _OverloadAppState extends State<OverloadApp> {
  final _router = buildRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  final _settings = sl<SettingsRepository>();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) => _app(_settings.themeMode),
    );
  }

  Widget _app(ThemeMode mode) {
    return MaterialApp.router(
      title: 'Overload',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: mode,
      themeAnimationDuration: const Duration(milliseconds: 250),
      routerConfig: _router,
      builder: (context, child) {
        // As an iPhone home-screen web app, the home indicator sits over
        // the bottom of the page and the browser doesn't report it as a
        // safe-area inset. Reserve the space so the tab bar and the
        // "Finish workout" button stay clear of it.
        if (kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
          final mq = MediaQuery.of(context);
          final bottom = math.max(mq.padding.bottom, 20.0);
          child = MediaQuery(
            data: mq.copyWith(
              padding: mq.padding.copyWith(bottom: bottom),
              viewPadding: mq.viewPadding.copyWith(bottom: bottom),
            ),
            child: child!,
          );
        }
        final dark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Theme.of(
                  context,
                ).scaffoldBackgroundColor,
              ),
          child: child!,
        );
      },
    );
  }
}
