import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';

/// An outlined pastel row used by the Children and Tests lists.
class PastelTile extends StatelessWidget {
  const PastelTile({
    super.key,
    required this.index,
    required this.icon,
    required this.title,
    required this.lines,
    required this.tag,
    required this.onTap,
  });

  /// Position in the list; neighbours get different pastels.
  final int index;
  final IconData icon;
  final String title;
  final List<String> lines;
  final String tag;
  final VoidCallback? onTap;

  static const _tints = [
    AppColors.surfaceSky,
    AppColors.pink,
    AppColors.peach,
    AppColors.lavender,
  ];

  @override
  Widget build(BuildContext context) {
    return InkCard(
      margin: const EdgeInsets.only(bottom: 16),
      color: _tints[index % _tints.length],
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.surfaceWhite,
              shape: BoxShape.circle,
              border: AppShapes.inkBorder,
            ),
            child: Icon(icon, color: AppColors.navy),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
                for (final line in lines)
                  Text(
                    line,
                    style: const TextStyle(fontSize: 13, color: AppColors.navy),
                  ),
                const SizedBox(height: 8),
                InkChip(tag),
              ],
            ),
          ),
          if (onTap != null)
            const Icon(Icons.chevron_right_rounded, color: AppColors.navy),
        ],
      ),
    );
  }
}
