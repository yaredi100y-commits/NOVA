import 'package:flutter_test/flutter_test.dart';
import 'package:nova_mobile/main.dart';

void main() {
  testWidgets('shows the WINNA diagnostic screen', (tester) async {
    await tester.pumpWidget(const WinnaDiagnosticApp());
    expect(find.text('WINNA DIAGNOSTIC OK'), findsOneWidget);
  });
}
