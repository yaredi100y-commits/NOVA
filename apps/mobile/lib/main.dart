import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:nova_mobile/l10n/app_localizations.dart';

const _navy = Color(0xFF0B1020);
const _panel = Color(0xFF151F35);
const _blue = Color(0xFF20BFFF);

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
  static const supportedLocales = <Locale>[
    Locale('en'), Locale('sw'), Locale('fr'), Locale('ar'), Locale('es')
  ];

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
      systemNavigationBarColor: _navy,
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
      scaffoldBackgroundColor: _navy,
      colorScheme: ColorScheme.fromSeed(seedColor: _blue, brightness: Brightness.dark),
      useMaterial3: true,
    ),
    home: _showHome
        ? _WinnaHomeScreen(locale: _locale, onLocaleChanged: _changeLocale)
        : const _WinnaSplashScreen(),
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
        context.findAncestorStateOfType<_NovaAppState>()?._finishSplash();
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

class _WinnaHomeScreen extends StatefulWidget {
  const _WinnaHomeScreen({required this.locale, required this.onLocaleChanged});

  final Locale locale;
  final ValueChanged<Locale> onLocaleChanged;

  @override
  State<_WinnaHomeScreen> createState() => _WinnaHomeScreenState();
}

class _WinnaHomeScreenState extends State<_WinnaHomeScreen> {
  int _selectedIndex = 0;

  static const _languageNames = <String, String>{
    'en': 'English',
    'sw': 'Kiswahili',
    'fr': 'Français',
    'ar': 'العربية',
    'es': 'Español',
  };

  void _openInbox() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => const _InboxScreen(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final titles = <String>[
      l10n.appName,
      l10n.discover,
      l10n.watch,
      l10n.listen,
      l10n.profile,
    ];
    final pages = <Widget>[
      _HomeTab(onOpenInbox: _openInbox),
      _SectionTab(
        title: l10n.discover,
        subtitle: 'Explore topics, people and new interests.',
        icon: Icons.explore_outlined,
        details: const ['Popular topics', 'People to discover', 'New and recommended'],
      ),
      _SectionTab(
        title: l10n.watch,
        subtitle: 'Video stories and moments will live here.',
        icon: Icons.play_circle_outline,
        details: const ['Featured videos', 'Trending moments', 'Your watch history'],
      ),
      _SectionTab(
        title: l10n.listen,
        subtitle: 'Audio, podcasts and music in one place.',
        icon: Icons.headphones_outlined,
        details: const ['Featured audio', 'Podcasts', 'Recently played'],
      ),
      _SectionTab(
        title: l10n.profile,
        subtitle: 'Your account, activity and personal settings.',
        icon: Icons.person_outline,
        details: const ['Your profile', 'Account settings', 'Saved items'],
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_selectedIndex], style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (_selectedIndex == 0)
            IconButton(
              key: const ValueKey('open_inbox'),
              tooltip: 'Inbox',
              onPressed: _openInbox,
              icon: const Icon(Icons.chat_bubble_outline),
            ),
          PopupMenuButton<Locale>(
            tooltip: l10n.language,
            initialValue: widget.locale,
            icon: const Icon(Icons.language),
            onSelected: widget.onLocaleChanged,
            itemBuilder: (context) => NovaApp.supportedLocales.map((item) =>
              PopupMenuItem<Locale>(
                value: item,
                child: Row(children: [
                  if (item == widget.locale)
                    const Icon(Icons.check, size: 18, color: _blue)
                  else
                    const SizedBox(width: 18),
                  const SizedBox(width: 10),
                  Text(_languageNames[item.languageCode]!),
                ]),
              )).toList(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: IndexedStack(index: _selectedIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        key: const ValueKey('main_bottom_navigation'),
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        backgroundColor: const Color(0xFF10182A),
        indicatorColor: _blue.withValues(alpha: 0.18),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: l10n.appName),
          NavigationDestination(icon: const Icon(Icons.explore_outlined), selectedIcon: const Icon(Icons.explore), label: l10n.discover),
          NavigationDestination(icon: const Icon(Icons.play_circle_outline), selectedIcon: const Icon(Icons.play_circle), label: l10n.watch),
          NavigationDestination(icon: const Icon(Icons.headphones_outlined), selectedIcon: const Icon(Icons.headphones), label: l10n.listen),
          NavigationDestination(icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: l10n.profile),
        ],
      ),
    );
  }
}

class _HomeTab extends StatelessWidget {
  const _HomeTab({required this.onOpenInbox});
  final VoidCallback onOpenInbox;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Text(l10n.welcome,
            style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('Your world. Your interests. All in one place.',
            style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white70)),
          const SizedBox(height: 28),
          Text('Explore WINNA',
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.22,
            children: [
              const _HomeFeatureCard(icon: Icons.explore_outlined, title: 'Discover', subtitle: 'Find something new'),
              const _HomeFeatureCard(icon: Icons.play_circle_outline, title: 'Watch', subtitle: 'Videos and moments'),
              const _HomeFeatureCard(icon: Icons.headphones_outlined, title: 'Listen', subtitle: 'Audio and music'),
              _HomeFeatureCard(
                icon: Icons.chat_bubble_outline,
                title: 'Inbox',
                subtitle: 'Your conversations',
                onTap: onOpenInbox,
              ),
            ],
          ),
          const SizedBox(height: 24),
          Card(
            color: _panel,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(children: [
                const Icon(Icons.auto_awesome_outlined, color: _blue, size: 28),
                const SizedBox(width: 14),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Welcome to WINNA', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text('Your main spaces are now connected through the navigation bar.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70)),
                  ],
                )),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeFeatureCard extends StatelessWidget {
  const _HomeFeatureCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
    color: _panel,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: _blue, size: 30),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(subtitle, style: const TextStyle(color: Colors.white60, fontSize: 12)),
          ],
        ),
      ),
    ),
  );
}

class _SectionTab extends StatelessWidget {
  const _SectionTab({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.details,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<String> details;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: _blue, size: 38),
              const SizedBox(height: 16),
              Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(subtitle, style: const TextStyle(color: Colors.white70)),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Text('Your $title space', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        ...details.map((item) => Card(
          color: _panel,
          child: ListTile(
            leading: const Icon(Icons.circle_outlined, color: _blue),
            title: Text(item),
            trailing: const Icon(Icons.chevron_right, color: Colors.white54),
          ),
        )),
        const SizedBox(height: 12),
        const Text(
          'This section is being built. Its real features will be added and tested in the next development stages.',
          style: TextStyle(color: Colors.white54),
        ),
      ],
    ),
  );
}

class _InboxScreen extends StatelessWidget {
  const _InboxScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Inbox')),
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.mark_chat_unread_outlined, size: 54, color: _blue),
              const SizedBox(height: 16),
              Text('Your Inbox', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              const Text(
                'Your messages and conversations will appear here.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 18),
              const Text('Messaging is coming in a later development stage.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54)),
            ],
          ),
        ),
      ),
    ),
  );
}
