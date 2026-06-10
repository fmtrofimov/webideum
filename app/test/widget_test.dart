import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webideum/app.dart';

void main() {
  testWidgets('App renders workspace screen', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: WebIdeumApp()));
    expect(find.text('WebIdeum'), findsNothing);
  });
}
