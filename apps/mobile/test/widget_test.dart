import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:nova_mobile/main.dart';
import 'package:nova_mobile/services/google_mobile_ads_service.dart';
import 'package:nova_mobile/widgets/nova_google_test_banner.dart';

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

  test('Google Mobile Ads stays disabled by default', () async {
    final service = GoogleMobileAdsService.instance;

    expect(service.isEnabled, isFalse);
    expect(await service.prepare(), isFalse);
    expect(service.isInitialized, isFalse);
  });

  testWidgets('Google test banner does not request an ad while disabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: NovaGoogleTestBanner(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byType(AdWidget), findsNothing);
  });
}
