import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/domain/models/memory.model.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_photo.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';
import 'package:immich_mobile/imemory/widgets/im_sheet.dart';
import 'package:immich_mobile/presentation/pages/memory.page.dart';
import 'package:immich_mobile/presentation/widgets/memory/memory_title.widget.dart';
import 'package:immich_mobile/providers/infrastructure/memory.provider.dart';
import 'package:immich_mobile/routing/router.dart';

/// 一段回忆在新 UI 里的样子。
@immutable
class ImMemoryCardRef {
  const ImMemoryCardRef({
    required this.title,
    required this.cover,
    required this.count,
    this.saved = false,
    this.birthday = false,
  });

  final String title;
  final ImPhotoRef cover;
  final int count;
  final bool saved;
  final bool birthday;
}

/// 生产环境的回忆列表：数据来自上游 `allMemoriesProvider`，点开进入上游回忆播放页。
class ImMemoryListPage extends ConsumerStatefulWidget {
  const ImMemoryListPage({super.key});

  @override
  ConsumerState<ImMemoryListPage> createState() => _ImMemoryListPageState();
}

class _ImMemoryListPageState extends ConsumerState<ImMemoryListPage> {
  bool _onlyFavorites = false;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(allMemoriesProvider(_onlyFavorites));
    final memories = async.valueOrNull ?? const <Memory>[];
    final cards = [
      for (final memory in memories)
        if (memory.assets.isNotEmpty)
          ImMemoryCardRef(
            title: getMemoryTitle(context.t, memory, preferDate: true),
            cover: ImPhotoRef(
              id: memory.assets.first.id,
              remoteId: memory.assets.first.id,
              thumbHash: memory.assets.first.thumbHash,
              createdAt: memory.memoryAt,
            ),
            count: memory.assets.length,
            saved: memory.isSaved,
            birthday: memory.type == MemoryTypeEnum.birthday,
          ),
    ];
    final playable = memories.where((memory) => memory.assets.isNotEmpty).toList(growable: false);

    return ImMemoryListScreen(
      memories: cards,
      loading: async.isLoading && !async.hasValue,
      // 读取失败要和「真的没有回忆」区分开，并能按当前筛选重试。
      failed: async.hasError && !async.hasValue,
      onRetry: () => ref.invalidate(allMemoriesProvider(_onlyFavorites)),
      onlyFavorites: _onlyFavorites,
      onToggleFavorites: () => setState(() => _onlyFavorites = !_onlyFavorites),
      onOpen: (index) {
        MemoryPage.setMemory(ref, playable[index]);
        unawaited(context.pushRoute(MemoryRoute(memories: playable, memoryIndex: index)));
      },
    );
  }
}

/// 纯 UI：两列拍立得，每张是一段回忆的封面；右上角的心形只看收藏的回忆。
class ImMemoryListScreen extends StatelessWidget {
  const ImMemoryListScreen({
    super.key,
    required this.memories,
    this.loading = false,
    this.failed = false,
    this.onRetry,
    this.onlyFavorites = false,
    this.onToggleFavorites,
    this.onOpen,
    this.onBack,
  });

  final List<ImMemoryCardRef> memories;
  final bool loading;
  final bool failed;
  final VoidCallback? onRetry;
  final bool onlyFavorites;
  final VoidCallback? onToggleFavorites;
  final ValueChanged<int>? onOpen;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final Widget body;
    if (loading) {
      body = const Center(child: ImSpinner());
    } else if (failed) {
      body = ImRetryState(onRetry: onRetry ?? () {});
    } else if (memories.isEmpty) {
      body = ImEmptyState(
        icon: onlyFavorites ? ImGlyph.heart : ImGlyph.sparkle,
        title: strings(onlyFavorites ? 'memories.emptySaved' : 'memories.empty'),
        body: strings(onlyFavorites ? 'memories.emptySavedBody' : 'memories.emptyBody'),
      );
    } else {
      body = ImScrollFade(
        leading: 12,
        trailing: 0,
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(ImSpace.page, ImSpace.xs, ImSpace.page, 120),
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: MediaQuery.sizeOf(context).width > 600 ? 4 : 2,
            mainAxisSpacing: ImSpace.lg,
            crossAxisSpacing: ImSpace.md,
            childAspectRatio: 0.7,
          ),
          itemCount: memories.length,
          itemBuilder: (context, index) => ImReveal(
            index: index < 8 ? index : 8,
            child: _MemoryCard(
              memory: memories[index],
              // 交替的极小倾斜让一排拍立得像随手摆在桌上。
              tilt: ImMotion.reduced(context) ? 0 : (index.isEven ? -0.012 : 0.014),
              onTap: onOpen == null ? null : () => onOpen!(index),
            ),
          ),
        ),
      );
    }
    return ImPage(
      title: strings('memories.title'),
      eyebrow: 'iMemory · Memories',
      subtitle: memories.isEmpty ? null : '${memories.length}',
      accent: ImWashAccent.gold,
      onBack: onBack,
      actions: [
        ImCircleButton(
          icon: ImIcon(
            onlyFavorites ? ImGlyph.heartFilled : ImGlyph.heart,
            size: 18,
            color: onlyFavorites ? colors.terracotta : colors.ink,
          ),
          onTap: onToggleFavorites,
          semanticLabel: strings('memories.onlySaved'),
        ),
      ],
      child: body,
    );
  }
}

class _MemoryCard extends StatelessWidget {
  const _MemoryCard({required this.memory, required this.tilt, this.onTap});

  final ImMemoryCardRef memory;
  final double tilt;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return Transform.rotate(
      angle: tilt,
      child: ImPress(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ImRadius.md),
        child: Container(
          padding: const EdgeInsets.fromLTRB(5, 5, 5, 0),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(ImRadius.md),
            border: Border.all(color: colors.line.withValues(alpha: 0.75), width: 0.8),
            boxShadow: ImShadow.warm(colors.shadow),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ImPhoto(photo: memory.cover, radius: ImRadius.md - 5, hero: false),
                    if (memory.saved)
                      Positioned(
                        top: ImSpace.sm,
                        right: ImSpace.sm,
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: colors.surface.withValues(alpha: 0.9),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: ImIcon(ImGlyph.heartFilled, size: 13, color: colors.terracotta),
                        ),
                      ),
                    if (memory.birthday)
                      Positioned(
                        left: ImSpace.sm,
                        top: ImSpace.sm,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: colors.goldWash, borderRadius: ImRadius.brPill),
                          child: Text(
                            strings('memories.birthday'),
                            style: ImType.caption.copyWith(
                              color: colors.terracottaDeep,
                              fontWeight: FontWeight.w600,
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, ImSpace.sm, 4, ImSpace.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      memory.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ImType.headline.copyWith(color: colors.ink, fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      strings('common.photos', args: {'n': memory.count}),
                      style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
