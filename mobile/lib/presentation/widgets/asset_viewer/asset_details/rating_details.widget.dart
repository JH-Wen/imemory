import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/constants/enums.dart';
import 'package:immich_mobile/data/store.dart';
import 'package:immich_mobile/domain/models/exif.model.dart';
import 'package:immich_mobile/extensions/build_context_extensions.dart';
import 'package:immich_mobile/extensions/theme_extensions.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/presentation/widgets/asset_viewer/rating_bar.widget.dart';
import 'package:immich_mobile/providers/infrastructure/action.provider.dart';
import 'package:immich_mobile/providers/infrastructure/readonly_mode.provider.dart';

class RatingDetails extends ConsumerWidget {
  final ExifInfo? exifInfo;

  const RatingDetails({super.key, this.exifInfo});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isRatingEnabled = ref
        .watch(Store.userMetadata.preferences())
        .maybeWhen(data: (prefs) => prefs?.ratingsEnabled ?? false, orElse: () => false);

    if (!isRatingEnabled) {
      return const SizedBox.shrink();
    }
    // 只读模式下星级只能看：上游查看器仍可能从收藏 / 归档直接进入。
    final readOnly = ref.watch(readonlyModeProvider);

    return Padding(
      padding: const EdgeInsets.only(left: 16.0, top: 16.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(
            context.t.rating,
            style: context.textTheme.labelLarge?.copyWith(color: context.colorScheme.onSurfaceSecondary),
          ),
          IgnorePointer(
            ignoring: readOnly,
            child: RatingBar(
              initialRating: exifInfo?.rating?.toDouble() ?? 0,
              filledColor: context.themeData.colorScheme.primary,
              unfilledColor: context.themeData.colorScheme.onSurface.withAlpha(100),
              itemSize: 40,
              onRatingUpdate: (rating) async {
                await ref.read(actionProvider.notifier).updateRating(ActionSource.viewer, rating);
              },
              onClearRating: () async {
                await ref.read(actionProvider.notifier).updateRating(ActionSource.viewer, null);
              },
            ),
          ),
        ],
      ),
    );
  }
}
