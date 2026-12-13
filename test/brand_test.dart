import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:vybella/main.dart';
import 'package:vybella/core/icons.dart';
import 'package:vybella/core/theme.dart';

void main() {
  testWidgets(
    'Unconfigured app clearly explains setup without pretending to log in',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: vybellaTheme(Brightness.light),
          home: const SetupScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your world. Your people.'), findsOneWidget);
      expect(find.textContaining('VYBELLA could not connect'), findsOneWidget);
    },
  );
  testWidgets('custom SVG icon renders in both themes', (tester) async {
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: vybellaTheme(brightness),
          home: const Scaffold(body: VIcon('home')),
        ),
      );
      expect(tester.takeException(), isNull);
    }
  });
  test('core icon coverage includes all navigation destinations', () {
    for (final n in ['home', 'explore', 'create', 'chat', 'profile', 'bell']) {
      expect(VIcon.paths.containsKey(n), isTrue);
    }
  });
}
