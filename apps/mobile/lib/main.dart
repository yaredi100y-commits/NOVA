import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:nova_mobile/l10n/app_localizations.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.white,
    systemNavigationBarColor: Colors.white,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  runApp(const NovaApp());
}

class NovaApp extends StatefulWidget {
  const NovaApp({super.key});
  static const supportedLocales = <Locale>[Locale('en'), Locale('sw'), Locale('fr'), Locale('ar'), Locale('es')];
  @override
  State<NovaApp> createState() => _NovaAppState();
}

class _NovaAppState extends State<NovaApp> {
  Locale _locale = const Locale('en');
  bool _showHome = false;
  void _changeLocale(Locale locale) {
    if (!NovaApp.supportedLocales.contains(locale)) return;
    setState(() => _locale = locale);
  }
  void _finishSplash() {
    if (!mounted) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Color(0xFF0B1020),
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarIconBrightness: Brightness.light,
    ));
    setState(() => _showHome = true);
  }
  @override
  Widget build(BuildContext context) => MaterialApp(
    onGenerateTitle: (context) => AppLocalizations.of(context).appName,
    debugShowCheckedModeBanner: false,
    locale: _locale,
    supportedLocales: NovaApp.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF0B1020),
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF20BFFF), brightness: Brightness.dark),
      useMaterial3: true,
    ),
    home: _showHome ? _WinnaHomeScreen(locale: _locale, onLocaleChanged: _changeLocale) : const _WinnaSplashScreen(),
  );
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
    _timer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted) {
        final appState = context.findAncestorStateOfType<_NovaAppState>();
        appState?._finishSplash();
      }
    });
  }
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: Colors.white,
    body: SizedBox.expand(
      child: Center(
        child: Text(
          'Winna',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Color(0xFF1677FF),
            fontSize: 42,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
          ),
        ),
      ),
    ),
  );
}

class _WinnaHomeScreen extends StatelessWidget {
  const _WinnaHomeScreen({required this.locale, required this.onLocaleChanged});
  final Locale locale;
  final ValueChanged<Locale> onLocaleChanged;
  static const _languageNames = <String,String>{'en':'English','sw':'Kiswahili','fr':'Français','ar':'العربية','es':'Español'};
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appName, style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          PopupMenuButton<Locale>(
            tooltip: l10n.language, initialValue: locale, icon: const Icon(Icons.language),
            onSelected: onLocaleChanged,
            itemBuilder: (context) => NovaApp.supportedLocales.map((item) => PopupMenuItem<Locale>(
              value: item,
              child: Row(children: [
                if (item == locale) const Icon(Icons.check, size: 18, color: Color(0xFF20BFFF)) else const SizedBox(width: 18),
                const SizedBox(width: 10), Text(_languageNames[item.languageCode]!),
              ]),
            )).toList(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(child: ListView(
        padding: const EdgeInsets.fromLTRB(20,12,20,28),
        children: [
          Text(l10n.welcome, style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('Your world. Your interests. All in one place.', style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white70)),
          const SizedBox(height: 28),
          Text('Explore WINNA', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 1.22,
            children: [
              _HomeFeatureCard(icon: Icons.explore_outlined,title: l10n.discover,subtitle: 'Find something new'),
              _HomeFeatureCard(icon: Icons.play_circle_outline,title: l10n.watch,subtitle: 'Videos and moments'),
              _HomeFeatureCard(icon: Icons.headphones_outlined,title: l10n.listen,subtitle: 'Audio and music'),
              _HomeFeatureCard(icon: Icons.person_outline,title: l10n.profile,subtitle: 'Your personal space'),
            ],
          ),
          const SizedBox(height: 24),
          Card(color: const Color(0xFF151F35), child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(children: [
              const Icon(Icons.tune,color: Color(0xFF20BFFF),size: 28), const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
                Text(l10n.language,style: theme.textTheme.titleMedium), const SizedBox(height: 4),
                Text(_languageNames[locale.languageCode]!,style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70)),
              ])),
              const Icon(Icons.chevron_right,color: Colors.white70),
            ]),
          )),
          const SizedBox(height: 12),
          Text('WINNA is under development. More features will appear as testing continues.',style: theme.textTheme.bodySmall?.copyWith(color: Colors.white54)),
        ],
      )),
    );
  }
}

class _HomeFeatureCard extends StatelessWidget {
  const _HomeFeatureCard({required this.icon,required this.title,required this.subtitle});
  final IconData icon;
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Card(
    color: const Color(0xFF151F35),
    child: Padding(padding: const EdgeInsets.all(16), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon,color: const Color(0xFF20BFFF),size: 30), const SizedBox(height: 12),
        Text(title,style: const TextStyle(fontWeight: FontWeight.bold)), const SizedBox(height: 4),
        Text(subtitle,style: const TextStyle(color: Colors.white60,fontSize: 12)),
      ],
    )),
  );
}
