import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Emojis offered on the group screen (screen 8), in this order.
const List<String> kGroupEmojis = <String>[
  '🎓', '🏠', '🏖️', '🍱', '🏸', '✈️', '🎉', '🍕', '☕', '🎬', '⚽', '🛒', '🏏', '🎂', '🚗', '🎮', '💼', //
];

/// Icons offered on the Icons side, stored by name (groups.icon_value).
const Map<String, IconData> kGroupSymbols = <String, IconData>{
  'group': Icons.group_rounded,
  'home': Icons.home_rounded,
  'restaurant': Icons.restaurant_rounded,
  'local_cafe': Icons.local_cafe_rounded,
  'flight': Icons.flight_rounded,
  'beach_access': Icons.beach_access_rounded,
  'school': Icons.school_rounded,
  'work': Icons.work_rounded,
  'sports_cricket': Icons.sports_cricket_rounded,
  'sports_soccer': Icons.sports_soccer_rounded,
  'fitness_center': Icons.fitness_center_rounded,
  'celebration': Icons.celebration_rounded,
  'movie': Icons.movie_rounded,
  'shopping_cart': Icons.shopping_cart_rounded,
  'directions_car': Icons.directions_car_rounded,
  'music_note': Icons.music_note_rounded,
  'pets': Icons.pets_rounded,
  'favorite': Icons.favorite_rounded,
};

/// A group's emoji or icon in a soft rounded square.
class GroupIcon extends StatelessWidget {
  const GroupIcon({super.key, required this.kind, required this.value, this.size = 44});

  final String kind;
  final String value;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.brandTint, borderRadius: BorderRadius.circular(size * 0.3)),
        child: kind == 'symbol'
            ? Icon(kGroupSymbols[value] ?? Icons.group_rounded, color: c.brand, size: size * 0.55)
            : Text(value, style: TextStyle(fontSize: size * 0.5, height: 1)),
      ),
    );
  }
}
