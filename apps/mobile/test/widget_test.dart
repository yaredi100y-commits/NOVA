import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_mobile/main.dart';

void main() {
  testWidgets('shows white Winna splash then home', (tester) async {
    await tester.pumpWidget(const NovaApp());
    expect(find.text('Winna'), findsOneWidget);
    final splash = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(splash.backgroundColor, const Color(0xFFFFFFFF));
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pump();
    expect(find.text('Explore WINNA'), findsOneWidget);
  });
}
