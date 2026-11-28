import 'package:flutter_test/flutter_test.dart';
import 'package:nova_mobile/main.dart';

void main() {
  testWidgets('NOVA mobile app displays its localized welcome screen', (
    tester,
  ) async {
    await tester.pumpWidget(const NovaApp());

    expect(find.text('NOVA'), findsOneWidget);
    expect(find.text('Welcome to NOVA'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
  });
}
