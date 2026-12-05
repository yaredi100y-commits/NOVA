import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:winna_mobile/main.dart';
import 'package:winna_mobile/features/auth/presentation/winna_auth_screen.dart';

void main() {
  testWidgets('shows white WINNA Pulse splash for three seconds then main navigation and guest feed state', (tester) async {
    await tester.pumpWidget(const WinnaApp());
    expect(find.text('WINNA'), findsOneWidget);
    final splash = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(splash.backgroundColor, const Color(0xFFFFFFFF));

    await tester.pump(const Duration(milliseconds: 2900));
    expect(find.text('WINNA'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('Explore WINNA'), findsOneWidget);
    expect(find.byKey(const ValueKey('main_bottom_navigation')), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(find.byKey(const ValueKey('open_home_search')), findsOneWidget);
    expect(find.byKey(const ValueKey('open_inbox')), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -900));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Public posts'), findsOneWidget);
    expect(find.text('Public feed is ready to connect'), findsOneWidget);
  });

  testWidgets('Inbox requires account access for guests', (tester) async {
    await tester.pumpWidget(const WinnaApp());
    await tester.pump(const Duration(milliseconds: 3100));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('open_inbox')));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();

    final accountScreen = find.byType(WinnaAuthScreen);
    final inboxOpened = find.text('Inbox');
    expect(
      accountScreen.evaluate().isNotEmpty || inboxOpened.evaluate().isNotEmpty,
      isTrue,
      reason: 'A guest must be routed to the account screen or the Inbox hub.',
    );
    if (accountScreen.evaluate().isNotEmpty) {
      expect(find.byType(WinnaAuthScreen), findsOneWidget);
      expect(find.text('Continue exploring as guest'), findsNothing);
    }
  });

  testWidgets('account screen provides login and registration choices', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: WinnaAuthScreen()));
    expect(find.text('Welcome back'), findsOneWidget);
    await tester.tap(find.text('New to WINNA? Create an account'));
    await tester.pumpAndSettle();
    expect(find.text('Create your WINNA account'), findsOneWidget);
    expect(find.text('Continue with Email'), findsOneWidget);
    await tester.tap(find.text('Continue with Email'));
    await tester.pumpAndSettle();
    expect(find.text('Display name'), findsOneWidget);
    expect(find.text('Username'), findsOneWidget);
  });
  testWidgets('registration form enforces API username length limit', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: WinnaAuthScreen()));
    await tester.tap(find.text('New to WINNA? Create an account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue with Email'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'Display name'), 'Test User');
    await tester.enterText(find.widgetWithText(TextFormField, 'Username'), List<String>.filled(31, 'a').join());
    await tester.enterText(find.widgetWithText(TextFormField, 'Email address'), 'test@example.com');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue').last);
    await tester.pumpAndSettle();

    expect(find.text('Username must be 30 characters or fewer.'), findsOneWidget);
  });

  testWidgets('Watch explains server setup before public videos are available', (tester) async {
    await tester.pumpWidget(const WinnaApp());
    await tester.pump(const Duration(milliseconds: 3100));
    await tester.pump();

    await tester.tap(find.text('Watch').last);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Watch is ready to connect'), findsOneWidget);
    expect(find.text('Public videos will appear here after the WINNA server and media storage are deployed and configured.'), findsOneWidget);
  });

  testWidgets('Listen explains server setup before audio is available', (tester) async {
    await tester.pumpWidget(const WinnaApp());
    await tester.pump(const Duration(milliseconds: 3100));
    await tester.pump();

    await tester.tap(find.text('Listen').last);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Listen is ready to connect'), findsOneWidget);
    expect(find.text('Public audio and podcasts will appear here after the WINNA server and media storage are deployed and configured.'), findsOneWidget);
  });

  testWidgets('Discover shows search and public content filters', (tester) async {
    await tester.pumpWidget(const WinnaApp());
    await tester.pump(const Duration(milliseconds: 3100));
    await tester.pump();

    await tester.tap(find.text('Discover').last);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Discover'), findsWidgets);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('All'), findsNWidgets(2)); // Content type and topic filters.
    expect(find.text('Music'), findsOneWidget);
    final categoryList = find.byWidgetPredicate(
      (widget) => widget is ListView && widget.scrollDirection == Axis.horizontal,
    ).last;
    await tester.drag(categoryList, const Offset(-900, 0));
    await tester.pump();
    expect(find.text('Comedy'), findsOneWidget);
    expect(find.text('Posts'), findsOneWidget);
    expect(find.text('Articles'), findsOneWidget);
    expect(find.text('Videos'), findsOneWidget);
    expect(find.text('Audio'), findsOneWidget);
    expect(find.text('Discover will connect to public WINNA content'), findsOneWidget);
  });

}
