import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_mobile/main.dart';

void main() {
  testWidgets('shows white Winna splash then main navigation and guest feed state', (tester) async {
    await tester.pumpWidget(const NovaApp());
    expect(find.text('Winna'), findsOneWidget);
    final splash = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(splash.backgroundColor, const Color(0xFFFFFFFF));

    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pump();
    expect(find.text('Explore WINNA'), findsOneWidget);
    expect(find.byKey(const ValueKey('main_bottom_navigation')), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));

    await tester.drag(find.byType(ListView).first, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('Public posts'), findsOneWidget);
    expect(find.text('Public feed is ready to connect'), findsOneWidget);
  });

  testWidgets('Inbox opens as a separate page without main bottom navigation', (tester) async {
    await tester.pumpWidget(const NovaApp());
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('open_inbox')));
    await tester.pumpAndSettle();

    expect(find.text('Your Inbox'), findsOneWidget);
    expect(find.byKey(const ValueKey('main_bottom_navigation')), findsNothing);
  });
}
