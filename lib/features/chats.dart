import 'dart:async';
import 'package:flutter/material.dart';
import '../services/repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/widgets.dart';
import '../core/media.dart';
import '../core/icons.dart';
import 'composer.dart';

class ChatsScreen extends StatefulWidget {
  final SocialRepository repo;
  const ChatsScreen({super.key, required this.repo});
  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  String search = '';
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Row(
        children: [
          Text(
            'Good conversations\nstart here.',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const Spacer(),
          IconButton.filled(
            tooltip: 'New conversation',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => NewConversationScreen(repo: widget.repo),
              ),
            ),
            icon: VIcon(
              'create',
              color: Theme.of(context).colorScheme.onPrimary,
            ),
          ),
        ],
      ),
      const SizedBox(height: 22),
      TextField(
        onChanged: (v) => setState(() => search = v.toLowerCase()),
        decoration: const InputDecoration(
          hintText: 'Search conversations',
          prefixIcon: Padding(
            padding: EdgeInsets.all(14),
            child: VIcon('search'),
          ),
        ),
      ),
      const SizedBox(height: 20),
      StreamList(
        stream: widget.repo.conversations(),
        builder: (conversations) {
          final list = conversations
              .where(
                (c) =>
                    (c['title'] ?? '').toLowerCase().contains(search) ||
                    (c['lastText'] ?? '').toLowerCase().contains(search),
              )
              .toList();
          return list.isEmpty
              ? const EmptyState(
                  'Make room for a conversation',
                  'Message a creator from their profile or start a group.',
                  icon: 'chat',
                )
              : Column(
                  children: list
                      .map(
                        (c) => Card(
                          child: ListTile(
                            contentPadding: const EdgeInsets.all(16),
                            leading: Avatar({
                              'name': c['title'] ?? 'Conversation',
                            }),
                            title: Text(
                              c['title'] ?? 'Conversation',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(c['lastText'] ?? 'Say hello.'),
                            trailing: Text(
                              relativeTime(c['updatedAt']),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ConversationScreen(
                                  repo: widget.repo,
                                  id: c['id'],
                                ),
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                );
        },
      ),
    ],
  );
}

class NewConversationScreen extends StatefulWidget {
  final SocialRepository repo;
  const NewConversationScreen({super.key, required this.repo});
  @override
  State<NewConversationScreen> createState() => _NewConversationScreenState();
}

class _NewConversationScreenState extends State<NewConversationScreen> {
  final title = TextEditingController();
  Set<String> selected = {};
  bool busy = false;
  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New conversation')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        TextField(
          controller: title,
          maxLength: 60,
          decoration: const InputDecoration(
            labelText: 'Group name (for 3+ members)',
          ),
        ),
        const SizedBox(height: 16),
        StreamList(
          stream: widget.repo.users(),
          builder: (users) => Column(
            children: users
                .where((u) => u['id'] != widget.repo.uid)
                .map(
                  (u) => CheckboxListTile(
                    value: selected.contains(u['id']),
                    onChanged: (v) => setState(
                      () =>
                          v! ? selected.add(u['id']) : selected.remove(u['id']),
                    ),
                    secondary: Avatar(u),
                    title: Text(u['name']),
                    subtitle: Text('@${u['username']}'),
                  ),
                )
                .toList(),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: busy || selected.isEmpty
              ? null
              : () async {
                  setState(() => busy = true);
                  try {
                    final c = await widget.repo.command('createConversation', {
                      'members': selected.toList(),
                      'title': title.text.trim(),
                    });
                    if (mounted)
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ConversationScreen(
                            repo: widget.repo,
                            id: c['id'],
                          ),
                        ),
                      );
                  } catch (e) {
                    if (mounted) toast(context, friendlyError(e));
                  }
                  if (mounted) setState(() => busy = false);
                },
          child: const Text('Start conversation'),
        ),
      ],
    ),
  );
}

