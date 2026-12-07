import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/domain/models/events.model.dart';
import 'package:immich_mobile/domain/utils/event_stream.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_photo.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/providers/infrastructure/timeline.provider.dart';
import 'package:immich_mobile/providers/timeline/multiselect.provider.dart';

/// 上游时间线页（收藏、归档、锁定文件夹、最近添加 / 拍摄、视频、伙伴、地点详情、回收站）
/// 共用的 iMemory 页头。
///
/// 展开时是一张「相册扉页」：左边衬线标题与张数，右边叠着这组照片里最新的三张拍立得；
/// 往上滚，扉页淡出、收成一行「返回键 + 小标题」钉在顶上。高度保持上游大图页头的
/// 展开量，时间线滚动条的吸附偏移不用跟着改。
class ImTimelineHeader extends ConsumerWidget {
  const ImTimelineHeader({super.key, required this.title, this.eyebrow, this.actions = const []});

  final String title;
  final String? eyebrow;
  final List<Widget> actions;

  /// 展开量。上游 `Timeline` 按 200 估算吸附偏移，这里略小一点让扉页更紧凑，差值只影响滚动条吸附的几像素。
  static const double expandedExtent = 188;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final selecting = ref.watch(multiSelectProvider.select((s) => s.isEnabled));

    // 多选时左上角由上游的「已选 N 项」按钮占用，返回键与动作先让开。
    Widget hideWhenSelecting(Widget child) => IgnorePointer(
      ignoring: selecting,
      child: AnimatedOpacity(duration: ImMotion.fast, opacity: selecting ? 0 : 1, child: child),
    );

    return SliverAppBar(
      pinned: true,
      expandedHeight: expandedExtent,
      automaticallyImplyLeading: false,
      backgroundColor: colors.canvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      leadingWidth: 60,
      leading: hideWhenSelecting(
        Padding(
          padding: const EdgeInsets.only(left: ImSpace.md),
          child: ImCircleButton(
            icon: const ImIcon(ImGlyph.chevronLeft, size: 19),
            size: 38,
            onTap: () => Navigator.of(context).maybePop(),
            semanticLabel: strings('common.back'),
          ),
        ),
      ),
      actions: [
        for (final action in actions) hideWhenSelecting(action),
        const SizedBox(width: ImSpace.md),
      ],
      flexibleSpace: Builder(
        builder: (context) {
          final settings = context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
          final progress = _collapseProgress(settings);
          final top = MediaQuery.paddingOf(context).top;
          return Stack(
            fit: StackFit.expand,
            children: [
              const ImWash(texture: false),
              // 收起后的小标题：和返回键同一行。
              Positioned(
                top: top,
                left: 64,
                right: 64 + actions.length * 44,
                height: kToolbarHeight,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: ((progress - 0.55) / 0.45).clamp(0.0, 1.0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ImType.title.copyWith(color: colors.ink, fontSize: 18),
                      ),
                    ),
                  ),
                ),
              ),
              // 展开时的扉页。
              Positioned(
                left: ImSpace.page,
                right: ImSpace.lg,
                bottom: ImSpace.lg,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: (1 - progress * 1.6).clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(0, progress * 18),
                      child: _TitlePage(title: title, eyebrow: eyebrow),
                    ),
                  ),
                ),
              ),
              // 底部一条极淡的分隔，收起时才出现，避免照片网格贴着页头生硬截断。
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 0.8,
                child: Opacity(
                  opacity: progress.clamp(0.0, 1.0),
                  child: ColoredBox(color: colors.line.withValues(alpha: 0.7)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static double _collapseProgress(FlexibleSpaceBarSettings? settings) {
    if (settings == null) {
      return 0;
    }
    final delta = settings.maxExtent - settings.minExtent;
    if (delta <= 0) {
      return 1;
    }
    return (1 - (settings.currentExtent - settings.minExtent) / delta).clamp(0.0, 1.0);
  }
}

class _TitlePage extends StatelessWidget {
  const _TitlePage({required this.title, this.eyebrow});

  final String title;
  final String? eyebrow;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                (eyebrow ?? 'iMemory').toUpperCase(),
                style: ImType.eyebrow.copyWith(color: colors.inkFaint, fontSize: 9, letterSpacing: 2),
              ),
              const SizedBox(height: ImSpace.xs),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: ImType.display.copyWith(color: colors.ink, fontSize: 28, height: 1.15),
              ),
              const SizedBox(height: ImSpace.sm),
              Row(
                children: [
                  Container(width: 14, height: 1.2, color: colors.terracotta),
                  const SizedBox(width: ImSpace.sm),
                  const Flexible(child: _CountLine()),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: ImSpace.md),
        const _PrintStack(),
      ],
    );
  }
}

