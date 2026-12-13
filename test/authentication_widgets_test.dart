import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vybella/features/auth.dart';
import 'package:vybella/features/auth_methods.dart';
import 'package:vybella/core/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.invalid',
      publishableKey: 'public-widget-test-key',
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
    );
    final loader = FontLoader('Manrope')
      ..addFont(rootBundle.load('assets/fonts/Manrope.ttf'));
    await loader.load();
  });
  tearDownAll(() async {
    await Supabase.instance.dispose();
  });
  testWidgets(
    'authentication stays focused with alternatives behind Use another way',
    (tester) async {
      tester.view.physicalSize = const Size(480, 1100);
      tester.view.devicePixelRatio = 1;
      final root = GlobalKey();
      for (final registration in [false, true]) {
        await tester.pumpWidget(
          RepaintBoundary(
            key: root,
            child: MaterialApp(
              theme: vybellaTheme(
                registration ? Brightness.dark : Brightness.light,
              ),
              home: AuthScreen(register: registration),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Continue with Google'), findsNothing);
        expect(find.text('Continue with Phone Number'), findsNothing);
        expect(
          find.text(
            registration ? 'Let’s get to know you.' : 'Use another way',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('QA build'), findsNothing);
        expect(find.textContaining('acceptance testing'), findsNothing);
        expect(tester.takeException(), isNull);
        final output = Platform.environment['VYBELLA_AUTH_PREVIEW_DIR'];
        if (output != null)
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
              '$output/auth-${registration ? 'registration-dark' : 'login-light'}-fixture.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        await tester.pumpWidget(const SizedBox());
      }
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
  testWidgets('welcome fits compact Android screen', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    final root = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: MaterialApp(
          theme: vybellaTheme(Brightness.light),
          home: const WelcomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Create Account'), findsOneWidget);
    expect(find.text('Already have an account? Sign In'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final output = Platform.environment['VYBELLA_AUTH_PREVIEW_DIR'];
    if (output != null)
      await tester.runAsync(() async {
        final boundary =
            root.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '$output/welcome-light.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  testWidgets('phone screen rejects invalid input without sending SMS', (
    tester,
  ) async {
    await tester.pumpWidget(MaterialApp(home: const PhoneAuthScreen()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '123');
    await tester.tap(find.text('Send verification code'));
    await tester.pumpAndSettle();
    expect(
      find.text('Enter a valid phone number for your selected country.'),
      findsOneWidget,
    );
    expect(find.text('Verify code'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
