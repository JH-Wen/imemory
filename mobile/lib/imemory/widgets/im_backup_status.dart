import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_format.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/widgets/im_controls.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';

/// 首页 / 设置里的一枚备份状态条。
///
/// 一个图标负责「现在是什么状态」，一圈细环负责「做到哪儿了」，一行字负责
/// 「还有多少」。不铺开卡片、不列文件：用户想知道的两件事——在不在备份、
/// 还剩多少——一眼就能读完；要点进去才看细节。
class ImBackupStrip extends StatelessWidget {
  const ImBackupStrip({super.key, required this.backup, this.onTap, this.detailed = false});

  final ImBackupSummary? backup;
  final VoidCallback? onTap;
  final bool detailed;

  @override
  Widget build(BuildContext context) {
    final summary = backup;
    if (summary == null) {
      return const SizedBox.shrink();
    }
    final colors = context.im;
    final strings = ImStrings.of(context);
    final (icon, label, tint) = _describe(summary, strings);
    final foreground = tint ?? colors.sageDeep;
    final ringValue = summary.enabled ? (summary.hasData ? summary.ratio : 0.06) : 0.0;

    return ImPress(
      onTap: onTap,
      borderRadius: ImRadius.brPill,
      haptic: onTap != null,
      child: Container(
        padding: EdgeInsets.fromLTRB(ImSpace.sm, detailed ? ImSpace.md : 6, ImSpace.md, detailed ? ImSpace.md : 6),
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: colors.brightness == Brightness.dark ? 0.55 : 0.72),
          borderRadius: BorderRadius.circular(ImRadius.pill),
          border: Border.all(color: colors.line.withValues(alpha: 0.7), width: 0.7),
        ),
        child: Row(
          children: [
            SizedBox.square(
              dimension: detailed ? 34 : 28,
              child: ImProgressRing(
                value: summary.isComplete ? 1 : ringValue,
                size: detailed ? 34 : 28,
                stroke: detailed ? 3 : 2.4,
                color: summary.isComplete ? colors.sage : foreground,
                trackColor: colors.line.withValues(alpha: 0.5),
                semanticLabel: strings('backup.title'),
                child: summary.isRunning
                    ? ImIcon(ImGlyph.cloud, size: detailed ? 15 : 13, color: foreground, strokeWidth: 1.7)
                    : ImIcon(icon, size: detailed ? 15 : 13, color: foreground, strokeWidth: 1.7),
              ),
            ),
            const SizedBox(width: ImSpace.sm),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ImType.caption.copyWith(color: colors.inkSoft, fontSize: detailed ? 12 : 11, letterSpacing: 0.1),
              ),
            ),
            if (summary.isRunning && summary.hasData) ...[
              const SizedBox(width: ImSpace.sm),
              Text(
                '${(summary.ratio * 100).round()}%',
                style: ImType.caption.copyWith(
                  color: foreground,
                  fontSize: detailed ? 11.5 : 10.5,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
            if (onTap != null) ...[
              const SizedBox(width: 2),
              ImIcon(ImGlyph.chevronRight, size: 13, color: colors.inkFaint),
            ],
          ],
        ),
      ),
    );
  }

  (ImGlyph, String, Color?) _describe(ImBackupSummary summary, ImStrings strings) {
    if (!summary.enabled) {
      return (ImGlyph.pause, strings('backup.off'), null);
    }
    if (summary.error) {
      return (ImGlyph.refresh, strings('backup.error'), null);
    }
    if (summary.failed > 0) {
      return (ImGlyph.refresh, strings('backup.failed', args: {'n': summary.failed}), null);
    }
    if (summary.uploading > 0) {
      return (
        ImGlyph.cloud,
        strings('backup.uploading', args: {'done': imCount(summary.backedUp), 'total': imCount(summary.total)}),
        null,
      );
    }
    if (summary.processing > 0) {
      return (ImGlyph.clock, strings('backup.preparingCount', args: {'n': imCount(summary.processing)}), null);
    }
    if (summary.syncing) {
      return (ImGlyph.refresh, strings('backup.checking'), null);
    }
    if (summary.isComplete) {
      return (ImGlyph.check, strings('backup.complete', args: {'n': imCount(summary.total)}), null);
    }
    if (summary.hasData && summary.remaining > 0) {
      return (ImGlyph.cloud, strings('backup.remaining', args: {'n': imCount(summary.remaining)}), null);
    }
    return (ImGlyph.cloud, strings('backup.unknown'), null);
  }
}