class ConversationScreen extends StatefulWidget {
  final SocialRepository repo;
  final String id;
  const ConversationScreen({super.key, required this.repo, required this.id});
  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  final text = TextEditingController();
  bool busy = false;
  Timer? typingTimer;
  DateTime lastTyping = DateTime(2000);
  StreamSubscription? readSubscription;
  RealtimeChannel? presenceChannel;
  final typingUsers = <String, DateTime>{};
  Set<String> onlineUsers = {};
  Timer? staleTimer;
  @override
  void initState() {
    super.initState();
    connectPresence();
    staleTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted)
        setState(
          () => typingUsers.removeWhere(
            (_, time) => DateTime.now().difference(time).inSeconds > 8,
          ),
        );
    });
    readSubscription = widget.repo
        .collection('conversations/${widget.id}/messages', order: 'createdAt')
        .listen((messages) {
          widget.repo
              .command('deliverConversation', {'conversationId': widget.id})
              .catchError((_) => null);
          widget.repo
              .command('readConversation', {'conversationId': widget.id})
              .catchError((_) => null);
        });
  }

  Future<void> connectPresence() async {
    try {
      final repo = widget.repo;
      if (repo is! SupabaseSocialRepository) return;
      final c = await repo.conversationChannel(widget.id);
      presenceChannel = c;
      c.onBroadcast(
        event: 'typing',
        callback: (payload) {
          if (mounted)
            setState(() {
              final id = payload['userId'].toString();
              if (payload['active'] == true)
                typingUsers[id] = DateTime.now();
              else
                typingUsers.remove(id);
            });
        },
      );
      c.onPresenceSync((_) {
        if (mounted)
          setState(
            () => onlineUsers = c
                .presenceState()
                .expand((state) => state.presences)
                .map((p) => p.payload['userId'].toString())
                .toSet(),
          );
      });
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
  }

  @override
  void dispose() {
    typingTimer?.cancel();
    staleTimer?.cancel();
    readSubscription?.cancel();
    text.dispose();
    if (widget.repo is SupabaseSocialRepository)
      unawaited(
        (widget.repo as SupabaseSocialRepository).closeConversation(widget.id),
      );
    widget.repo
        .command('typing', {'conversationId': widget.id, 'active': false})
        .catchError((_) => null);
    super.dispose();
  }

  void typing() {
    if (DateTime.now().difference(lastTyping).inSeconds >= 3) {
      lastTyping = DateTime.now();
      widget.repo
          .command('typing', {'conversationId': widget.id, 'active': true})
          .catchError((_) => null);
    }
    typingTimer?.cancel();
    typingTimer = Timer(
      const Duration(seconds: 4),
      () => widget.repo
          .command('typing', {'conversationId': widget.id, 'active': false})
          .catchError((_) => null),
    );
  }

  Future<void> send({Json? image}) async {
    if (busy || (text.text.trim().isEmpty && image == null)) return;
    setState(() => busy = true);
    try {
      await widget.repo.command('sendMessage', {
        'conversationId': widget.id,
        'text': text.text.trim(),
        'media': image,
      });
      text.clear();
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: StreamList(
        compact: true,
        stream: widget.repo.conversations(),
        builder: (cs) {
          final c = cs.where((c) => c['id'] == widget.id).firstOrNull;
          return Text(c?['title'] ?? 'Conversation');
        },
      ),
      actions: [
        TextButton(
          onPressed: () => attempt(context, () async {
            await widget.repo.command('leaveConversation', {
              'conversationId': widget.id,
            });
            if (context.mounted) Navigator.pop(context);
          }),
          child: const Text('Leave'),
        ),
      ],
    ),
    body: Column(
      children: [
        Expanded(
          child: StreamList(
            stream: widget.repo.conversations(),
            builder: (cs) {
              final conv = cs.where((c) => c['id'] == widget.id).firstOrNull;
              return StreamList(
                stream: widget.repo.collection(
                  'conversations/${widget.id}/messages',
                  order: 'createdAt',
                  descending: true,
                ),
                builder: (messages) => messages.isEmpty
                    ? const EmptyState(
                        'A new connection',
                        'Say hello.',
                        icon: 'chat',
                      )
                    : ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.all(20),
                        itemCount: messages.length,
                        itemBuilder: (context, i) {
                          final m = messages[i];
                          final own = m['authorId'] == widget.repo.uid;
                          final deliveries = Map<String, dynamic>.from(
                            conv?['deliveredAt'] ?? {},
                          );
                          final delivered = deliveries.entries.any(
                            (e) =>
                                e.key != widget.repo.uid &&
                                m['createdAt'] != null &&
                                e.value.compareTo(m['createdAt']) >= 0,
                          );
                          final reads = Map<String, dynamic>.from(
                            conv?['readAt'] ?? {},
                          );
                          final seen = reads.entries.any(
                            (e) =>
                                e.key != widget.repo.uid &&
                                m['createdAt'] != null &&
                                e.value.compareTo(m['createdAt']) >= 0,
                          );
                          return Align(
                            alignment: own
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 400),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(15),
                                decoration: BoxDecoration(
                                  color: own
                                      ? Theme.of(
                                          context,
                                        ).colorScheme.primaryContainer
                                      : Theme.of(
                                          context,
                                        ).colorScheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (!own)
                                      StreamBuilder<Json?>(
                                        stream: widget.repo.user(m['authorId']),
                                        builder: (context, u) => Text(
                                          u.data?['name'] ?? 'Member',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    if (m['media'] != null)
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: RemoteImage(
                                          m['media']['url'],
                                          scope: Map<String, dynamic>.from(
                                            m['media'],
                                          ),
                                          height: 180,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              const Text('Image unavailable'),
                                        ),
                                      ),
                                    if (own)
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: IconButton(
                                          tooltip: 'Delete my message',
                                          icon: const VIcon('close', size: 16),
                                          onPressed: () => attempt(
                                            context,
                                            () => widget.repo
                                                .command('deleteMessage', {
                                                  'conversationId': widget.id,
                                                  'messageId': m['id'],
                                                }),
                                          ),
                                        ),
                                      ),
                                    if ((m['text'] ?? '').isNotEmpty)
                                      Text(
                                        m['text'],
                                        style: const TextStyle(height: 1.5),
                                      ),
                                    const SizedBox(height: 5),
                                    Text(
                                      '${relativeTime(m['createdAt'])}${own ? (seen
                                                ? ' · Read'
                                                : delivered
                                                ? ' · Delivered'
                                                : ' · Sent') : ''}',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              );
            },
          ),
        ),
        if (typingUsers.keys.any((id) => id != widget.repo.uid))
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text('Someone is typing…'),
          ),
        if (onlineUsers.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(4),
            child: Text('${onlineUsers.length} online in this conversation'),
          ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Share image',
                  onPressed: busy
                      ? null
                      : () async {
                          setState(() => busy = true);
                          Json? image;
                          await attempt(context, () async {
                            final list = await pickMedia(
                              widget.repo,
                              imagesOnly: true,
                              maxFiles: 1,
                              bucket: 'chat-attachments',
                            );
                            if (list.isNotEmpty) image = list.first;
                          });
                          if (mounted) setState(() => busy = false);
                          if (image != null) await send(image: image);
                        },
                  icon: const VIcon('image'),
                ),
                Expanded(
                  child: TextField(
                    controller: text,
                    onChanged: (_) => typing(),
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      hintText: 'Write a message…',
                      counterText: '',
                    ),
                    onSubmitted: (_) => send(),
                  ),
                ),
                IconButton.filled(
                  tooltip: 'Send message',
                  onPressed: busy ? null : send,
                  icon: VIcon(
                    'send',
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
