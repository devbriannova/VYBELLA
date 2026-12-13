import 'package:flutter/foundation.dart';

enum Audience { public, followers, private }

@immutable
class PostDraft {
  final String text;
  final Audience audience;
  final List<Map<String, dynamic>> media;
  const PostDraft({
    required this.text,
    required this.audience,
    required this.media,
  });
  String? validate() {
    if (text.trim().isEmpty && media.isEmpty)
      return 'Add a thought or some media.';
    if (text.length > 2200) return 'Keep your caption within 2,200 characters.';
    if (media.length > 6) return 'Choose up to six photos or videos.';
    return null;
  }

  Map<String, dynamic> toJson() => {
    'text': text.trim(),
    'audience': audience.name,
    'media': media,
  };
}

@immutable
class PageResult {
  final List<Map<String, dynamic>> items;
  final String? nextCursor;
  const PageResult(this.items, this.nextCursor);
  factory PageResult.fromJson(Map<String, dynamic> json) => PageResult(
    List<Map<String, dynamic>>.from(json['items']),
    json['nextCursor'] as String?,
  );
}

class ProfileValidation {
  static String? username(String? value) =>
      RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(value ?? '')
      ? null
      : 'Use 3–24 lowercase letters, numbers or underscores.';
  static int age(DateTime dob, DateTime now) =>
      now.year -
      dob.year -
      ((now.month < dob.month || (now.month == dob.month && now.day < dob.day))
          ? 1
          : 0);
}
