import 'package:flutter/material.dart';

import '../models/adaptive.dart';
import '../models/json_utils.dart';
import '../theme/app_colors.dart';
import 'ink_card.dart';

/// Where a child is in one skill, the tests that led there, and how much was
/// trained.
class SkillLevels extends StatelessWidget {
  const SkillLevels({
    super.key,
    required this.skill,
    required this.done,
    required this.trained,
  });

  final AdaptiveSkill skill;
  final List<AdaptiveResult> done;
  final List<AdaptiveResult> trained;

  static const _count = 5;

  @override
  Widget build(BuildContext context) {
    final last = done.lastOrNull;
    final path = [
      if (done.isNotEmpty) done.first.startLevel,
      for (final d in done) d.endLevel,
    ];
    final shown = path.length > 6 ? path.sublist(path.length - 6) : path;
    return InkCard(
      margin: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  skill.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                last == null
                    ? 'No test yet'
                    : 'Level ${last.endLevel} of $_count',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          if (last != null) ...[
            const SizedBox(height: 10),
            ExcludeSemantics(
              child: Row(
                children: [
                  for (var i = 1; i <= _count; i++)
                    Expanded(
                      child: Container(
                        height: 12,
                        margin: EdgeInsets.only(right: i == _count ? 0 : 5),
                        decoration: BoxDecoration(
                          color: i <= last.endLevel
                              ? AppColors.primaryBtn
                              : AppColors.surfaceWhite,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: AppColors.border,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Levels so far: ${shown.join(', then ')}',
              style: const TextStyle(fontSize: 14),
            ),
            Text(
              'Last test ${formatDate(last.date)}: ${last.correct} of '
              '${last.questions} right',
              style: const TextStyle(
                fontSize: 13.5,
                color: AppColors.textMuted,
              ),
            ),
          ],
          if (trained.isNotEmpty)
            Text(
              'Trained ${trained.length} '
              '${trained.length == 1 ? 'time' : 'times'}, last on '
              '${formatDate(trained.last.date)}: ${trained.last.correct} of '
              '${trained.last.questions} right at the first try',
              style: const TextStyle(
                fontSize: 13.5,
                color: AppColors.textMuted,
              ),
            ),
        ],
      ),
    );
  }
}
