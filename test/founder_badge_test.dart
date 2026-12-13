import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vybella/core/widgets.dart';
import 'package:vybella/core/theme.dart';

void main() {
  setUpAll(() async {
    final loader = FontLoader('Manrope')
      ..addFont(rootBundle.load('assets/fonts/Manrope.ttf'));
    await loader.load();
  });
  testWidgets('server-provisioned founder badges render in both themes', (
    tester,
  ) async {
    final key = GlobalKey();
    tester.view.physicalSize = const Size(460, 600);
    tester.view.devicePixelRatio = 1;
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: vybellaTheme(brightness),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 36),
                    const Brand(size: 40),
                    const SizedBox(height: 24),
                    const Text(
                      'Founding administrators',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const AdministratorBadge(
                      title: 'Founder / Super Administrator',
                    ),
                    const AdministratorBadge(
                      title: 'Co-Founder / Super Administrator',
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Verified by server-provisioned account roles. No signup role selection.',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Founder / Super Administrator · Verified'),
        findsOneWidget,
      );
      expect(
        find.text('Co-Founder / Super Administrator · Verified'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      final output = Platform.environment['VYBELLA_BADGE_PREVIEW_DIR'];
      if (output != null)
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await Directory(output).create(recursive: true);
          await File(
            '$output/badge-${brightness.name}-fixture.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
