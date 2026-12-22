import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'providers/auth_provider.dart';
import 'providers/detection_provider.dart';
import 'providers/locale_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/youtube_provider.dart';
import 'screens/splash_screen.dart';
import 'widgets/theme_transition_overlay.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  final themeProvider = ThemeProvider();
  final localeProvider = LocaleProvider();
  final youtubeProvider = YoutubeProvider();
  await Future.wait([
    themeProvider.loadTheme(),
    localeProvider.loadLocale(),
    youtubeProvider.loadDownloads(),
  ]);

  runApp(
    HelmetPlateApp(
      themeProvider: themeProvider,
      localeProvider: localeProvider,
      youtubeProvider: youtubeProvider,
    ),
  );
}

class HelmetPlateApp extends StatefulWidget {
  final ThemeProvider? themeProvider;
  final LocaleProvider? localeProvider;
  final YoutubeProvider? youtubeProvider;

  const HelmetPlateApp({
    super.key,
    this.themeProvider,
    this.localeProvider,
    this.youtubeProvider,
  });

  @override
  State<HelmetPlateApp> createState() => _HelmetPlateAppState();
}

class _HelmetPlateAppState extends State<HelmetPlateApp> {
  late final ThemeProvider _themeProvider =
      widget.themeProvider ?? ThemeProvider();
  late final LocaleProvider _localeProvider =
      widget.localeProvider ?? LocaleProvider();
  late final YoutubeProvider _youtubeProvider =
      widget.youtubeProvider ?? YoutubeProvider();

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: _themeProvider),
        ChangeNotifierProvider<LocaleProvider>.value(value: _localeProvider),
        ChangeNotifierProvider<YoutubeProvider>.value(value: _youtubeProvider),
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(),
        ),
        ChangeNotifierProvider<DetectionProvider>(
          create: (_) => DetectionProvider(),
        ),
      ],
      child: ThemeTransitionScope(
        themeProvider: _themeProvider,
        child: Consumer2<ThemeProvider, LocaleProvider>(
          builder: (context, theme, locale, _) {
            return MaterialApp(
              title: 'MotoCheck • CekHelm',
              debugShowCheckedModeBanner: false,
              themeMode: theme.themeMode,
              themeAnimationDuration: Duration.zero,
              theme: theme.lightThemeData,
              darkTheme: theme.darkThemeData,
              home: const SplashScreen(),
            );
          },
        ),
      ),
    );
  }
}
