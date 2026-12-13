import 'dart:async';
import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:image/image.dart' as img;

typedef Json = Map<String, dynamic>;

abstract class SocialRepository {
  String get uid;
  Stream<Json?> user(String id);
  Stream<List<Json>> users({String search = ''});
  Stream<List<Json>> posts({String? author, String? tag});
  Stream<List<Json>> timeline({required bool following});
  Stream<List<Json>> stories();
  Stream<List<Json>> collection(
    String path, {
    String? order,
    bool descending = true,
  });
  Stream<List<Json>> conversations();
  Stream<List<Json>> notifications();
  Future<dynamic> command(String name, [Json data = const {}]);
  Future<String> upload(Uint8List bytes, String contentType, {String? bucket});
  Future<void> deleteUpload(String url);
  Future<void> updateProfile(Json data);
  Future<void> markNotification(String id);
  Future<void> saveToken(String token);
  Future<String> resolveMedia(
    String ref, {
    Json scope = const {},
    bool refresh = false,
  });
}

/// One adapter for secure SQL RPCs, private Storage and RLS-authorized Realtime.
class SupabaseSocialRepository implements SocialRepository {
  final SupabaseClient client;
  final _updates = StreamController<void>.broadcast();
  SupabaseSocialRepository(this.client);
  @override
  String get uid => client.auth.currentUser!.id;
  dynamic decode(dynamic value) {
    if (value is List) return value.map(decode).toList();
    if (value is Map)
      return value.map(
        (k, v) => MapEntry(
          k.toString(),
          ['createdAt', 'updatedAt', 'expiresAt'].contains(k) && v is String
              ? DateTime.parse(v)
              : ['readAt', 'deliveredAt'].contains(k) && v is Map
              ? v.map(
                  (key, time) =>
                      MapEntry(key.toString(), DateTime.parse(time.toString())),
                )
              : decode(v),
        ),
      );
    return value;
  }

