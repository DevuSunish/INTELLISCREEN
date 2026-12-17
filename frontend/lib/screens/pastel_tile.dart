import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// A rounded pastel row used by the Children and Tests lists.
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: _tints[index % _tints.length],
        borderRadius: BorderRadius.circular(26),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppColors.surfaceWhite,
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
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.navy,
                          ),
                        ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceWhite,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          tag,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navy,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (onTap != null)
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.navy,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
