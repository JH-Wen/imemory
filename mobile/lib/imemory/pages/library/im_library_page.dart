import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_format.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/providers/im_providers.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_photo_mosaic.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';

enum ImLibraryFilter { all, photos, videos, favorites }

/// 时光流：按天分组的照片墙。首屏之外的照片在滚到底时继续取。
class ImLibraryPage extends ConsumerStatefulWidget {
  const ImLibraryPage({
    super.key,
    this.previewData,
    this.previewLoading = false,
    this.initialFilter = ImLibraryFilter.all,
    this.onOpenPhotos,
    this.onSetUpBackup,
  });

  final ImLibraryData? previewData;
  final bool previewLoading;
  final ImLibraryFilter initialFilter;
  final void Function(List<ImPhotoRef> photos, int index)? onOpenPhotos;
  final VoidCallback? onSetUpBackup;

  @override
  ConsumerState<ImLibraryPage> createState() => _ImLibraryPageState();
}

class _ImLibraryPageState extends ConsumerState<ImLibraryPage> {
  late ImLibraryFilter _filter;
  late final ScrollController _scroll;
  var _dense = false;
  var _autoLoading = false;

  /// 收藏单独走收藏时间线：主时间线不含已归档的照片。
  ImLibraryScope get _scope =>
      _filter == ImLibraryFilter.favorites ? ImLibraryScope.favorites : ImLibraryScope.timeline;

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
    _scroll = ScrollController()..addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (widget.previewData != null || !_scroll.hasClients) {
      return;
    }
    if (_scroll.position.extentAfter < 600) {
      unawaited(ref.read(imLibraryProvider(_scope).notifier).loadMore());
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ImStrings.of(context);
    final async = widget.previewData != null
        ? AsyncValue.data(widget.previewData!)
        : ref.watch(imLibraryProvider(_scope));
    final data = async.valueOrNull ?? const ImLibraryData.empty();
    final loading = widget.previewLoading || (async.isLoading && !async.hasValue);
    final groups = _applyFilter(data.groups);

    // 视频可能落在还没加载的页里；筛选后为空时继续往后取，而不是立刻报「这里还没有照片」。
    if (widget.previewData == null &&
        groups.isEmpty &&
        data.hasMore &&
        !data.loadingMore &&
        !data.loadFailed &&
        !loading) {
      if (!_autoLoading) {
        _autoLoading = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _autoLoading = false;
          if (mounted) {
            unawaited(ref.read(imLibraryProvider(_scope).notifier).loadMore());
          }
        });
      }
    }

    return ImPage(
      title: strings('library.title'),
      eyebrow: 'iMEMORY · MOMENTS',
      subtitle: data.total == 0 ? null : '${data.total}',
      actions: [
        ImCircleButton(
          icon: ImIcon(_dense ? ImGlyph.photo : ImGlyph.grid, size: 19),
          onTap: () => setState(() => _dense = !_dense),
          semanticLabel: 'Density',
        ),
      ],
      padding: false,
      child: CustomScrollView(
        controller: _scroll,
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        slivers: [
          SliverToBoxAdapter(
            child: _FilterBar(filter: _filter, onChanged: (value) => setState(() => _filter = value)),
          ),
          if (loading && groups.isEmpty)
            const _LibrarySkeleton()
          else if (groups.isEmpty && data.loadFailed)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _LibraryError(onRetry: () => ref.invalidate(imLibraryProvider(_scope))),
            )
          else if (groups.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              // 收藏为空只说明还没收藏，不代表图库没备份，不能再引导去设置备份。
              child: _scope == ImLibraryScope.favorites
                  ? _LibraryEmpty(
                      title: strings('library.favoritesEmptyTitle'),
                      body: strings('library.favoritesEmptyBody'),
                    )
                  : _LibraryEmpty(
                      title: strings('library.emptyTitle'),
                      body: strings('library.emptyBody'),
                      actionLabel: strings('library.emptyAction'),
                      onSetUpBackup: data.total == 0 ? widget.onSetUpBackup : null,
                    ),
            )
          else ...[
            SliverList(
              delegate: SliverChildListDelegate([
                for (final group in groups) ...[
                  _DayHeader(day: group.day, count: group.photos.length),
                  for (final (start, chunk) in imPhotoChunks(group.photos))
                    ImPhotoMosaic(
                      photos: chunk,
                      columns: _dense ? 4 : 3,
                      onOpen: (index) => widget.onOpenPhotos?.call(group.photos, start + index),
                    ),
                ],
              ]),
            ),
            if (data.loadingMore)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: ImSpace.xl),
                  child: Center(child: ImSpinner(size: 16)),
                ),
              ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
      ),
    );
  }

  List<ImDayGroup> _applyFilter(List<ImDayGroup> groups) {
    if (_filter == ImLibraryFilter.all) {
      return groups;
    }
    return [
      for (final group in groups)
        if (group.photos.where(_matches).toList(growable: false) case final photos when photos.isNotEmpty)
          ImDayGroup(day: group.day, photos: photos),
    ];
  }

  bool _matches(ImPhotoRef photo) {
    return switch (_filter) {
      ImLibraryFilter.all => true,
      ImLibraryFilter.photos => !photo.isVideo,
      ImLibraryFilter.videos => photo.isVideo,
      ImLibraryFilter.favorites => photo.isFavorite,
    };
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.filter, required this.onChanged});

  final ImLibraryFilter filter;
  final ValueChanged<ImLibraryFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final strings = ImStrings.of(context);
    final entries = [
      (ImLibraryFilter.all, strings('library.all')),
      (ImLibraryFilter.photos, strings('library.photos')),
      (ImLibraryFilter.videos, strings('library.videos')),
      (ImLibraryFilter.favorites, strings('library.favorites')),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.lg),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            for (final entry in entries) ...[
              ImPress(
                onTap: () => onChanged(entry.$1),
                borderRadius: ImRadius.brPill,
                child: AnimatedContainer(
                  duration: ImMotion.fast,
                  padding: const EdgeInsets.symmetric(horizontal: ImSpace.lg, vertical: 9),
                  decoration: BoxDecoration(
                    color: filter == entry.$1 ? context.im.sage : context.im.surface.withValues(alpha: 0.7),
                    borderRadius: ImRadius.brPill,
                    border: Border.all(
                      color: filter == entry.$1 ? Colors.transparent : context.im.line.withValues(alpha: 0.8),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    entry.$2,
                    style: ImType.label.copyWith(
                      color: filter == entry.$1 ? context.im.onSage : context.im.inkSoft,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: ImSpace.sm),
            ],
          ],
        ),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.count});

  final DateTime day;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final local = day.toLocal();
    final relative = imRelativeDay(context, day);
    final weekday = imDateLine(context, local).split('·').last.trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(ImSpace.page, ImSpace.lg, ImSpace.page, ImSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(local.day.toString().padLeft(2, '0'), style: ImType.numeral.copyWith(color: colors.ink, fontSize: 30)),
          const SizedBox(width: ImSpace.sm),
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  relative == '${local.day}' ? weekday : relative,
                  style: ImType.label.copyWith(color: colors.inkSoft),
                ),
                const SizedBox(height: 1),
                Text(
                  relative == '${local.day}' ? '${local.month}月' : weekday,
                  style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 10),
                ),
              ],
            ),
          ),
          const SizedBox(width: ImSpace.md),
          const Expanded(
            child: Padding(padding: EdgeInsets.only(bottom: 6), child: ImRule()),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 4, left: ImSpace.sm),
            child: Text(
              strings('common.photos', args: {'n': count}),
              style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }
}

