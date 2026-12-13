import 'package:flutter/material.dart';
import '../services/repository.dart';

class MediaSession extends InheritedWidget {
  final SocialRepository repository;
  const MediaSession({
    super.key,
    required this.repository,
    required super.child,
  });
  static SocialRepository of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MediaSession>()!.repository;
  @override
  bool updateShouldNotify(MediaSession oldWidget) =>
      oldWidget.repository != repository;
}

/// Resolves an authorized five-minute URL. No reusable download URL is stored in posts.
class RemoteImage extends StatefulWidget {
  final String url;
  final Map<String, dynamic> scope;
  final double? width, height;
  final BoxFit? fit;
  final ImageErrorWidgetBuilder? errorBuilder;
  final ImageLoadingBuilder? loadingBuilder;
  const RemoteImage(
    this.url, {
    super.key,
    this.scope = const {},
    this.width,
    this.height,
    this.fit,
    this.errorBuilder,
    this.loadingBuilder,
  });
  @override
  State<RemoteImage> createState() => _RemoteImageState();
}

class _RemoteImageState extends State<RemoteImage> {
  Future<String>? request;
  String? key;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    resolve();
  }

  @override
  void didUpdateWidget(RemoteImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url ||
        oldWidget.scope.toString() != widget.scope.toString()) {
      key = null;
    }
  }

  void resolve({bool refresh = false}) {
    final next =
        '${widget.url}:${widget.scope['postId']}:${widget.scope['storyId']}:${widget.scope['conversationId']}';
    if (key == next && !refresh) return;
    key = next;
    request = MediaSession.of(
      context,
    ).resolveMedia(widget.url, scope: widget.scope, refresh: refresh);
  }

  @override
  Widget build(BuildContext context) {
    resolve();
    return FutureBuilder<String>(
      future: request,
      builder: (context, s) {
        if (s.hasError)
          return widget.errorBuilder?.call(context, s.error!, s.stackTrace) ??
              SizedBox(
                width: widget.width,
                height: widget.height,
                child: Center(
                  child: TextButton(
                    onPressed: () => setState(() => resolve(refresh: true)),
                    child: const Text('Retry media'),
                  ),
                ),
              );
        if (!s.hasData)
          return SizedBox(
            width: widget.width,
            height: widget.height,
            child: const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        return Image.network(
          s.data!,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          errorBuilder: widget.errorBuilder,
          loadingBuilder: widget.loadingBuilder,
        );
      },
    );
  }
}
