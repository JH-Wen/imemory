import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/providers/im_providers.dart';
import 'package:immich_mobile/imemory/widgets/im_date_picker.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_photo.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';

/// 搜索：一个安静的输入框 + 六扇门。用户不需要先想「按什么搜」，门就在眼前。
class ImSearchPage extends ConsumerStatefulWidget {
  const ImSearchPage({
    super.key,
    this.previewResults,
    this.previewQuery,
    this.onOpenPeople,
    this.onOpenPlaces,
    this.onOpenDates,
    this.onOpenVideos,
    this.onOpenArchive,
    this.onOpenThings,
    this.onOpenPhotos,
  });

  final List<ImPhotoRef>? previewResults;
  final String? previewQuery;
  final VoidCallback? onOpenPeople;
  final VoidCallback? onOpenPlaces;
  final VoidCallback? onOpenDates;
  final VoidCallback? onOpenVideos;
  final VoidCallback? onOpenArchive;
  final VoidCallback? onOpenThings;
  final void Function(
    List<ImPhotoRef> photos,
    int index,
    ValueListenable<List<ImPhotoRef>>? live,
    ValueChanged<ImPhotoRef>? onDelete,
    VoidCallback? onFullActionsClosed,
  )?
  onOpenPhotos;

  @override
  ConsumerState<ImSearchPage> createState() => _ImSearchPageState();
}

