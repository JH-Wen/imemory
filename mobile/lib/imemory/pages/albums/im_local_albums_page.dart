import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';
import 'package:immich_mobile/imemory/widgets/im_sheet.dart';
import 'package:immich_mobile/presentation/widgets/images/local_album_thumbnail.widget.dart';
import 'package:immich_mobile/providers/infrastructure/album.provider.dart';
import 'package:immich_mobile/routing/router.dart';

/// 手机上的一个相册。
@immutable
class ImDeviceAlbumRef {
  const ImDeviceAlbumRef({required this.id, required this.name, required this.count});

  final String id;
  final String name;
  final int count;
}

/// 生产环境的「设备上的相册」。点开进入上游的设备时间线（已换 iMemory 页头），可多选上传。
class ImLocalAlbumsPage extends ConsumerWidget {
  const ImLocalAlbumsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(localAlbumProvider);
    final albums = async.valueOrNull ?? const [];
    return ImLocalAlbumsScreen(
      albums: [for (final album in albums) ImDeviceAlbumRef(id: album.id, name: album.name, count: album.assetCount)],
      loading: async.isLoading && !async.hasValue,
      failed: async.hasError && !async.hasValue,
      onRetry: () => ref.invalidate(localAlbumProvider),
      coverBuilder: (album) => LocalAlbumThumbnail(albumId: album.id),
      onOpen: (item) {
        final album = albums.where((album) => album.id == item.id).firstOrNull;
        if (album != null) {
          unawaited(context.pushRoute(LocalTimelineRoute(album: album)));
        }
      },
    );
  }
}

/// 纯 UI：两列相册卡，封面由外部提供（生产用设备缩略图，截图用演示照片）。
class ImLocalAlbumsScreen extends StatelessWidget {
  const ImLocalAlbumsScreen({
    super.key,
    required this.albums,
    required this.coverBuilder,
    this.loading = false,
    this.failed = false,
    this.onOpen,
    this.onRetry,
    this.onBack,
  });

  final List<ImDeviceAlbumRef> albums;
  final Widget Function(ImDeviceAlbumRef album) coverBuilder;
  final bool loading;
  final bool failed;
  final ValueChanged<ImDeviceAlbumRef>? onOpen;
  final VoidCallback? onRetry;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final strings = ImStrings.of(context);
    final Widget body;
    if (loading) {
      body = const Center(child: ImSpinner());
    } else if (failed) {
      body = ImRetryState(onRetry: onRetry ?? () {});
    } else if (albums.isEmpty) {
      body = ImEmptyState(icon: ImGlyph.phone, title: strings('device.empty'), body: strings('device.emptyBody'));
    } else {
      body = ImScrollFade(
        leading: 12,
        trailing: 0,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.lg),
              sliver: SliverToBoxAdapter(child: _Caption(text: strings('device.caption'))),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, 120),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: ImSpace.md,
                  crossAxisSpacing: ImSpace.md,
                  childAspectRatio: 0.84,
                ),
                itemCount: albums.length,
                itemBuilder: (context, index) => ImReveal(
                  index: index < 8 ? index : 8,
                  child: _AlbumCard(
                    album: albums[index],
                    cover: coverBuilder(albums[index]),
                    onTap: onOpen == null ? null : () => onOpen!(albums[index]),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return ImPage(
      title: strings('device.title'),
      eyebrow: 'iMemory · Device',
      subtitle: albums.isEmpty ? null : '${albums.length}',
      onBack: onBack,
      child: body,
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Row(
      children: [
        ImIcon(ImGlyph.phone, size: 15, color: colors.inkFaint),
        const SizedBox(width: ImSpace.sm),
        Expanded(
          child: Text(text, style: ImType.caption.copyWith(color: colors.inkFaint)),
        ),
      ],
    );
  }
}

class _AlbumCard extends StatelessWidget {
  const _AlbumCard({required this.album, required this.cover, this.onTap});

  final ImDeviceAlbumRef album;
  final Widget cover;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return ImPress(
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
              child: ClipRRect(
                borderRadius: BorderRadius.circular(ImRadius.md - 5),
                child: ColoredBox(color: colors.surfaceMuted, child: cover),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, ImSpace.sm, 4, ImSpace.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    album.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ImType.headline.copyWith(color: colors.ink, fontSize: 14),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    strings('common.photos', args: {'n': album.count}),
                    style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 10.5),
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