/// 「N 张照片」，跟着时间线重载刷新。
class _CountLine extends ConsumerStatefulWidget {
  const _CountLine();

  @override
  ConsumerState<_CountLine> createState() => _CountLineState();
}

class _CountLineState extends ConsumerState<_CountLine> {
  StreamSubscription<TimelineReloadEvent>? _reload;

  @override
  void initState() {
    super.initState();
    _reload = EventStream.shared.listen<TimelineReloadEvent>((_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    unawaited(_reload?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final count = ref.watch(timelineServiceProvider.select((service) => service.totalAssets));
    return Text(
      ImStrings.of(context)('common.photos', args: {'n': count}),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: ImType.caption.copyWith(color: colors.inkSoft, fontWeight: FontWeight.w600),
    );
  }
}

/// 三张叠放的拍立得：取这组照片最新的三张。没有照片时放一枚光圈印章。
class _PrintStack extends ConsumerStatefulWidget {
  const _PrintStack();

  @override
  ConsumerState<_PrintStack> createState() => _PrintStackState();
}

class _PrintStackState extends ConsumerState<_PrintStack> {
  static const _angles = [0.11, -0.07, 0.02];
  static const _offsets = [Offset(56, 8), Offset(0, 16), Offset(28, 0)];

  List<ImPhotoRef> _photos = const [];
  StreamSubscription<TimelineReloadEvent>? _reload;
  Timer? _first;

  @override
  void initState() {
    super.initState();
    // 时间线服务在页面首帧之后才把第一批照片放进缓冲；稍等一下再取，之后跟着重载事件刷新。
    _first = Timer(ImMotion.base, () => unawaited(_load()));
    _reload = EventStream.shared.listen<TimelineReloadEvent>((_) => unawaited(_load()));
  }

  @override
  void dispose() {
    _first?.cancel();
    unawaited(_reload?.cancel());
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) {
      return;
    }
    final service = ref.read(timelineServiceProvider);
    final count = service.totalAssets < 3 ? service.totalAssets : 3;
    final photos = <ImPhotoRef>[];
    for (var i = 0; i < count; i++) {
      final asset = await service.getAssetAsync(i);
      if (asset != null) {
        photos.add(ImPhotoRef.fromAsset(asset));
      }
    }
    if (!mounted) {
      return;
    }
    setState(() => _photos = photos);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return SizedBox(
      width: 132,
      height: 116,
      child: AnimatedSwitcher(
        duration: ImMotion.reduced(context) ? Duration.zero : ImMotion.slow,
        switchInCurve: ImMotion.enter,
        child: _photos.isEmpty
            ? Align(
                key: const ValueKey('seal'),
                alignment: Alignment.bottomRight,
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: colors.sageWash.withValues(alpha: 0.8),
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.sage.withValues(alpha: 0.25), width: 0.8),
                  ),
                  alignment: Alignment.center,
                  child: ImIcon(ImGlyph.aperture, size: 30, color: colors.sage.withValues(alpha: 0.7)),
                ),
              )
            : Stack(
                key: ValueKey(_photos.map((photo) => photo.id).join()),
                clipBehavior: Clip.none,
                children: [
                  // 最新的一张放最上面。
                  for (var i = _photos.length - 1; i >= 0; i--)
                    Positioned(
                      left: _offsets[i].dx,
                      top: _offsets[i].dy,
                      child: ImPrint(photo: _photos[i], width: 72, rotation: _angles[i], hero: false, border: 3.5),
                    ),
                ],
              ),
      ),
    );
  }
}
