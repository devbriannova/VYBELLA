import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/repository.dart';
import '../core/widgets.dart';
import '../core/media.dart';
import '../core/icons.dart';
import '../domain/models.dart';
import '../domain/use_cases.dart';

Future<List<Json>> pickMedia(
  SocialRepository repo, {
  bool imagesOnly = false,
  int maxFiles = 6,
  String? bucket,
}) async {
  final List<Json> result = [];
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS)) {
    if (imagesOnly) {
      final files = <XFile>[];
      if (maxFiles == 1) {
        final file = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          imageQuality: 85,
        );
        if (file != null) files.add(file);
      } else {
        files.addAll(await ImagePicker().pickMultiImage(imageQuality: 85));
      }
      if (files.length > maxFiles)
        throw Exception('Choose up to $maxFiles images.');
      for (final f in files) {
        result.add({
          'url': await repo.upload(
            await f.readAsBytes(),
            mime(f.name),
            bucket: bucket,
          ),
          'type': 'image',
        });
      }
    } else {
      final files = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'mp4', 'mov'],
        allowMultiple: maxFiles > 1,
        withData: true,
      );
      if (files != null) {
        if (files.files.length > maxFiles)
          throw Exception('Choose up to $maxFiles files.');
        for (final f in files.files) {
          result.add({
            'url': await repo.upload(f.bytes!, mime(f.name), bucket: bucket),
            'type': isVideo(f.name) ? 'video' : 'image',
          });
        }
      }
    }
  } else {
    final files = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: imagesOnly
          ? ['jpg', 'jpeg', 'png', 'webp']
          : ['jpg', 'jpeg', 'png', 'webp', 'mp4', 'mov'],
      allowMultiple: maxFiles > 1,
      withData: true,
    );
    if (files != null) {
      if (files.files.length > maxFiles)
        throw Exception('Choose up to $maxFiles files.');
      for (final f in files.files) {
        result.add({
          'url': await repo.upload(f.bytes!, mime(f.name), bucket: bucket),
          'type': isVideo(f.name) ? 'video' : 'image',
        });
      }
    }
  }
  return result;
}

bool isVideo(String n) =>
    n.toLowerCase().endsWith('.mp4') || n.toLowerCase().endsWith('.mov');
String mime(String n) {
  final e = n.split('.').last.toLowerCase();
  return switch (e) {
    'png' => 'image/png',
    'webp' => 'image/webp',
    'mp4' => 'video/mp4',
    'mov' => 'video/quicktime',
    _ => 'image/jpeg',
  };
}

class ComposerScreen extends StatefulWidget {
  final SocialRepository repo;
  final Json me;
  final bool story;
  const ComposerScreen({
    super.key,
    required this.repo,
    required this.me,
    this.story = false,
  });
  @override
  State<ComposerScreen> createState() => _ComposerScreenState();
}

class _ComposerScreenState extends State<ComposerScreen> {
  final text = TextEditingController();
  final List<Json> media = [];
  bool busy = false;
  String audience = 'public';
  String get draftKey => 'draft:${widget.repo.uid}:${widget.story}';
  @override
  void initState() {
    super.initState();
    audience = widget.me['private'] == true ? 'followers' : 'public';
    loadDraft();
  }

  Future<void> loadDraft() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(draftKey);
    if (raw != null && mounted) {
      final d = jsonDecode(raw);
      setState(() {
        text.text = d['text'];
        audience = d['audience'];
        media.addAll(List<Json>.from(d['media']));
      });
    }
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      draftKey,
      jsonEncode({'text': text.text, 'audience': audience, 'media': media}),
    );
    if (mounted) toast(context, 'Draft saved on this device.');
  }

  Future<void> publish() async {
    if (text.text.trim().isEmpty && media.isEmpty) {
      toast(context, 'Add a thought or a photo first.');
      return;
    }
    setState(() => busy = true);
    try {
      await PublishPost(widget.repo)(
        PostDraft(
          text: text.text,
          audience: Audience.values.byName(audience),
          media: media,
        ),
        story: widget.story,
      );
      await (await SharedPreferences.getInstance()).remove(draftKey);
      if (mounted) {
        toast(
          context,
          widget.story ? 'Story shared for 24 hours.' : 'Your post is live.',
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.story ? 'Share a story' : 'Create a post'),
      actions: [
        TextButton(
          onPressed: busy ? null : save,
          child: const Text('Save draft'),
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Row(
              children: [
                Avatar(widget.me),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.me['name'],
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                DropdownButton<String>(
                  value: audience,
                  items: const [
                    DropdownMenuItem(value: 'public', child: Text('Everyone')),
                    DropdownMenuItem(
                      value: 'followers',
                      child: Text('Followers'),
                    ),
                    DropdownMenuItem(value: 'private', child: Text('Only me')),
                  ],
                  onChanged: busy ? null : (v) => setState(() => audience = v!),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: text,
              maxLines: 7,
              maxLength: 2200,
              decoration: InputDecoration(
                hintText: widget.story
                    ? 'A moment worth sharing…'
                    : 'What’s on your mind? Add #hashtags to join a conversation.',
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: media
                  .map(
                    (m) => SizedBox(
                      width: 160,
                      height: 150,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: m['type'] == 'video'
                                ? const ColoredBox(
                                    color: Color(0xFF302A48),
                                    child: Center(
                                      child: VIcon('play', color: Colors.white),
                                    ),
                                  )
                                : RemoteImage(
                                    m['url'],
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Center(
                                      child: Text('Preview unavailable'),
                                    ),
                                  ),
                          ),
                          Positioned(
                            right: 0,
                            top: 0,
                            child: IconButton(
                              tooltip: 'Remove media',
                              onPressed: busy
                                  ? null
                                  : () => attempt(context, () async {
                                      await widget.repo.deleteUpload(m['url']);
                                      if (mounted)
                                        setState(() => media.remove(m));
                                    }),
                              icon: const VIcon('close'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: busy || media.length >= 6
                  ? null
                  : () async {
                      setState(() => busy = true);
                      await attempt(context, () async {
                        final items = await pickMedia(
                          widget.repo,
                          bucket: widget.story ? 'stories' : null,
                        );
                        if (media.length + items.length > 6) {
                          for (final m in items) {
                            await widget.repo.deleteUpload(m['url']);
                          }
                          throw Exception('Use up to 6 files total.');
                        }
                        if (mounted) setState(() => media.addAll(items));
                      });
                      if (mounted) setState(() => busy = false);
                    },
              icon: const VIcon('image'),
              label: const Text('Add photos or videos · up to 25 MB each'),
            ),
            const SizedBox(height: 28),
            FilledButton(
              onPressed: busy ? null : publish,
              child: Text(
                busy
                    ? 'Please wait…'
                    : widget.story
                    ? 'Share story'
                    : 'Publish post',
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Be kind. Respect privacy. Share only content you have permission to publish.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    ),
  );
}
