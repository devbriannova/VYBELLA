import '../services/repository.dart';
import 'models.dart';

/// Application use cases depend on the repository port, never backend SDKs.
class PublishPost {
  final SocialRepository repository;
  const PublishPost(this.repository);
  Future<dynamic> call(PostDraft draft, {bool story = false}) {
    final failure = draft.validate();
    if (failure != null) throw ArgumentError(failure);
    return repository.command(
      story ? 'createStory' : 'createPost',
      draft.toJson(),
    );
  }
}

class SearchPosts {
  final SocialRepository repository;
  const SearchPosts(this.repository);
  Future<PageResult> call(String term, {String? cursor}) async {
    final result = await repository.command('searchPosts', {
      'term': term.trim(),
      'cursor': cursor,
    });
    return PageResult.fromJson(Map<String, dynamic>.from(result));
  }
}

class LoadFeedPage {
  final SocialRepository repository;
  const LoadFeedPage(this.repository);
  Future<PageResult> call({bool following = false, String? cursor}) async =>
      PageResult.fromJson(
        Map<String, dynamic>.from(
          await repository.command('loadFeedPage', {
            'following': following,
            'cursor': cursor,
          }),
        ),
      );
}
