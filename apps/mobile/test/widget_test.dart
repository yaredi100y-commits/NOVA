import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_mobile/main.dart';

void main() {
  testWidgets('WINNA shows full-screen splash before the welcome screen', (
    tester,
  ) async {
    await tester.pumpWidget(const NovaApp());

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image == const AssetImage(
              'assets/branding/winna_splash_screen.png',
            ),
      ),
      findsOneWidget,
    );
    expect(find.text('Welcome to WINNA'), findsNothing);

    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();

    expect(find.text('WINNA'), findsOneWidget);
    expect(find.text('Welcome to WINNA'), findsOneWidget);
    expect(find.byType(PopupMenuButton<Locale>), findsOneWidget);
  });
}
