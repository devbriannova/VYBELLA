import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vybella/features/admin.dart';
import 'package:vybella/services/repository.dart';
import 'package:vybella/core/theme.dart';

class LocalAdminFixture extends SupabaseSocialRepository {
  final bool allowed;
  LocalAdminFixture(this.allowed)
    : super(
        SupabaseClient(
          'https://example.invalid',
          'local-widget-test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );
  @override
  Future<bool> isAdministrator() async => allowed;
  @override
  Future<Json> admin(String op, [Json data = const {}]) async => {
    for (final k in [
      'totalUsers',
      'activeUsers',
      'newToday',
      'newWeek',
      'newMonth',
      'posts',
      'comments',
      'likes',
      'stories',
      'conversations',
      'messages',
      'pendingReports',
      'pendingPush',
      'pendingCleanup',
    ])
      k: 0,
    'growth': <Json>[],
    'items': <Json>[],
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('Manrope')
      ..addFont(rootBundle.load('assets/fonts/Manrope.ttf'));
    await loader.load();
  });
  testWidgets('ordinary social user cannot open administrator dashboard', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: AdministratorScreen(repo: LocalAdminFixture(false))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Administrator access only'), findsOneWidget);
    expect(find.text('Registered users'), findsNothing);
  });
  testWidgets(
    'authorized dashboard preserves themes, sections and responsive layout',
    (tester) async {
      final root = GlobalKey();
      for (final brightness in Brightness.values) {
        tester.view.resetPhysicalSize();
        tester.view.physicalSize = const Size(1200, 1000);
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          RepaintBoundary(
            key: root,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: vybellaTheme(brightness),
              home: AdministratorScreen(repo: LocalAdminFixture(true)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Registered users'), findsOneWidget);
        expect(tester.takeException(), isNull);
        final output = Platform.environment['VYBELLA_PREVIEW_DIR'];
        if (output != null) {
          await tester.runAsync(() async {
            final boundary =
                root.currentContext!.findRenderObject()
                    as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 1);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await Directory(output).create(recursive: true);
            await File(
              '$output/admin-${brightness.name}-widget-fixture.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        for (final label in ['Users', 'Reports', 'Audit log', 'Platform']) {
          await tester.tap(find.text(label));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox());
      }
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: vybellaTheme(Brightness.dark),
          home: AdministratorScreen(repo: LocalAdminFixture(true)),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}
