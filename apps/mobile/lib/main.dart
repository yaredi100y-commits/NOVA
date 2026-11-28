import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:nova_mobile/l10n/app_localizations.dart';
import 'package:nova_mobile/services/google_mobile_ads_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const NovaApp());

  // This is a no-op unless the build explicitly enables Google Ads.
  // The consent form is therefore never shown in the default build.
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
      onGenerateTitle: (context) =>
          AppLocalizations.of(context).appName,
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
        // English is the initial default. A future user preference setting
        // will take precedence once the language selector is implemented.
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
      home: const _LocalizationFoundationScreen(),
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
