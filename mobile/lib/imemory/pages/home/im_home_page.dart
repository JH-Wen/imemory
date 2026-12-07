import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_format.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/widgets/im_backup_status.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_nav.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_photo.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';

/// 首页：一整张「记忆画布」。
///
/// 从上到下只有四件事：今天是谁、今天值得记住的那一张、最近拾起的几帧、以及去别处
/// 的入口。没有底部 Tab，没有卡片墙——页面的焦点始终是那张照片。
class ImHomePage extends StatelessWidget {
  const ImHomePage({
    super.key,
    required this.data,
    required this.loading,
    required this.onOpenMenu,
    required this.onOpenSettings,
    required this.onOpenLibrary,
    required this.onOpenSearch,
    required this.onOpenPhoto,
    required this.onOpenMemory,
    this.onSetUpBackup,
    this.onOpenBackup,
  });

  final ImHomeData data;
  final bool loading;
  final VoidCallback onOpenMenu;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenLibrary;
  final VoidCallback onOpenSearch;
  final void Function(List<ImPhotoRef> photos, int index) onOpenPhoto;
  final void Function(ImMemoryRef memory) onOpenMemory;
  final VoidCallback? onSetUpBackup;
  final VoidCallback? onOpenBackup;

  @override
  Widget build(BuildContext context) {
    final strings = ImStrings.of(context);
    return ImWash(
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final height = constraints.maxHeight;
            final compact = height < 730;
            // 横屏 / 分屏时空间先让给主视觉：不够高就收起最近照片条，再收起金句，
            // 否则标题、照片条和底栏会把中间的照片压到 0 高度并触发 RenderFlex overflow。
            final showRecent = data.recent.isNotEmpty && height >= 560;
            final showHeadline = height >= 420;
            return Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ImReveal(
                      index: 0,
                      child: _HomeHeader(name: data.userName, avatar: data.avatar, onAvatarTap: onOpenSettings),
                    ),
                    if (data.backup?.enabled == true && data.backup!.remaining > 0 && onOpenBackup != null)
                      ImReveal(
                        index: 1,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.xs),
                          child: ImBackupStrip(backup: data.backup, onTap: onOpenBackup),
                        ),
                      ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: ImSpace.page),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (showHeadline)
                              ImReveal(
                                index: 1,
                                child: _HomeHeadline(data: data, strings: strings),
                              ),
                            if (showHeadline) const SizedBox(height: ImSpace.lg),
                            Expanded(
                              child: ImReveal(
                                index: 2,
                                child: loading
                                    ? const _HeroSkeleton()
                                    : data.hero == null
                                    ? _EmptyHero(onSetUpBackup: onSetUpBackup)
                                    : _MemoryWindow(
                                        data: data,
                                        onTap: () => data.heroIsMemory
                                            ? onOpenPhoto(data.memories.firstOrNull?.photos ?? [data.hero!], 0)
                                            : onOpenPhoto([data.hero!], 0),
                                        onPlay: data.memories.isEmpty ? null : () => onOpenMemory(data.memories.first),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (showRecent)
                      ImReveal(
                        index: 3,
                        child: _RecentStrip(
                          photos: data.recent,
                          heroId: data.hero?.id,
                          compact: compact,
                          onSeeAll: onOpenLibrary,
                          onOpen: (index) => onOpenPhoto(data.recent, index),
                        ),
                      ),
                    ImReveal(
                      index: 4,
                      child: _HomeBottomBar(
                        data: data,
                        onSearch: onOpenSearch,
                        onMenu: onOpenMenu,
                        onOpenLibrary: onOpenLibrary,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.name, required this.avatar, required this.onAvatarTap});

  final String name;
  final ImageProvider? avatar;
  final VoidCallback onAvatarTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final hour = DateTime.now().hour;
    final greeting = hour < 11
        ? strings('home.morning')
        : hour < 18
        ? strings('home.afternoon')
        : strings('home.evening');

    return Padding(
      padding: const EdgeInsets.fromLTRB(ImSpace.page, ImSpace.md, ImSpace.page, ImSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text('iMemory', style: ImType.title.copyWith(color: colors.ink, fontSize: 21, letterSpacing: -0.4)),
                    const SizedBox(width: 6),
                    ImBreath(
                      scale: 1.4,
                      opacity: 0.6,
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(color: colors.gold, shape: BoxShape.circle),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  name.isEmpty ? greeting : '$greeting，$name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ImType.caption.copyWith(color: colors.inkFaint, letterSpacing: 0.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: ImSpace.md),
          ImPress(
            onTap: onAvatarTap,
            borderRadius: ImRadius.brPill,
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.sageWash,
                border: Border.all(color: colors.surface, width: 2),
                boxShadow: [
                  BoxShadow(color: colors.shadow.withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 6)),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: avatar == null
                  ? Center(
                      child: Text(
                        name.isEmpty ? 'iM' : name.characters.first,
                        style: ImType.title.copyWith(color: colors.sageDeep, fontSize: 17),
                      ),
                    )
                  : Image(image: avatar!, fit: BoxFit.cover),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeHeadline extends StatelessWidget {
  const _HomeHeadline({required this.data, required this.strings});

  final ImHomeData data;
  final ImStrings strings;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final line = data.totalPhotos > 0 ? strings('home.lineCount', args: {'n': data.totalPhotos}) : strings('home.line');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          line,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: ImType.hero.copyWith(color: colors.ink, fontSize: 27, height: 1.22),
        ),
      ],
    );
  }
}

/// 主视觉：一张被光托起的照片。可拖动轻微倾斜，松手回正；点一下打开。
class _MemoryWindow extends StatefulWidget {
  const _MemoryWindow({required this.data, required this.onTap, this.onPlay});

  final ImHomeData data;
  final VoidCallback onTap;
  final VoidCallback? onPlay;

  @override
  State<_MemoryWindow> createState() => _MemoryWindowState();
}

class _MemoryWindowState extends State<_MemoryWindow> with SingleTickerProviderStateMixin {
  Offset _tilt = Offset.zero;
  Offset _from = Offset.zero;
  late final AnimationController _settle;

  @override
  void initState() {
    super.initState();
    _settle = AnimationController(vsync: this, duration: const Duration(milliseconds: 520))
      ..addListener(() {
        setState(() => _tilt = Offset.lerp(_from, Offset.zero, Curves.easeOutBack.transform(_settle.value))!);
      });
  }

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  void _onPanUpdate(DragUpdateDetails details) {
    _settle.stop();
    setState(() {
      _tilt = Offset(
        (_tilt.dx + details.delta.dx / 260).clamp(-1.0, 1.0),
        (_tilt.dy + details.delta.dy / 260).clamp(-1.0, 1.0),
      );
    });
  }

  void _onPanEnd(DragEndDetails details) {
    _from = _tilt;
    _settle.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final reduce = ImMotion.reduced(context);
    final hero = widget.data.hero!;
    final memory = widget.data.memories.firstOrNull;
    final label = widget.data.heroIsMemory && memory != null
        ? memory.yearsAgo <= 0
              ? strings('home.today')
              : strings('home.yearsAgo', args: {'n': memory.yearsAgo})
        : strings('home.latest');

    final matrix = reduce
        ? Matrix4.identity()
        : (Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateX(-_tilt.dy * 0.045)
            ..rotateY(_tilt.dx * 0.045));

    return GestureDetector(
      onTap: widget.onTap,
      onPanUpdate: reduce ? null : _onPanUpdate,
      onPanEnd: reduce ? null : _onPanEnd,
      child: AnimatedBuilder(
        animation: _settle,
        builder: (context, child) {
          return Transform(alignment: Alignment.center, transform: matrix, child: child);
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              left: 18,
              right: 18,
              top: 14,
              bottom: 2,
              child: Transform.rotate(
                angle: -0.035,
                child: Container(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(ImRadius.xl),
                    border: Border.all(color: colors.line, width: 0.8),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              top: 7,
              bottom: 9,
              child: Transform.rotate(
                angle: 0.022,
                child: Container(
                  decoration: BoxDecoration(
                    color: colors.surfaceMuted,
                    borderRadius: BorderRadius.circular(ImRadius.xl),
                    border: Border.all(color: colors.line, width: 0.8),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 14),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(ImRadius.xl + 4),
                  boxShadow: [
                    BoxShadow(
                      color: colors.shadow.withValues(alpha: 0.55),
                      blurRadius: 42,
                      spreadRadius: -10,
                      offset: const Offset(0, 22),
                    ),
                    BoxShadow(color: colors.shadow.withValues(alpha: 0.18), blurRadius: 8, offset: const Offset(0, 2)),
                  ],
                  border: Border.all(color: colors.line.withValues(alpha: 0.6), width: 0.6),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(ImRadius.xl),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ImPhoto(photo: hero, radius: 0, hero: true, showVideoBadge: false),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x00000000), Color(0x0A000000), Color(0xA61A140C)],
                            stops: [0.45, 0.62, 1],
                          ),
                        ),
                      ),
                      Positioned(
                        top: ImSpace.md,
                        right: ImSpace.md,
                        child: widget.onPlay == null
                            ? const SizedBox.shrink()
                            : ImCircleButton(
                                icon: const ImIcon(ImGlyph.play, size: 16),
                                onTap: widget.onPlay,
                                size: 40,
                                background: const Color(0xCCFFFDF8),
                                foreground: const Color(0xFF2B2822),
                                border: false,
                              ),
                      ),
                      Positioned(
                        left: ImSpace.lg,
                        right: ImSpace.lg,
                        bottom: ImSpace.lg,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0x33FFFDF8),
                                      borderRadius: BorderRadius.circular(ImRadius.pill),
                                      border: Border.all(color: const Color(0x55FFFDF8), width: 0.6),
                                    ),
                                    child: Text(
                                      label,
                                      style: ImType.caption.copyWith(
                                        color: const Color(0xFFFFF9EE),
                                        letterSpacing: 0.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: ImSpace.sm),
                                  Text(
                                    imDateLine(context, hero.createdAt),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: ImType.title.copyWith(
                                      color: const Color(0xFFFFFBF3),
                                      fontSize: 21,
                                      shadows: const [Shadow(color: Color(0x4D000000), blurRadius: 12)],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: ImSpace.md),
                            Text(
                              strings(
                                'home.photoCount',
                                args: {'n': widget.data.memories.firstOrNull?.photos.length ?? 1},
                              ),
                              style: ImType.caption.copyWith(color: const Color(0xCCFFF9EE), fontSize: 10),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentStrip extends StatelessWidget {
  const _RecentStrip({
    required this.photos,
    required this.compact,
    required this.onSeeAll,
    required this.onOpen,
    this.heroId,
  });

  final List<ImPhotoRef> photos;
  final bool compact;
  final VoidCallback onSeeAll;
  final ValueChanged<int> onOpen;

  /// 主视觉已经给这张照片注册了 Hero；同一屏不能有第二个同名 tag。
  final String? heroId;

  @override
  Widget build(BuildContext context) {
    final strings = ImStrings.of(context);
    final height = compact ? 128.0 : 146.0;
    return Padding(
      padding: const EdgeInsets.only(top: ImSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: ImSpace.page),
            child: ImSectionLabel(
              title: strings('home.recent'),
              trailing: ImPress(
                onTap: onSeeAll,
                borderRadius: ImRadius.brPill,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(strings('home.all'), style: ImType.caption.copyWith(color: context.im.sageDeep)),
                      const SizedBox(width: 2),
                      ImIcon(ImGlyph.chevronRight, size: 12, color: context.im.sageDeep),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: ImSpace.md),
          SizedBox(
            height: height,
            child: ImScrollFade(
              axis: Axis.horizontal,
              leading: 0,
              trailing: ImSpace.fade,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: ImSpace.page, vertical: ImSpace.xs),
                physics: const BouncingScrollPhysics(),
                itemCount: photos.length.clamp(0, 12),
                separatorBuilder: (_, _) => const SizedBox(width: ImSpace.md),
                itemBuilder: (context, index) {
                  final photo = photos[index];
                  return ImReveal(
                    index: index + 5,
                    child: ImPrint(
                      photo: photo,
                      width: compact ? 74 : 82,
                      rotation: index.isEven ? -0.025 : 0.018,
                      caption: imStamp(photo.createdAt),
                      hero: photo.id != heroId,
                      onTap: () => onOpen(index),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeBottomBar extends StatelessWidget {
  const _HomeBottomBar({required this.data, required this.onSearch, required this.onMenu, required this.onOpenLibrary});

  final ImHomeData data;
  final VoidCallback onSearch;
  final VoidCallback onMenu;
  final VoidCallback onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(ImSpace.page, ImSpace.md, ImSpace.md, ImSpace.sm),
      child: SizedBox(
        height: 74,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: ImPress(
                onTap: onOpenLibrary,
                borderRadius: ImRadius.brMd,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: ImSpace.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        strings('home.lastSeven'),
                        style: ImType.eyebrow.copyWith(color: colors.inkFaint, fontSize: 9),
                      ),
                      const SizedBox(height: ImSpace.sm),
                      ImPulseDots(
                        values: data.lastSevenDays,
                        size: 4.5,
                        spacing: 6,
                        activeColor: colors.terracotta,
                        inactiveColor: colors.inkFaint,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            ImCircleButton(
              icon: const ImIcon(ImGlyph.lens, size: 20),
              onTap: onSearch,
              size: 46,
              semanticLabel: strings('menu.search'),
            ),
            const SizedBox(width: ImSpace.xs),
            ImNavOrb(onTap: onMenu, hasMemory: data.memories.isNotEmpty, label: strings('menu.title')),
          ],
        ),
      ),
    );
  }
}

class _HeroSkeleton extends StatelessWidget {
  const _HeroSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 14),
      child: ImShimmer(
        radius: ImRadius.xl,
        child: Container(
          decoration: BoxDecoration(color: context.im.surfaceMuted, borderRadius: BorderRadius.circular(ImRadius.xl)),
        ),
      ),
    );
  }
}

class _EmptyHero extends StatelessWidget {
  const _EmptyHero({this.onSetUpBackup});

  final VoidCallback? onSetUpBackup;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return ImPaper(
      padding: const EdgeInsets.all(ImSpace.lg),
      radius: ImRadius.xl,
      child: Column(
        children: [
          Expanded(
            child: Image.asset(
              'assets/imemory/illustrations/empty_memories.webp',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
          ),
          const SizedBox(height: ImSpace.md),
          Text(strings('library.emptyTitle'), style: ImType.title.copyWith(color: colors.ink)),
          const SizedBox(height: ImSpace.xs),
          Text(
            strings('library.emptyBody'),
            textAlign: TextAlign.center,
            style: ImType.bodySmall.copyWith(color: colors.inkFaint),
          ),
          if (onSetUpBackup != null) ...[
            const SizedBox(height: ImSpace.lg),
            FilledButton(onPressed: onSetUpBackup, child: Text(strings('library.emptyAction'))),
          ],
        ],
      ),
    );
  }
}
