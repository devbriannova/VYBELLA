import 'dart:async';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../services/repository.dart';
import '../core/widgets.dart';
import '../core/media.dart';
import '../core/story_indicator.dart';
import 'composer.dart';

DateTime? storyTime(dynamic value) =>
    value is DateTime ? value : DateTime.tryParse(value?.toString() ?? '');
List<Json> activeStories(List<Json> items, DateTime now) {
  final rows = items.where((s) {
    final expires = storyTime(s['expiresAt']);
    return expires != null && expires.isAfter(now);
  }).toList();
  rows.sort((a, b) {
    final t = (storyTime(a['createdAt']) ?? DateTime(1970)).compareTo(
      storyTime(b['createdAt']) ?? DateTime(1970),
    );
    return t != 0 ? t : a['id'].toString().compareTo(b['id'].toString());
  });
  return rows;
}

Map<String, List<Json>> groupStories(List<Json> items, DateTime now) {
  final groups = <String, List<Json>>{};
  for (final s in activeStories(items, now)) {
    groups.putIfAbsent(s['authorId'] as String, () => []).add(s);
  }
  return groups;
}

class Stories extends StatefulWidget {
  final SocialRepository repo;
  final Json me;
  const Stories({super.key, required this.repo, required this.me});
  @override
  State<Stories> createState() => _StoriesState();
}

class _StoriesState extends State<Stories> {
  late Stream<List<Json>> stream;
  Timer? clock;
  @override
  void initState() {
    super.initState();
    stream = widget.repo.stories();
    clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    clock?.cancel();
    super.dispose();
  }

