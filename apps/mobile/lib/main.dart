import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:nova_mobile/l10n/app_localizations.dart';
import 'package:nova_mobile/services/google_mobile_ads_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const NovaApp());

  // This is a no-op unless the build explicitly enables Google Ads.
  unawaited(GoogleMobileAdsService.instance.prepare());
}

class NovaApp extends StatelessWidget {
  const NovaApp({super.key});

  static const supportedLocales = <Locale>[
    Locale('en'),
    Locale('sw'),
    Locale('fr'),
    Locale('ar'),
    Locale('es'),
  ];

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appName,
      debugShowCheckedModeBanner: false,
      locale: const Locale('en'),
      supportedLocales: supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      localeResolutionCallback: (deviceLocale, supportedLocales) {
        return const Locale('en');
      },
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF20BFFF),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const _WinnaSplashScreen(),
    );
  }
}

class _WinnaSplashScreen extends StatefulWidget {
  const _WinnaSplashScreen();

  @override
  State<_WinnaSplashScreen> createState() => _WinnaSplashScreenState();
}

class _WinnaSplashScreenState extends State<_WinnaSplashScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 2500), _openHome);
  }

  void _openHome() {
    if (!mounted) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => const _LocalizationFoundationScreen(),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFF0B1020),
      body: SizedBox.expand(
        child: Image(
          image: AssetImage('assets/branding/winna_splash_screen.png'),
          fit: BoxFit.cover,
          alignment: Alignment.center,
        ),
      ),
    );
  }
}

class _LocalizationFoundationScreen extends StatelessWidget {
  const _LocalizationFoundationScreen();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.appName)),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.welcome, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            Text(l10n.language),
          ],
        ),
      ),
    );
  }
}
