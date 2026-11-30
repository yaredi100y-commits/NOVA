import 'package:flutter_test/flutter_test.dart';
import 'package:nova_mobile/main.dart';

void main() {
  testWidgets('shows splash then WINNA home', (tester) async {
    await tester.pumpWidget(const NovaApp());
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pump();
    expect(find.text('Explore WINNA'), findsOneWidget);
  });
}
