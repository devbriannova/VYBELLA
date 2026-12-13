import 'package:flutter_test/flutter_test.dart';
import 'package:vybella/domain/models.dart';

void main() {
  test('username validation matches server contract', () {
    expect(ProfileValidation.username('mira_17'), isNull);
    expect(ProfileValidation.username('A B'), isNotNull);
  });
  test('age is calendar accurate around the birthday', () {
    final now = DateTime(2026, 12, 10);
    expect(ProfileValidation.age(DateTime(2013, 12, 10), now), 13);
    expect(ProfileValidation.age(DateTime(2013, 12, 11), now), 12);
  });
  test('empty post draft is rejected before network request', () {
    expect(
      const PostDraft(
        text: ' ',
        audience: Audience.public,
        media: [],
      ).validate(),
      isNotNull,
    );
  });
  test('audience persists exactly', () {
    expect(
      const PostDraft(
        text: 'Hello',
        audience: Audience.followers,
        media: [],
      ).toJson()['audience'],
      'followers',
    );
  });
}
