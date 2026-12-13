import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class VIcon extends StatelessWidget {
  final String name;
  final double size;
  final Color? color;
  const VIcon(this.name, {super.key, this.size = 22, this.color});
  static const paths = {
    'home':
        '<path d="m3 10 9-7 9 7v10a1 1 0 0 1-1 1h-5v-7H9v7H4a1 1 0 0 1-1-1Z"/>',
    'explore': '<circle cx="12" cy="12" r="9"/><path d="m16 8-3 5-5 3 3-5Z"/>',
    'create':
        '<rect x="3" y="3" width="18" height="18" rx="6"/><path d="M12 7v10M7 12h10"/>',
    'chat':
        '<path d="M21 11a8 8 0 0 1-8 8H7l-4 3V11a9 9 0 0 1 18 0Z"/><path d="M7 10h10M7 14h6"/>',
    'profile':
        '<circle cx="12" cy="8" r="4"/><path d="M4 22v-3a8 8 0 0 1 16 0v3"/>',
    'bell': '<path d="M5 16V9a7 7 0 0 1 14 0v7l2 2H3ZM10 21h4"/>',
    'heart':
        '<path d="M12 21 3.5 13A5.5 5.5 0 0 1 12 6a5.5 5.5 0 0 1 8.5 7Z"/>',
    'bookmark': '<path d="M5 3h14v19l-7-5-7 5Z"/>',
    'share': '<path d="M12 16V3m-5 5 5-5 5 5M5 12H3v9h18v-9h-2"/>',
    'repost': '<path d="m4 7 3-3 3 3M7 4v13h12m1 0-3 3-3-3M17 20V7H5"/>',
    'search': '<circle cx="10" cy="10" r="7"/><path d="m15 15 6 6"/>',
    'settings':
        '<path d="m9 3-1 3-3 1 1 3-2 2 2 2-1 3 3 1 1 3h6l1-3 3-1-1-3 2-2-2-2 1-3-3-1-1-3Z"/><circle cx="12" cy="12" r="3"/>',
    'image':
        '<rect x="3" y="3" width="18" height="18" rx="4"/><circle cx="8" cy="8" r="1.5"/><path d="m3 17 5-5 4 4 4-6 5 7"/>',
    'send': '<path d="m3 3 19 9-19 9 4-9Zm4 9h15"/>',
    'close': '<path d="m6 6 12 12M6 18 18 6"/>',
    'back': '<path d="m15 4-8 8 8 8"/>',
    'check': '<path d="m4 12 5 5L20 6"/>',
    'more':
        '<circle cx="5" cy="12" r="1"/><circle cx="12" cy="12" r="1"/><circle cx="19" cy="12" r="1"/>',
    'eye':
        '<path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12Z"/><circle cx="12" cy="12" r="3"/>',
    'lock':
        '<rect x="4" y="10" width="16" height="11" rx="3"/><path d="M8 10V6a4 4 0 0 1 8 0v4"/>',
    'logout': '<path d="M10 3H3v18h7m4-15 6 6-6 6M8 12h12"/>',
    'sun':
        '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1 1M18 18l1 1M5 19l1-1M18 6l1-1"/>',
    'flag': '<path d="M5 22V3h14l-3 5 3 5H5"/>',
    'play': '<path d="m8 4 12 8-12 8Z"/>',
  };
  @override
  Widget build(BuildContext context) => SvgPicture.string(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="${(color ?? Theme.of(context).colorScheme.onSurface).toHex()}" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">${paths[name] ?? paths['explore']}</svg>',
    width: size,
    height: size,
  );
}

extension HexColor on Color {
  String toHex() => '#${toARGB32().toRadixString(16).substring(2)}';
}
