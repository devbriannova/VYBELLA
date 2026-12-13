import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vybella/core/theme.dart';
import 'package:vybella/core/story_indicator.dart';
import 'package:vybella/core/widgets.dart';
import 'package:vybella/services/app_state.dart';
import 'package:vybella/services/repository.dart';
import 'package:vybella/services/registration.dart';
import 'package:vybella/features/registration.dart';
import 'package:vybella/features/stories.dart';
import 'package:vybella/features/country_picker.dart';

class StoryTestRepository implements SocialRepository {
  final List<Json> rows;
  final calls = <String>[];
  StoryTestRepository(this.rows);
  @override
  String get uid => 'viewer';
  @override
  Stream<List<Json>> stories() => Stream.value(rows);
  @override
  Future<dynamic> command(String name, [Json data = const {}]) async {
    calls.add('$name:${data['storyId']}');
    return {};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Json row(
  String id,
  DateTime now, {
  String author = 'creator',
  bool viewed = false,
  int expires = 24,
}) => {
  'id': id,
  'authorId': author,
  'createdAt': now.subtract(Duration(minutes: int.tryParse(id) ?? 0)),
  'expiresAt': now.add(Duration(hours: expires)),
  'viewed': viewed,
  'text': 'Story $id',
  'media': <Json>[],
};
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.invalid',
      publishableKey: 'widget-test-public-key',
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
  test('new user defaults to light even with no stored preference', () async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await state.load();
    expect(state.themeMode, ThemeMode.light);
  });
  for (final mode in ThemeMode.values) {
    test('$mode persists on reopening settings', () async {
      SharedPreferences.setMockInitialValues({});
      await AppState().setTheme(mode);
      final restored = AppState();
      await restored.load();
      expect(restored.themeMode, mode);
    });
  }
  test('invalid stored theme safely falls back to light', () async {
    SharedPreferences.setMockInitialValues({'theme': 99});
    final state = AppState();
    await state.load();
    expect(state.themeMode, ThemeMode.light);
  });
  test('dark surfaces stay dark and text maintains strong contrast', () {
    final theme = vybellaTheme(Brightness.dark);
    expect(theme.scaffoldBackgroundColor.computeLuminance(), lessThan(.05));
    expect(theme.colorScheme.surface.computeLuminance(), lessThan(.06));
    expect(
      (theme.colorScheme.onSurface.computeLuminance() + .05) /
          (theme.colorScheme.surface.computeLuminance() + .05),
      greaterThan(7),
    );
    expect(theme.dialogTheme.backgroundColor, theme.colorScheme.surface);
    expect(theme.bottomSheetTheme.backgroundColor, theme.colorScheme.surface);
  });
  test('signature button endpoints maintain readable white text', () {
    for (final c in [signaturePurple, signaturePink]) {
      expect(1.05 / (c.computeLuminance() + .05), greaterThan(4.5));
    }
  });
  test('email and password feedback reject malformed input', () {
    expect(validEmail('person@example.com'), true);
    expect(validEmail('invalid@'), false);
    expect(validEmail('a b@example.com'), false);
    expect(passwordScore('short'), lessThan(passwordScore('StrongPass123!')));
  });
  test(
    'registration draft stores only permitted fields and no passwords',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      await RegistrationDraft.save({
        'name': 'Example',
        'username': 'example',
        'contact': 'example@example.test',
        'password': 'DO-NOT-STORE',
        'otp': '123456',
      });
      final restored = await RegistrationDraft.load();
      expect(restored!['name'], 'Example');
      expect(restored.containsKey('password'), false);
      expect(restored.containsKey('otp'), false);
      await RegistrationDraft.clear();
      expect(await RegistrationDraft.load(), null);
    },
  );
  test('provider/duplicate/cancellation feedback never exposes raw errors', () {
    expect(
      friendlyError(Exception('23505 duplicate key on profiles_username_key')),
      contains('username'),
    );
    expect(friendlyError(Exception('otp_expired')), contains('expired'));
    expect(
      friendlyError(Exception('over_email_send_rate_limit')),
      contains('Wait'),
    );
    expect(
      friendlyError(Exception('error sending confirmation email')),
      contains('email provider'),
    );
    expect(
      friendlyError(Exception('OAuth access_denied')),
      contains('cancelled'),
    );
    expect(
      friendlyError(Exception('private secret value')),
      isNot(contains('secret')),
    );
  });
  test('country selector covers parser territories with dialing codes', () {
    expect(dialCountries.length, greaterThan(200));
    expect(dialCountries.first.code, '+254');
    expect(
      dialCountries.any((c) => c.iso.name == 'GB' && c.code == '+44'),
      true,
    );
  });
  for (var n = 0; n <= 8; n++) {
    test('$n stories generates exactly $n distinct indicator segments', () {
      final paths = StoryGeometry.segments(n, 106);
      expect(paths.length, n);
      for (final p in paths) {
        expect(p.computeMetrics().first.length, greaterThan(0));
        final bounds = p.getBounds();
        expect(bounds.left, greaterThanOrEqualTo(0));
        expect(bounds.top, greaterThanOrEqualTo(0));
        expect(bounds.right, lessThanOrEqualTo(106));
        expect(bounds.bottom, lessThanOrEqualTo(106));
      }
      if (n >= 3) {
        final points = StoryGeometry.vertices(n, 106);
        expect(points.length, n);
        final lengths = List.generate(
          n,
          (i) => (points[(i + 1) % n] - points[i]).distance,
        );
        for (final length in lengths) {
          expect(length, closeTo(lengths.first, .000001));
        }
      }
    });
  }
  test('higher counts preserve individual segments', () {
    expect(StoryGeometry.segments(12, 106).length, 12);
    expect(StoryGeometry.segments(80, 106).length, 80);
  });
  test('stories group by author, exclude expired and sort chronologically', () {
    final now = DateTime(2026, 12, 13, 12);
    final groups = groupStories([
      row('1', now),
      row('3', now),
      row('2', now, author: 'other'),
      row('4', now, expires: -1),
    ], now);
    expect(groups.length, 2);
    expect(groups['creator']!.map((s) => s['id']).toList(), ['3', '1']);
  });
  test('viewed segment state changes invalidate painter', () {
    final old = StoryRingPainter(viewed: [false, false], muted: Colors.grey);
    expect(
      StoryRingPainter(
        viewed: [true, false],
        muted: Colors.grey,
      ).shouldRepaint(old),
      true,
    );
    expect(
      StoryRingPainter(
        viewed: [false, false],
        muted: Colors.grey,
      ).shouldRepaint(old),
      false,
    );
  });
  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets(
      'polygon matrix renders all counts and partial/viewed states in $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(720, 700);
        tester.view.devicePixelRatio = 1;
        final root = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: root,
            child: MaterialApp(
              theme: vybellaTheme(brightness),
              home: Scaffold(
                body: SafeArea(
                  child: Column(
                    children: [
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'VYBELLA · Signature story geometry',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Wrap(
                        spacing: 16,
                        runSpacing: 8,
                        children: [
                          for (var i = 0; i <= 8; i++)
                            SizedBox(
                              width: 142,
                              child: Column(
                                children: [
                                  StoryIndicator(
                                    user: const {'name': 'VYBELLA'},
                                    viewed: List.filled(i, false),
                                    size: 106,
                                  ),
                                  Text('$i ${i == 1 ? 'story' : 'stories'}'),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final state in ['Unviewed', 'Partial', 'Viewed'])
                            Column(
                              children: [
                                StoryIndicator(
                                  user: const {'name': 'VYBELLA'},
                                  viewed: List.generate(
                                    5,
                                    (i) =>
                                        state == 'Viewed' ||
                                        state == 'Partial' && i < 2,
                                  ),
                                  size: 106,
                                ),
                                Text(state),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), null);
        final output = Platform.environment['VYBELLA_MAJOR_PREVIEW_DIR'];
        if (output != null)
          await tester.runAsync(() async {
            final image =
                await (root.currentContext!.findRenderObject()
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: 1);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await Directory(output).create(recursive: true);
            await File(
              '$output/polygons-${brightness.name}.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );
  }
  testWidgets(
    'progressive signup validates names and keeps them on back navigation',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: vybellaTheme(Brightness.light),
          home: const RegistrationWizard(initialMethod: 'email'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Enter your first name.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), 'Amina');
      await tester.enterText(find.byType(TextFormField).at(1), 'Example');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Make your name unique.'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Amina'), findsOneWidget);
      expect(find.text('Example'), findsOneWidget);
      expect(tester.takeException(), null);
    },
  );
  testWidgets(
    'story viewer navigates two text stories and saves individual views',
    (tester) async {
      final now = DateTime.now();
      final rows = [row('2', now), row('1', now)];
      final repo = StoryTestRepository(rows);
      await tester.pumpWidget(
        MaterialApp(
          theme: vybellaTheme(Brightness.dark),
          home: StoryScreen(story: rows.first, stories: rows, repo: repo),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Story 1 of 2'), findsOneWidget);
      expect(repo.calls, contains('viewStory:2'));
      await tester.tap(find.byTooltip('Next story'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Story 2 of 2'), findsOneWidget);
      expect(repo.calls, contains('viewStory:1'));
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), null);
    },
  );
  testWidgets('pending email screen never claims confirmed inbox delivery', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: const PendingEmailScreen(
          email: 'test@example.test',
          accepted: true,
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Signup request accepted'), findsOneWidget);
    expect(find.text('Verification email sent.'), findsNothing);
    expect(find.text('Resend in 60s'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
