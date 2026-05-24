import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:seerahpod/main.dart';

void main() {
  testWidgets('App bootstraps and renders', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: App(),
      ),
    );

    expect(find.byType(App), findsOneWidget);
    await tester.pump(const Duration(seconds: 11));
  });
}
