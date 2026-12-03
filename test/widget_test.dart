import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/main.dart';

void main() {
  testWidgets('Tibyan app starts successfully', (WidgetTester tester) async {
    await tester.pumpWidget(const TibyanApp());

    expect(find.text('تِبْيَان'), findsOneWidget);
    expect(find.text('مرحباً بك'), findsOneWidget);
  });
}
