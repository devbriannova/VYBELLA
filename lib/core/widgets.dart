import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'icons.dart';
import 'media.dart';

class Brand extends StatelessWidget {
  final double size;
  final bool wordmark;
  const Brand({super.key, this.size = 42, this.wordmark = true});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SvgPicture.asset(
        'assets/brand/symbol-violet.svg',
        width: size,
        height: size,
      ),
      if (wordmark) ...[
        const SizedBox(width: 10),
        Text(
          'VYBELLA',
          style: TextStyle(
            fontSize: size * .49,
            fontWeight: FontWeight.w800,
            letterSpacing: 2,
          ),
        ),
      ],
    ],
  );
}

/// Visible only when the repository returns the server-provisioned founder title.
class AdministratorBadge extends StatelessWidget {
  final String title;
  const AdministratorBadge({super.key, required this.title});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Verified VYBELLA administrator: $title',
    child: Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF7353E6), Color(0xFFAC72EE)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7353E6).withValues(alpha: .18),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const VIcon('check', color: Colors.white, size: 20),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              '$title · Verified',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class Avatar extends StatelessWidget {
  final Map<String, dynamic>? user;
  final double radius;
  const Avatar(this.user, {super.key, this.radius = 23});
  @override
  Widget build(BuildContext context) {
    final url = user?['photoUrl'] as String?;
    final name = (user?['name'] as String?) ?? 'Member';
    return CircleAvatar(
      radius: radius,
      backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
      child: url != null && url.isNotEmpty
          ? ClipOval(
              child: RemoteImage(
                url,
                width: radius * 2,
                height: radius * 2,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Text(
                  name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
                ),
              ),
            )
          : Text(name.isEmpty ? '?' : name.substring(0, 1).toUpperCase()),
    );
  }
}

class EmptyState extends StatelessWidget {
  final String title, body, icon;
  const EmptyState(this.title, this.body, {super.key, this.icon = 'explore'});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        VIcon(icon, size: 38, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 18),
        Text(
          title,
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(body, textAlign: TextAlign.center),
      ],
    ),
  );
}

class Skeleton extends StatelessWidget {
  const Skeleton({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading content',
    child: Column(
      children: List.generate(
        3,
        (_) => Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 24,
                  width: 160,
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                ),
                const SizedBox(height: 18),
                Container(
                  height: 150,
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class StreamList extends StatelessWidget {
  final Stream<List<Map<String, dynamic>>> stream;
  final Widget Function(List<Map<String, dynamic>>) builder;
  final bool compact;
  const StreamList({
    super.key,
    required this.stream,
    required this.builder,
    this.compact = false,
  });
  @override
  Widget build(BuildContext context) =>
      StreamBuilder<List<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, s) {
          if (s.hasError)
            return compact
                ? const Tooltip(
                    message: 'Could not load. Check your connection.',
                    child: VIcon('flag'),
                  )
                : const EmptyState(
                    'Could not load this page',
                    'Check your connection and try again.',
                  );
          if (!s.hasData)
            return compact
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Skeleton();
          return builder(s.data!);
        },
      );
}

void toast(BuildContext context, String text) {
  if (context.mounted)
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

Future<void> attempt(
  BuildContext context,
  Future<dynamic> Function() action, {
  String? success,
}) async {
  try {
    await action();
    if (context.mounted && success != null) toast(context, success);
  } catch (e) {
    if (context.mounted) toast(context, friendlyError(e));
  }
}

String friendlyError(Object e) {
  final text = e.toString().toLowerCase();
  if (text.contains('23505') || text.contains('duplicate key'))
    return 'That username is already taken. Please choose another.';
  if (text.contains('user_already_exists') ||
      text.contains('already registered'))
    return 'An account may already use this contact. Sign in or reset your password.';
  if (text.contains('invalid login credentials'))
    return 'Email or password is incorrect. Please try again.';
  if (text.contains('email not confirmed') ||
      text.contains('email_not_confirmed'))
    return 'Verify your email first. You can resend the link from the verification screen.';
  if (text.contains('over_email_send_rate_limit') ||
      text.contains('over_sms_send_rate_limit') ||
      text.contains('429') ||
      text.contains('rate limit'))
    return 'Too many requests. Wait before trying again.';
  if (text.contains('otp_expired') || text.contains('expired'))
    return 'This link or code has expired or was already used. Request a new one.';
  if (text.contains('sms') &&
      (text.contains('provider') || text.contains('not configured')))
    return 'SMS delivery is not available. Please use email or contact support.';
  if (text.contains('smtp') ||
      text.contains('error sending confirmation') ||
      text.contains('error sending recovery'))
    return 'The email provider could not accept this request. Please try later or contact support.';
  if (text.contains('canceled') ||
      text.contains('cancelled') ||
      text.contains('access_denied'))
    return 'Sign-in was cancelled. You can try again or use another method.';
  if (text.contains('pgrst202') || text.contains('42883'))
    return 'A required server upgrade has not been deployed yet. Please contact support.';
  if (text.contains('network') ||
      text.contains('socketexception') ||
      text.contains('failed host lookup'))
    return 'You appear to be offline. Please try again.';
  if (text.contains('42501') || text.contains('permission denied'))
    return 'A verified active account is required for this action.';
  if (text.contains('jwt') || text.contains('unauthenticated'))
    return 'Please sign in again.';
  if (text.contains('identity') && text.contains('conflict'))
    return 'This identity belongs to another account. Sign in to that account or contact support.';
  if (e is FormatException) return e.message;
  return 'This request could not be completed. Please try again or contact support.';
}

String relativeTime(dynamic value) {
  if (value == null) return 'Just now';
  final DateTime time = value is DateTime
      ? value
      : DateTime.parse(value.toString());
  final d = DateTime.now().difference(time);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  if (d.inDays < 7) return '${d.inDays}d';
  return '${time.day}/${time.month}/${time.year}';
}
