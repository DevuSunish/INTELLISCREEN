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

/// Where the reader is: a wide bar for the current page, dots for the rest.
class PaginationDots extends StatelessWidget {
  const PaginationDots({super.key, required this.count, required this.page});

  final int count;
  final int page;

  @override
  Widget build(BuildContext context) {
    // Too many dots for one line, as in a module with 30 questions.
    if (count > 12) {
      return Semantics(
        label: 'Page ${page + 1} of $count',
        excludeSemantics: true,
        child: LinearProgressIndicator(
          value: (page + 1) / count,
          minHeight: 8,
          borderRadius: BorderRadius.circular(8),
          color: AppColors.navy,
          backgroundColor: AppColors.navy.withValues(alpha: 0.2),
        ),
      );
    }
    return Semantics(
      label: 'Page ${page + 1} of $count',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == page ? 26 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: i == page
                    ? AppColors.navy
                    : AppColors.navy.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
        ],
      ),
    );
  }
}

/// The main button, fixed under the page, with an optional line above it.
class BottomDock extends StatelessWidget {
  const BottomDock({super.key, this.header, required this.child});

  final Widget? header;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (header != null) ...[header!, const SizedBox(height: 12)],
            child,
          ],
        ),
      ),
    ),
  );
}