  // Invalidation events refetch a bounded page under current RLS. Events are not trusted row authorization.
  Stream<dynamic> watch(String kind, Json args, List<String> tables) {
    late StreamController<dynamic> out;
    RealtimeChannel? channel;
    Timer? debounce;
    Timer? polling;
    StreamSubscription<void>? localUpdates;
    bool loading = false, again = false, closed = false;
    Future<void> load() async {
      if (closed) return;
      if (loading) {
        again = true;
        return;
      }
      loading = true;
      try {
        dynamic result;
        if (kind == 'stories') {
          try {
            result = await client.rpc('story_tray');
          } on PostgrestException catch (e) {
            if (e.code != 'PGRST202' && e.code != '42883') rethrow;
            // Compatibility with the already deployed backend until migration 008 is applied.
            result = await client.rpc(
              'social_read',
              params: {'kind': kind, 'args': args},
            );
            final views = await client
                .from('story_views')
                .select('story_id')
                .eq('user_id', uid);
            final ids = views.map((v) => v['story_id']).toSet();
            result = [
              for (final story in result as List)
                {
                  ...Map<String, dynamic>.from(story as Map),
                  'viewed': ids.contains(story['id']),
                },
            ];
          }
        } else {
          result = await client.rpc(
            'social_read',
            params: {'kind': kind, 'args': args},
          );
        }
        if (!closed) out.add(decode(result));
      } catch (e, st) {
        if (!closed) out.addError(e, st);
      } finally {
        loading = false;
        if (again) {
          again = false;
          unawaited(load());
        }
      }
    }

    out = StreamController<dynamic>(
      onListen: () {
        channel = client.channel(
          'watch:$uid:$kind:${const Uuid().v4()}',
          opts: RealtimeChannelConfig(private: true),
        );
        for (final table in tables) {
          for (final event in [
            PostgresChangeEvent.insert,
            PostgresChangeEvent.update,
            PostgresChangeEvent.delete,
          ]) {
            channel!.onPostgresChanges(
              event: event,
              schema: 'public',
              table: table,
              callback: (_) {
                debounce?.cancel();
                debounce = Timer(const Duration(milliseconds: 150), load);
              },
            );
          }
        }
        localUpdates = _updates.stream.listen((_) => unawaited(load()));
        polling = Timer.periodic(
          const Duration(seconds: 30),
          (_) => unawaited(load()),
        );
        channel!.subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.subscribed) unawaited(load());
          if (error != null && !closed) out.addError(error);
        });
        unawaited(load());
      },
      onCancel: () async {
        closed = true;
        debounce?.cancel();
        polling?.cancel();
        await localUpdates?.cancel();
        if (channel != null) await client.removeChannel(channel!);
      },
    );
    return out.stream;
  }

  Stream<List<Json>> rows(String kind, Json args, List<String> tables) =>
      watch(kind, args, tables).map((v) => List<Json>.from(v as List));
  @override
  Stream<Json?> user(String id) => watch(
    'profile',
    {'id': id},
    [
      'profiles',
      'follows',
      'posts',
      'user_roles',
      'user_interests',
      'notification_preferences',
    ],
  ).map((v) => v == null ? null : Json.from(v as Map));
  @override
  Stream<List<Json>> users({String search = ''}) => rows(
    'users',
    {'search': search},
    ['profiles', 'follows', 'user_interests'],
  );
  @override
  Stream<List<Json>> posts({String? author, String? tag}) => rows(
    'posts',
    {'author': author, 'tag': tag},
    ['posts', 'likes', 'comments', 'post_media', 'follows', 'blocked_users'],
  );
  @override
  Stream<List<Json>> timeline({required bool following}) => rows(
    'timeline',
    {'following': following},
    ['posts', 'likes', 'comments', 'follows', 'blocked_users', 'muted_users'],
  );
  @override
  Stream<List<Json>> stories() => rows('stories', {}, [
    'stories',
    'story_views',
    'story_reactions',
    'follows',
  ]);
  @override
  Stream<List<Json>> conversations() => rows('conversations', {}, [
    'conversations',
    'messages',
    'conversation_members',
  ]);
  @override
  Stream<List<Json>> notifications() =>
      rows('notifications', {}, ['notifications']);
  @override
  Stream<List<Json>> collection(
    String path, {
    String? order,
    bool descending = true,
  }) {
    final p = path.split('/');
    if (p.length == 3 && p[0] == 'users')
      return rows(
        p[2],
        {'userId': p[1]},
        [
          switch (p[2]) {
            'blocked' => 'blocked_users',
            'muted' => 'muted_users',
            'bookmarks' => 'bookmarks',
            'notifications' => 'notifications',
            _ => 'follows',
          },
        ],
      );
    if (p.length == 3 && p[0] == 'posts')
      return rows(p[2], {'postId': p[1]}, [p[2]]);
    if (p.length == 3 && p[0] == 'conversations' && p[2] == 'messages')
      return rows(
        'messages',
        {'conversationId': p[1]},
        ['messages', 'message_media', 'message_read_receipts'],
      ).map((list) {
        if (!descending) list = list.reversed.toList();
        return list;
      });
    if (path == 'stories') return stories();
    throw ArgumentError('Unsupported collection route: $path');
  }

  final Map<String, RealtimeChannel> _conversationChannels = {};
  Future<RealtimeChannel> conversationChannel(String id) async {
    final existing = _conversationChannels[id];
    if (existing != null) return existing;
    final c = client.channel(
      'conversation:$id',
      opts: RealtimeChannelConfig(private: true),
    );
    final ready = Completer<void>();
    c.subscribe((status, error) {
      if (status == RealtimeSubscribeStatus.subscribed && !ready.isCompleted)
        ready.complete();
      if (error != null && !ready.isCompleted) ready.completeError(error);
    });
    await ready.future.timeout(const Duration(seconds: 15));
    _conversationChannels[id] = c;
    await c.track({
      'userId': uid,
      'onlineAt': DateTime.now().toUtc().toIso8601String(),
    });
    return c;
  }

  Future<void> closeConversation(String id) async {
    final c = _conversationChannels.remove(id);
    if (c != null) {
      await c.untrack();
      await client.removeChannel(c);
    }
  }

  @override
  Future<dynamic> command(String name, [Json data = const {}]) async {
    if (name == 'finishRegistration') {
      final response = await client.rpc(
        'finish_registration',
        params: {'data': data},
      );
      _updates.add(null);
      return decode(response);
    }
    if (name == 'typing') {
      final c = await conversationChannel(data['conversationId'] as String);
      await c.sendBroadcastMessage(
        event: 'typing',
        payload: {'userId': uid, 'active': data['active'] == true},
      );
      return {};
    }
    if (name == 'loadFeedPage' || name == 'searchPosts')
      return decode(
        await client.rpc(
          'feed_page',
          params: {
            'following': data['following'] ?? false,
            'search_term': data['term'] ?? '',
            'cursor': data['cursor'],
          },
        ),
      );
    if (name == 'popularCreators' || name == 'trendingTopics')
      return decode(await client.rpc('discovery', params: {'kind': name}));
    if (name == 'listReports') return admin('reports', data);
    if (name == 'resolveReport') return admin('resolveReport', data);
    if (name == 'sendAnnouncement') return admin('announcement', data);
    // Authenticated SQL RPC enforces the same server-side permissions and rate limits.
    final response = await client.rpc(
      'social_command',
      params: {'op': name, 'data': data},
    );
    _updates.add(null);
    return decode(response);
  }

  Future<bool> isAdministrator() async =>
      await client.rpc('is_administrator') == true;
  Future<Json> admin(String op, [Json data = const {}]) async => Json.from(
    decode(
          await client.rpc(
            'administrator_operation',
            params: {'op': op, 'data': data},
          ),
        )
        as Map,
  );
  @override
  Future<String> upload(
    Uint8List bytes,
    String contentType, {
    String? bucket,
  }) async {
    final image = contentType.startsWith('image/');
    if (image) {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) throw ArgumentError('Invalid image file');
      final resized = decoded.width > 1920 || decoded.height > 1920
          ? img.copyResize(
              decoded,
              width: decoded.width >= decoded.height ? 1920 : null,
              height: decoded.height > decoded.width ? 1920 : null,
            )
          : decoded;
      bytes = Uint8List.fromList(img.encodeJpg(resized, quality: 85));
      contentType = 'image/jpeg';
    }
    final b = bucket ?? (image ? 'post-images' : 'post-videos');
    final extension = switch (contentType) {
      'image/jpeg' => 'jpg',
      'image/png' => 'png',
      'image/webp' => 'webp',
      'video/mp4' => 'mp4',
      'video/webm' => 'webm',
      'video/quicktime' => 'mov',
      _ => throw ArgumentError('Unsupported media type'),
    };
    final path = '$uid/${const Uuid().v4()}.$extension';
    await client.rpc(
      'prepare_upload',
      params: {
        'bucket_name': b,
        'object_path': path,
        'mime_type': contentType,
        'byte_count': bytes.length,
      },
    );
    try {
      await client.storage
          .from(b)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType),
          );
      final check = await client.functions.invoke(
        'media-verify',
        body: {'bucket': b, 'path': path},
      );
      if (check.status != 200 || check.data['verified'] != true)
        throw StateError('Server media validation failed');
    } catch (_) {
      await client.rpc(
        'cancel_upload',
        params: {'bucket_name': b, 'object_path': path},
      );
      rethrow;
    }
    _updates.add(null);
    return 'sb://$b/$path';
  }

  @override
  Future<void> deleteUpload(String url) async {
    final uri = Uri.parse(url);
    await client.rpc(
      'cancel_upload',
      params: {'bucket_name': uri.host, 'object_path': uri.path.substring(1)},
    );
  }

  @override
  Future<String> resolveMedia(
    String ref, {
    Json scope = const {},
    bool refresh = false,
  }) async {
    final uri = Uri.parse(ref);
    if (uri.scheme != 'sb') throw ArgumentError('Untrusted media reference');
    // Recheck authorization on each resolution. Existing signed URLs expire within five minutes.
    return client.storage
        .from(uri.host)
        .createSignedUrl(uri.path.substring(1), 300);
  }

  @override
  Future<void> updateProfile(Json data) async {
    await command('updateProfile', data);
  }

  @override
  Future<void> markNotification(String id) async {
    await command('markNotification', {'id': id});
  }

  @override
  Future<void> saveToken(String token) async {
    await command('saveToken', {'token': token});
  }
}