class _LibrarySkeleton extends StatelessWidget {
  const _LibrarySkeleton();

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: ImSpace.page),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 5,
          mainAxisSpacing: 5,
        ),
        itemCount: 12,
        itemBuilder: (context, index) => ImShimmer(radius: 10, child: ColoredBox(color: colors.surfaceMuted)),
      ),
    );
  }
}

class _LibraryError extends StatelessWidget {
  const _LibraryError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(ImSpace.xxxl, ImSpace.xl, ImSpace.xxxl, 120),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ImIcon(ImGlyph.refresh, size: 30, color: colors.inkFaint),
          const SizedBox(height: ImSpace.lg),
          Text(
            strings('common.failed'),
            textAlign: TextAlign.center,
            style: ImType.bodySmall.copyWith(color: colors.inkSoft),
          ),
          const SizedBox(height: ImSpace.lg),
          FilledButton(onPressed: onRetry, child: Text(strings('common.retry'))),
        ],
      ),
    );
  }
}

class _LibraryEmpty extends StatelessWidget {
  const _LibraryEmpty({required this.title, required this.body, this.actionLabel, this.onSetUpBackup});

  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onSetUpBackup;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Padding(
      padding: const EdgeInsets.fromLTRB(ImSpace.xxxl, ImSpace.xl, ImSpace.xxxl, 120),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: Image.asset(
              'assets/imemory/illustrations/empty_library.webp',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
          ),
          const SizedBox(height: ImSpace.xxl),
          Text(title, style: ImType.title.copyWith(color: colors.ink)),
          const SizedBox(height: ImSpace.sm),
          Text(
            body,
            textAlign: TextAlign.center,
            style: ImType.bodySmall.copyWith(color: colors.inkFaint),
          ),
          if (onSetUpBackup != null && actionLabel != null) ...[
            const SizedBox(height: ImSpace.xl),
            FilledButton(onPressed: onSetUpBackup, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}