class _ImSearchPageState extends ConsumerState<ImSearchPage> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  late final ValueNotifier<List<ImPhotoRef>> _live;
  final List<String> _recent = [];
  String _query = '';
  DateTimeRange? _range;

  /// SearchDateFilter 的 takenBefore 是开区间边界：结束日要加一天，否则当天照片会被漏掉。
  DateTime? get _rangeBefore => _range == null
      ? null
      : DateTime(_range!.end.year, _range!.end.month, _range!.end.day + 1).subtract(const Duration(milliseconds: 1));

  @override
  void initState() {
    super.initState();
    _query = widget.previewQuery ?? '';
    _controller = TextEditingController(text: _query);
    _focusNode = FocusNode();
    _live = ValueNotifier(const []);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _live.dispose();
    super.dispose();
  }

  void _submit(String value) {
    final text = value.trim();
    if (text.isEmpty && _range == null) {
      return;
    }
    // 同一关键词再次提交也要重新请求：首屏可能正好断网，provider 会复用旧实例。
    if (widget.previewResults == null) {
      final language = Localizations.localeOf(context).toLanguageTag();
      ref.invalidate(
        imSearchResultsProvider((text: text, language: language, after: _range?.start, before: _rangeBefore)),
      );
    }
    setState(() {
      _query = text;
      if (text.isNotEmpty) {
        _recent
          ..remove(text)
          ..insert(0, text);
        if (_recent.length > 6) {
          _recent.removeRange(6, _recent.length);
        }
      }
    });
  }

  /// 日期入口：选一段拍摄时间，只按时间范围也能搜索（上游 SearchDateFilter 支持）。
  Future<void> _pickDates() async {
    final range = await showImDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      initialRange: _range,
    );
    if (range == null || !mounted) {
      return;
    }
    setState(() => _range = range);
    if (widget.previewResults == null) {
      final language = Localizations.localeOf(context).toLanguageTag();
      ref.invalidate(
        imSearchResultsProvider((text: _query, language: language, after: range.start, before: _rangeBefore)),
      );
    }
  }

  void _focusSearch() => _focusNode.requestFocus();

  /// 查看器里删除成功后，把这张从当前搜索结果里撤下。
  /// 本地尚无同步行时可见性订阅不会把它当成已隐藏，必须由删除动作回传。
  void _dropDeleted(ImPhotoRef photo) {
    if (widget.previewResults != null) {
      return;
    }
    final language = Localizations.localeOf(context).toLanguageTag();
    ref
        .read(
          imSearchResultsProvider((
            text: _query,
            language: language,
            after: _range?.start,
            before: _rangeBefore,
          )).notifier,
        )
        .drop(photo.id);
  }

  /// 上游完整查看器里可能删除了照片或改过资料；返回时重新拉一次当前搜索。
  void _refreshResults() {
    if (widget.previewResults != null) {
      return;
    }
    final language = Localizations.localeOf(context).toLanguageTag();
    ref.invalidate(
      imSearchResultsProvider((text: _query, language: language, after: _range?.start, before: _rangeBefore)),
    );
  }

  void _clearRange() {
    setState(() => _range = null);
    if (widget.previewResults == null && _query.isNotEmpty) {
      final language = Localizations.localeOf(context).toLanguageTag();
      ref.invalidate(imSearchResultsProvider((text: _query, language: language, after: null, before: null)));
    }
  }

  String _day(DateTime date) =>
      '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';

  void _soon() {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ImStrings.of(context)('search.soon'))));
  }

  /// 可见性核验失败时，列表上的缩略图可能已不可信：给一行失败提示和重试。
  Widget _visibilityFailed(ImStrings strings, ImColors colors, VoidCallback onRetry) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.md),
      child: Row(
        children: [
          Expanded(
            child: Text(strings('common.failed'), style: ImType.caption.copyWith(color: colors.inkSoft)),
          ),
          TextButton(onPressed: onRetry, child: Text(strings('common.retry'))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ImStrings.of(context);
    final colors = context.im;
    final language = Localizations.localeOf(context).toLanguageTag();
    final preview = widget.previewResults;
    final provider = preview == null && (_query.isNotEmpty || _range != null)
        ? imSearchResultsProvider((text: _query, language: language, after: _range?.start, before: _rangeBefore))
        : null;
    final async = provider == null ? null : ref.watch(provider);
    final data = preview != null
        ? ImAlbumPhotosData(photos: preview, total: preview.length, hasMore: false)
        : async?.valueOrNull ?? const ImAlbumPhotosData.empty();
    final results = data.photos;
    // 纯日期查询没有关键词，也要显示加载态，不能先闪一下「没有结果」。
    final searching = (_query.isNotEmpty || _range != null) && (async?.isLoading ?? false);
    if (preview == null) {
      // 查看器打开后要跟随结果的可见性变化；放到帧末同步，避免在 build 里通知监听者。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _live.value = results;
        }
      });
    }

    return ImPage(
      title: strings('search.title'),
      eyebrow: 'iMEMORY · SEARCH',
      padding: false,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (provider != null && notification.metrics.extentAfter < 600) {
            unawaited(ref.read(provider.notifier).loadMore());
          }
          return false;
        },
        child: ImScrollFade(
          leading: 8,
          trailing: 0,
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.xl),
                  child: _SearchField(
                    controller: _controller,
                    focusNode: _focusNode,
                    hint: strings('search.hint'),
                    onSubmitted: _submit,
                    onClear: () {
                      _controller.clear();
                      setState(() => _query = '');
                    },
                  ),
                ),
              ),
              if (_range != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.md),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: InputChip(
                        label: Text(
                          '${_day(_range!.start)} – ${_day(_range!.end)}',
                          style: ImType.caption.copyWith(color: colors.inkSoft),
                        ),
                        deleteIcon: const ImIcon(ImGlyph.close, size: 13),
                        onDeleted: _clearRange,
                        backgroundColor: colors.surface,
                        side: BorderSide(color: colors.line.withValues(alpha: 0.8), width: 0.7),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ImRadius.pill)),
                      ),
                    ),
                  ),
                ),
              if (_query.isEmpty && _range == null) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.md),
                    child: ImSectionLabel(title: strings('search.fromHere')),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: ImSpace.page),
                  sliver: SliverGrid(
                    // 固定高度而不是按宽高比：宽屏上卡片不会被拉成一大块空白。
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: ImSpace.md,
                      mainAxisSpacing: ImSpace.md,
                      mainAxisExtent: 74,
                    ),
                    delegate: SliverChildListDelegate([
                      _Door(
                        icon: ImGlyph.faces,
                        label: strings('search.people'),
                        caption: strings('search.peopleCaption'),
                        tint: colors.sageWash,
                        iconColor: colors.sageDeep,
                        onTap: widget.onOpenPeople ?? _soon,
                      ),
                      _Door(
                        icon: ImGlyph.pin,
                        label: strings('search.places'),
                        caption: strings('search.placesCaption'),
                        tint: colors.terracottaWash,
                        iconColor: colors.terracottaDeep,
                        onTap: widget.onOpenPlaces ?? _soon,
                      ),
                      _Door(
                        icon: ImGlyph.calendar,
                        label: strings('search.dates'),
                        caption: strings('search.datesCaption'),
                        tint: colors.goldWash,
                        iconColor: colors.gold,
                        onTap: widget.onOpenDates ?? _pickDates,
                      ),
                      _Door(
                        icon: ImGlyph.sparkle,
                        label: strings('search.things'),
                        caption: strings('search.thingsCaption'),
                        tint: colors.sageWash,
                        iconColor: colors.sageDeep,
                        onTap: widget.onOpenThings ?? _focusSearch,
                      ),
                      _Door(
                        icon: ImGlyph.bookmark,
                        label: strings('search.archive'),
                        caption: strings('search.archiveCaption'),
                        tint: colors.goldWash,
                        iconColor: colors.gold,
                        onTap: widget.onOpenArchive ?? _soon,
                      ),
                      _Door(
                        icon: ImGlyph.video,
                        label: strings('search.videos'),
                        caption: strings('search.videosCaption'),
                        tint: colors.terracottaWash,
                        iconColor: colors.terracottaDeep,
                        onTap: widget.onOpenVideos ?? _soon,
                      ),
                    ]),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(ImSpace.page, ImSpace.xxl, ImSpace.page, ImSpace.sm),
                    child: ImSectionLabel(title: strings('search.recent')),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: ImSpace.page),
                    child: _recent.isEmpty
                        ? Text(strings('search.none'), style: ImType.bodySmall.copyWith(color: colors.inkFaint))
                        : Wrap(
                            spacing: ImSpace.sm,
                            runSpacing: ImSpace.sm,
                            children: [
                              for (final entry in _recent)
                                ImPress(
                                  onTap: () {
                                    _controller.text = entry;
                                    _submit(entry);
                                  },
                                  borderRadius: ImRadius.brPill,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: ImSpace.md, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: colors.surface.withValues(alpha: 0.8),
                                      borderRadius: BorderRadius.circular(ImRadius.pill),
                                      border: Border.all(color: colors.line.withValues(alpha: 0.8), width: 0.7),
                                    ),
                                    child: Text(entry, style: ImType.caption.copyWith(color: colors.inkSoft)),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ),
              ] else if (searching)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(ImSpace.huge),
                    child: Center(child: ImSpinner()),
                  ),
                )
              else if (results.isEmpty) ...[
                if (provider != null && data.loadFailed)
                  SliverToBoxAdapter(
                    child: _visibilityFailed(strings, colors, () => ref.read(provider.notifier).retryVisibility()),
                  ),
                SliverToBoxAdapter(child: _SearchEmpty(query: _query)),
              ] else ...[
                if (provider != null && data.loadFailed)
                  SliverToBoxAdapter(
                    child: _visibilityFailed(strings, colors, () => ref.read(provider.notifier).retryVisibility()),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.md),
                    child: ImSectionLabel(title: strings('library.title'), count: '${results.length}'),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: ImSpace.page),
                  sliver: SliverGrid.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 5,
                      mainAxisSpacing: 5,
                    ),
                    itemCount: results.length,
                    itemBuilder: (context, index) => GestureDetector(
                      onTap: () => widget.onOpenPhotos?.call(
                        results,
                        index,
                        preview == null ? _live : null,
                        _dropDeleted,
                        _refreshResults,
                      ),
                      child: ImPhoto(photo: results[index], radius: 10, hero: true),
                    ),
                  ),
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
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: ImSpace.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(ImRadius.lg),
        border: Border.all(color: colors.line.withValues(alpha: 0.8), width: 0.8),
        boxShadow: ImShadow.warm(colors.shadow),
      ),
      child: Row(
        children: [
          ImIcon(ImGlyph.lens, size: 19, color: colors.sageDeep),
          const SizedBox(width: ImSpace.md),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              textInputAction: TextInputAction.search,
              onSubmitted: onSubmitted,
              decoration: InputDecoration(
                hintText: hint,
                filled: false,
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintStyle: ImType.bodySmall.copyWith(color: colors.inkFaint),
              ),
              style: ImType.body.copyWith(color: colors.ink, fontSize: 14.5),
            ),
          ),
          if (controller.text.isNotEmpty)
            GestureDetector(
              onTap: onClear,
              behavior: HitTestBehavior.opaque,
              child: SizedBox.square(
                dimension: 44,
                child: Center(
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(color: colors.surfaceMuted, shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: ImIcon(ImGlyph.close, size: 12, color: colors.inkFaint),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Door extends StatelessWidget {
  const _Door({
    required this.icon,
    required this.label,
    required this.caption,
    required this.tint,
    required this.iconColor,
    required this.onTap,
  });

  final ImGlyph icon;
  final String label;
  final String caption;
  final Color tint;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return ImPress(
      onTap: onTap,
      borderRadius: ImRadius.brLg,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: ImSpace.md),
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(ImRadius.lg),
          border: Border.all(color: colors.line.withValues(alpha: 0.7), width: 0.7),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: ImIcon(icon, size: 20, color: iconColor, strokeWidth: 1.6),
            ),
            const SizedBox(width: ImSpace.md),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: ImType.title.copyWith(color: colors.ink, fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchEmpty extends StatelessWidget {
  const _SearchEmpty({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(ImSpace.xxxl, ImSpace.xxl, ImSpace.xxxl, ImSpace.huge),
      child: Column(
        children: [
          SizedBox(
            height: 220,
            child: Image.asset(
              'assets/imemory/illustrations/empty_search.webp',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
          ),
          const SizedBox(height: ImSpace.lg),
          Text(strings('search.emptyTitle'), style: ImType.title.copyWith(color: colors.ink)),
          const SizedBox(height: ImSpace.xs),
          Text(
            strings('search.emptyBody'),
            textAlign: TextAlign.center,
            style: ImType.bodySmall.copyWith(color: colors.inkFaint),
          ),
        ],
      ),
    );
  }
}
