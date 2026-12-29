import 'package:flutter_test/flutter_test.dart';
import 'package:carenti_mobile/main.dart';

void main() {
  testWidgets('CarentiApp démarre sans planter', (WidgetTester tester) async {
    await tester.pumpWidget(const CarentiApp());
    expect(find.text('Carenti — Connexion'), findsOneWidget);
  });
}