  Future<void> open(List<Json> rows) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) =>
          StoryScreen(story: rows.first, stories: rows, repo: widget.repo),
    ),
  );
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 142,
    child: StreamBuilder<List<Json>>(
      stream: stream,
      builder: (context, s) {
        final groups = groupStories(s.data ?? [], DateTime.now());
        final own = groups.remove(widget.repo.uid) ?? [];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (s.hasError)
              Text(
                'Stories could not refresh.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ),
            Expanded(
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  tile(widget.me, own, own: true),
                  for (final entry in groups.entries)
                    StreamBuilder<Json?>(
                      stream: widget.repo.user(entry.key),
                      builder: (context, u) =>
                          tile(u.data ?? {'name': 'Member'}, entry.value),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
  Widget tile(Json user, List<Json> rows, {bool own = false}) => SizedBox(
    width: 108,
    child: Column(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            StoryIndicator(
              user: user,
              viewed: rows.map((s) => s['viewed'] == true).toList(),
              size: 106,
              onTap: () => rows.isEmpty
                  ? Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ComposerScreen(
                          repo: widget.repo,
                          me: widget.me,
                          story: true,
                        ),
                      ),
                    )
                  : open(rows),
            ),
            if (own)
              Positioned(
                right: 4,
                bottom: 4,
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: IconButton.filled(
                    tooltip: 'Add Story',
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.add, size: 20),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ComposerScreen(
                          repo: widget.repo,
                          me: widget.me,
                          story: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        Text(
          own ? 'Your story' : user['name'] ?? 'Member',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12),
        ),
      ],
    ),
  );
}

/// Used in profile headers. Feed and profile indicators share exactly the same state model.
class ProfileStoryAvatar extends StatefulWidget {
  final SocialRepository repo;
  final Json user;
  final double size;
  const ProfileStoryAvatar({
    super.key,
    required this.repo,
    required this.user,
    this.size = 108,
  });
  @override
  State<ProfileStoryAvatar> createState() => _ProfileStoryAvatarState();
}

class _ProfileStoryAvatarState extends State<ProfileStoryAvatar> {
  late Stream<List<Json>> stream;
  Timer? clock;
  @override
  void initState() {
    super.initState();
    stream = widget.repo.stories();
    clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Json>>(
    stream: stream,
    builder: (context, s) {
      final rows = activeStories(
        (s.data ?? [])
            .where((s) => s['authorId'] == widget.user['id'])
            .toList(),
        DateTime.now(),
      );
      return StoryIndicator(
        user: widget.user,
        size: widget.size,
        viewed: rows.map((s) => s['viewed'] == true).toList(),
        onTap: rows.isEmpty
            ? null
            : () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => StoryScreen(
                    story: rows.first,
                    stories: rows,
                    repo: widget.repo,
                  ),
                ),
              ),
      );
    },
  );
}

class StoryScreen extends StatefulWidget {
  final Json story;
  final List<Json>? stories;
  final SocialRepository repo;
  const StoryScreen({
    super.key,
    required this.story,
    required this.repo,
    this.stories,
  });
  @override
  State<StoryScreen> createState() => _StoryScreenState();
}

class _StoryScreenState extends State<StoryScreen> with WidgetsBindingObserver {
  late List<Json> rows;
  int index = 0;
  double progress = 0;
  bool paused = false, background = false, ready = false, closed = false;
  Timer? clock;
  StreamSubscription<List<Json>>? subscription;
  String? viewError;
  final seen = <String>{};
  Json get current => rows[index];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    rows = activeStories(widget.stories ?? [widget.story], DateTime.now());
    if (rows.isEmpty) {
      closed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
      return;
    }
    index = rows.indexWhere((s) => s['id'] == widget.story['id']);
    if (index < 0) index = 0;
    subscription = widget.repo.stories().listen(
      (items) {
        final latest = activeStories(
          items
              .where((s) => s['authorId'] == widget.story['authorId'])
              .toList(),
          DateTime.now(),
        );
        if (!mounted || closed) return;
        if (latest.isEmpty) {
          close();
          return;
        }
        final id = current['id'];
        final position = latest.indexWhere((s) => s['id'] == id);
        setState(() {
          rows = latest;
          if (position < 0) {
            index = index.clamp(0, rows.length - 1);
            progress = 0;
            ready = false;
          } else {
            index = position;
          }
        });
      },
      onError: (Object e) {
        if (mounted) setState(() => viewError = 'Stories could not refresh.');
      },
    );
    clock = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || closed) return;
      final expires = storyTime(current['expiresAt']);
      if (expires == null || !expires.isAfter(DateTime.now())) {
        removeExpired();
        return;
      }
      final video = List<Json>.from(current['media'] ?? []).isNotEmpty;
      if (paused || background || !ready || video) return;
      setState(() => progress = (progress + .01).clamp(0, 1));
      if (progress >= 1) move(1);
    });
  }

  void close() {
    if (closed) return;
    closed = true;
    clock?.cancel();
    if (mounted) Navigator.pop(context);
  }

  void removeExpired() {
    final id = current['id'];
    final active = activeStories(rows, DateTime.now());
    if (active.isEmpty) {
      close();
      return;
    }
    setState(() {
      rows = active;
      final pos = rows.indexWhere((s) => s['id'] == id);
      index = pos < 0 ? index.clamp(0, rows.length - 1) : pos;
      progress = 0;
      ready = false;
    });
  }

  void move(int direction) {
    if (index + direction < 0) {
      setState(() => progress = 0);
      return;
    }
    if (index + direction >= rows.length) {
      close();
      return;
    }
    setState(() {
      index += direction;
      progress = 0;
      ready = false;
      viewError = null;
    });
  }

  Future<void> mark() async {
    if (!mounted || closed) return;
    final id = current['id'] as String;
    if (seen.contains(id)) {
      if (!ready) setState(() => ready = true);
      return;
    }
    setState(() => ready = true);
    try {
      await widget.repo.command('viewStory', {'storyId': id});
      seen.add(id);
      if (mounted) setState(() => viewError = null);
    } catch (e) {
      if (mounted)
        setState(
          () => viewError = 'Could not save this story as viewed. Tap retry.',
        );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted)
      setState(() => background = state != AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clock?.cancel();
    subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (closed || rows.isEmpty) return const Scaffold();
    return Scaffold(
      appBar: AppBar(
        title: Text('Story ${index + 1} of ${rows.length}'),
        actions: [
          IconButton(
            tooltip: 'Close stories',
            icon: const Icon(Icons.close),
            onPressed: close,
          ),
          if (current['authorId'] == widget.repo.uid)
            IconButton(
              tooltip: 'Delete story',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => attempt(context, () async {
                await widget.repo.command('deleteStory', {
                  'storyId': current['id'],
                });
              }),
            ),
          if (current['authorId'] != widget.repo.uid)
            IconButton(
              tooltip: 'Report story',
              icon: const Icon(Icons.flag_outlined),
              onPressed: () => attempt(
                context,
                () => widget.repo.command('reportStory', {
                  'storyId': current['id'],
                  'reason': 'Content review requested',
                }),
                success: 'Story report received.',
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      for (var i = 0; i < rows.length; i++)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: LinearProgressIndicator(
                              value: i < index
                                  ? 1
                                  : i == index
                                  ? progress
                                  : 0,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onLongPressStart: (_) => setState(() => paused = true),
                    onLongPressEnd: (_) => setState(() => paused = false),
                    onHorizontalDragEnd: (details) =>
                        move((details.primaryVelocity ?? 0) < 0 ? 1 : -1),
                    child: StoryMedia(
                      key: ValueKey(current['id']),
                      story: current,
                      repo: widget.repo,
                      paused: paused || background,
                      onReady: mark,
                      onProgress: (v) {
                        if (mounted && !closed) setState(() => progress = v);
                      },
                      onComplete: () => move(1),
                    ),
                  ),
                ),
                if (viewError != null)
                  TextButton(onPressed: mark, child: Text('$viewError Retry')),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      tooltip: 'Previous story',
                      onPressed: () => move(-1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    TextButton(
                      onPressed: () => setState(() => paused = !paused),
                      child: Text(paused ? 'Resume story' : 'Pause story'),
                    ),
                    IconButton(
                      tooltip: 'Next story',
                      onPressed: () => move(1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text('Stories expire after 24 hours.'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class StoryMedia extends StatefulWidget {
  final Json story;
  final SocialRepository repo;
  final bool paused;
  final VoidCallback onReady, onComplete;
  final ValueChanged<double> onProgress;
  const StoryMedia({
    super.key,
    required this.story,
    required this.repo,
    required this.paused,
    required this.onReady,
    required this.onComplete,
    required this.onProgress,
  });
  @override
  State<StoryMedia> createState() => _StoryMediaState();
}

class _StoryMediaState extends State<StoryMedia> {
  Player? player;
  VideoController? controller;
  final subscriptions = <StreamSubscription>[];
  Timer? imageClock;
  String? error;
  bool delivered = false, mediaReady = false;
  int mediaIndex = 0, revision = 0;
  double imageProgress = 0;
  List<Json> get media => List<Json>.from(widget.story['media'] ?? []);
  bool get video => media.isNotEmpty && media[mediaIndex]['type'] == 'video';
  @override
  void initState() {
    super.initState();
    startMedia();
    imageClock = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || video || widget.paused || !mediaReady || media.isEmpty)
        return;
      imageProgress = (imageProgress + 1 / 70).clamp(0, 1);
      widget.onProgress((mediaIndex + imageProgress) / media.length);
      if (imageProgress >= 1) advanceMedia();
    });
  }

  void notifyReady() {
    final activeRevision = revision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != activeRevision) return;
      mediaReady = true;
      if (!delivered) {
        delivered = true;
        widget.onReady();
      }
    });
  }

  void releasePlayer() {
    for (final s in subscriptions) {
      s.cancel();
    }
    subscriptions.clear();
    player?.dispose();
    player = null;
    controller = null;
  }

  void startMedia() {
    revision++;
    mediaReady = false;
    imageProgress = 0;
    error = null;
    releasePlayer();
    if (video) {
      openVideo(revision);
    } else if (media.isEmpty) {
      notifyReady();
    }
  }

  void advanceMedia() {
    if (mediaIndex + 1 >= media.length) {
      widget.onComplete();
      return;
    }
    setState(() {
      mediaIndex++;
      startMedia();
    });
  }

  Future<void> openVideo(int generation) async {
    try {
      MediaKit.ensureInitialized();
      final active = Player();
      player = active;
      controller = VideoController(active);
      subscriptions.add(
        active.stream.error.listen((e) {
          if (mounted && revision == generation)
            setState(() => error = 'Video playback failed.');
        }),
      );
      subscriptions.add(
        active.stream.position.listen((p) {
          final d = active.state.duration;
          if (d.inMilliseconds > 0 && mounted && revision == generation)
            widget.onProgress(
              (mediaIndex + (p.inMilliseconds / d.inMilliseconds).clamp(0, 1)) /
                  media.length,
            );
        }),
      );
      subscriptions.add(
        active.stream.completed.listen((v) {
          if (v && mounted && revision == generation) advanceMedia();
        }),
      );
      final m = media[mediaIndex];
      final url = await widget.repo.resolveMedia(m['url'], scope: m);
      if (!mounted || revision != generation) return;
      await active.open(Media(url), play: !widget.paused);
      if (mounted && revision == generation) {
        setState(() {});
        notifyReady();
      }
    } catch (e) {
      if (mounted && revision == generation)
        setState(
          () => error = 'Video is unavailable on this device or connection.',
        );
    }
  }

  @override
  void didUpdateWidget(StoryMedia old) {
    super.didUpdateWidget(old);
    if (player != null && old.paused != widget.paused) {
      if (widget.paused) {
        player!.pause();
      } else {
        player!.play();
      }
    }
  }

  @override
  void dispose() {
    revision++;
    imageClock?.cancel();
    releasePlayer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Column(
      children: [
        if (media.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text('Media ${mediaIndex + 1} of ${media.length}'),
          ),
        if (error != null) ...[
          EmptyState('Media unavailable', error!),
          TextButton(
            onPressed: () => setState(startMedia),
            child: const Text('Retry media'),
          ),
        ] else if (video)
          SizedBox(
            height: 360,
            child: controller == null
                ? const Center(child: CircularProgressIndicator())
                : Video(
                    controller: controller!,
                    controls: AdaptiveVideoControls,
                  ),
          )
        else if (media.isNotEmpty)
          SizedBox(
            height: 360,
            child: RemoteImage(
              media[mediaIndex]['url'],
              key: ValueKey(mediaIndex),
              scope: media[mediaIndex],
              fit: BoxFit.contain,
              loadingBuilder: (_, child, p) {
                if (p == null) notifyReady();
                return p == null
                    ? child
                    : const Center(child: CircularProgressIndicator());
              },
              errorBuilder: (_, __, ___) => const EmptyState(
                'Media unavailable',
                'The image could not load. You can move to the next story.',
              ),
            ),
          ),
        const SizedBox(height: 20),
        Text(
          widget.story['text'] ?? '',
          style: Theme.of(context).textTheme.headlineSmall,
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}
