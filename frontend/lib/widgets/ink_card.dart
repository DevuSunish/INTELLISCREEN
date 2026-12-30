import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// The app's card: a tint, an ink outline and a flat offset shadow.
class InkCard extends StatelessWidget {
  const InkCard({
    super.key,
    this.color = AppColors.surfaceWhite,
    this.padding = const EdgeInsets.all(18),
    this.margin = EdgeInsets.zero,
    this.onTap,
    required this.child,
  });

  final Color color;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppShapes.card);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: AppShapes.flatShadow,
      ),
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: AppShapes.ink,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// A small outlined pill, for tags and details.
class InkChip extends StatelessWidget {
  const InkChip(
    this.text, {
    super.key,
    this.icon,
    this.color = AppColors.surfaceWhite,
  });

  final String text;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: AppColors.navy),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.navy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A big headline whose [highlight] sits in a coloured pill.
class HighlightHeadline extends StatelessWidget {
  const HighlightHeadline(
    this.text, {
    super.key,
    required this.highlight,
    this.color = AppColors.textHeading,
  });

  final String text;
  final String highlight;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 30,
      height: 1.15,
      fontWeight: FontWeight.w800,
      color: color,
    );
    return Semantics(
      header: true,
      label: '$text $highlight',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: style),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.fromLTRB(10, 2, 12, 4),
            decoration: BoxDecoration(
              color: AppColors.spark,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              highlight,
              style: style.copyWith(color: AppColors.navy),
            ),
          ),
        ],
      ),
    );
  }
}
