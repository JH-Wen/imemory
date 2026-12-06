import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_photo.dart';
import 'package:immich_mobile/imemory/widgets/im_photo_mosaic.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';

/// 相册架：两列封面卡，封面上压着一张写名字的纸签。共享相册另有一枚小标记。
class ImAlbumsPage extends StatelessWidget {
  const ImAlbumsPage({super.key, required this.albums, this.loading = false, this.onOpenAlbum, this.onCreateAlbum});

  final List<ImAlbumRef> albums;
  final bool loading;
  final ValueChanged<ImAlbumRef>? onOpenAlbum;
  final VoidCallback? onCreateAlbum;

  @override
  Widget build(BuildContext context) {
    final strings = ImStrings.of(context);
    return ImPage(
      title: strings('albums.title'),
      eyebrow: 'iMEMORY · ALBUMS',
      subtitle: albums.isEmpty ? null : '${albums.length}',
      actions: [
        if (onCreateAlbum != null)
          ImCircleButton(
            icon: const ImIcon(ImGlyph.plus, size: 19),
            onTap: onCreateAlbum,
            semanticLabel: strings('albums.new'),
          ),
      ],
      padding: false,
      child: ImScrollFade(
        leading: 8,
        trailing: 0,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.lg),
                child: Text(strings('albums.subtitle'), style: ImType.bodySmall.copyWith(color: context.im.inkFaint)),
              ),
            ),
            if (loading && albums.isEmpty)
              const SliverFillRemaining(hasScrollBody: false, child: Center(child: ImSpinner(size: 22)))
            else if (albums.isEmpty)
              SliverFillRemaining(hasScrollBody: false, child: _AlbumsEmpty(onCreate: onCreateAlbum))
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: ImSpace.page),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: ImSpace.md,
                    mainAxisSpacing: ImSpace.lg,
                    childAspectRatio: 0.74,
                  ),
                  itemCount: albums.length,
                  itemBuilder: (context, index) => ImReveal(
                    index: index,
                    child: _AlbumCard(
                      album: albums[index],
                      tilt: index.isEven ? -0.012 : 0.010,
                      onTap: onOpenAlbum == null ? null : () => onOpenAlbum!(albums[index]),
                    ),
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ),
      ),
    );
  }
}

class _AlbumCard extends StatelessWidget {
  const _AlbumCard({required this.album, required this.tilt, this.onTap});

  final ImAlbumRef album;
  final double tilt;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final cover = album.cover;
    return Transform.rotate(
      angle: tilt,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(ImRadius.lg),
            border: Border.all(color: colors.line.withValues(alpha: 0.7), width: 0.7),
            boxShadow: [
              BoxShadow(
                color: colors.shadow.withValues(alpha: 0.45),
                blurRadius: 22,
                spreadRadius: -6,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (cover == null)
                DecoratedBox(
                  decoration: BoxDecoration(color: colors.sageWash),
                  child: Center(
                    child: ImIcon(
                      ImGlyph.albums,
                      size: 34,
                      color: colors.sage.withValues(alpha: 0.55),
                      strokeWidth: 1.3,
                    ),
                  ),
                )
              else
                ImPhoto(photo: cover, radius: 0, showVideoBadge: false, hero: true, heroTag: 'im-album-${album.id}'),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x14000000), Color(0x00120E08), Color(0x66120E08)],
                    stops: [0, 0.55, 1],
                  ),
                ),
              ),
              Positioned(
                left: ImSpace.md,
                right: ImSpace.md,
                bottom: ImSpace.md,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(ImSpace.md, ImSpace.sm, ImSpace.sm, ImSpace.sm),
                  decoration: BoxDecoration(
                    color: colors.surface.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(ImRadius.md),
                    border: Border.all(color: colors.line.withValues(alpha: 0.7), width: 0.6),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              album.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ImType.title.copyWith(color: colors.ink, fontSize: 15),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              strings('albums.photoCount', args: {'n': album.photoCount}),
                              style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 9.5),
                            ),
                          ],
                        ),
                      ),
                      ImIcon(ImGlyph.chevronRight, size: 13, color: colors.inkFaint),
                    ],
                  ),
                ),
              ),
              if (album.isShared)
                Positioned(
                  left: ImSpace.md,
                  top: ImSpace.md,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0x99120E08),
                      borderRadius: BorderRadius.circular(ImRadius.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const ImIcon(ImGlyph.faces, size: 10, color: Color(0xFFFFF9EE)),
                        const SizedBox(width: 3),
                        Text(
                          strings('albums.shared'),
                          style: ImType.caption.copyWith(color: const Color(0xFFFFF9EE), fontSize: 8.5),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlbumsEmpty extends StatelessWidget {
  const _AlbumsEmpty({this.onCreate});

  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(ImSpace.xxxl, ImSpace.md, ImSpace.xxxl, 100),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: Image.asset(
              'assets/imemory/illustrations/empty_albums.webp',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
          ),
          const SizedBox(height: ImSpace.xxl),
          Text(strings('albums.emptyTitle'), style: ImType.title.copyWith(color: colors.ink)),
          const SizedBox(height: ImSpace.sm),
          Text(
            strings('albums.emptyBody'),
            textAlign: TextAlign.center,
            style: ImType.bodySmall.copyWith(color: colors.inkFaint),
          ),
          if (onCreate != null) ...[
            const SizedBox(height: ImSpace.xl),
            FilledButton(onPressed: onCreate, child: Text(strings('albums.create'))),
          ],
        ],
      ),
    );
  }
}

/// 相册详情：封面作为整页的顶光，照片墙在下，添加照片是底部唯一的实心按钮。
class ImAlbumDetailPage extends StatelessWidget {
  const ImAlbumDetailPage({
    super.key,
    required this.album,
    required this.photos,
    this.loading = false,
    this.loadingMore = false,
    this.loadFailed = false,
    this.onLoadMore,
    this.onRetry,
    this.onBack,
    this.onAddPhotos,
    this.onOpenPhotos,
    this.onOpenOptions,
  });

  final ImAlbumRef album;
  final List<ImPhotoRef> photos;
  final bool loading;
  final bool loadingMore;

  /// 首屏读取失败：显示重试，而不是把有内容的相册画成空。
  final bool loadFailed;
  final VoidCallback? onLoadMore;
  final VoidCallback? onRetry;
  final VoidCallback? onBack;
  final VoidCallback? onAddPhotos;
  final void Function(List<ImPhotoRef> photos, int index)? onOpenPhotos;
  final VoidCallback? onOpenOptions;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final cover = album.cover ?? photos.firstOrNull;
    final chunks = imPhotoChunks(photos).toList(growable: false);

    return Scaffold(
      backgroundColor: colors.canvas,
      body: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification.metrics.extentAfter < 600) {
                onLoadMore?.call();
              }
              return false;
            },
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
              slivers: [
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 360,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (cover != null)
                          ImPhoto(
                            photo: cover,
                            radius: 0,
                            showVideoBadge: false,
                            hero: true,
                            heroTag: 'im-album-${album.id}',
                          )
                        else
                          ColoredBox(
                            color: colors.sageWash,
                            child: Center(
                              child: ImIcon(ImGlyph.albums, size: 48, color: colors.sage.withValues(alpha: 0.5)),
                            ),
                          ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0x66000000), Color(0x00000000), Color(0xD91A140C)],
                              stops: [0, 0.4, 1],
                            ),
                          ),
                        ),
                        SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: ImSpace.lg),
                            child: Align(
                              alignment: Alignment.topLeft,
                              child: ImCircleButton(
                                icon: const ImIcon(ImGlyph.chevronLeft, size: 20),
                                onTap: onBack ?? () => Navigator.of(context).maybePop(),
                                background: const Color(0x6617140F),
                                foreground: const Color(0xFFFFF9EE),
                                border: false,
                                semanticLabel: strings('common.back'),
                              ),
                            ),
                          ),
                        ),
                        if (onOpenOptions != null)
                          Positioned(
                            top: 0,
                            right: ImSpace.lg,
                            child: SafeArea(
                              bottom: false,
                              child: ImCircleButton(
                                icon: const ImIcon(ImGlyph.more, size: 19),
                                onTap: onOpenOptions,
                                background: const Color(0x6617140F),
                                foreground: const Color(0xFFFFF9EE),
                                border: false,
                                semanticLabel: strings('albums.options'),
                              ),
                            ),
                          ),
                        Positioned(
                          left: ImSpace.page,
                          right: ImSpace.page,
                          bottom: ImSpace.xxl,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (album.isShared)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: ImSpace.sm),
                                  child: Text(
                                    '${strings('albums.shared').toUpperCase()} · ${album.ownerName}',
                                    style: ImType.eyebrow.copyWith(color: const Color(0xCCFFF9EE), fontSize: 8.5),
                                  ),
                                ),
                              Text(
                                album.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: ImType.display.copyWith(color: const Color(0xFFFFFBF3), fontSize: 30),
                              ),
                              const SizedBox(height: ImSpace.xs),
                              Text(
                                strings('albums.photoCount', args: {'n': album.photoCount}),
                                style: ImType.caption.copyWith(color: const Color(0xCCFFF9EE)),
                              ),
                              if (album.description.isNotEmpty) ...[
                                const SizedBox(height: ImSpace.sm),
                                Text(
                                  album.description,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: ImType.bodySmall.copyWith(color: const Color(0xB3FFF9EE)),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(ImSpace.page, ImSpace.xl, ImSpace.page, ImSpace.md),
                    child: ImSectionLabel(title: strings('albums.title'), count: '${photos.length}'),
                  ),
                ),
                if (loading && photos.isEmpty)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(ImSpace.huge),
                      child: Center(child: ImSpinner()),
                    ),
                  )
                else if (photos.isEmpty && loadFailed)
                  SliverToBoxAdapter(child: ImRetryState(onRetry: onRetry ?? () {}))
                else if (photos.isEmpty)
                  SliverToBoxAdapter(child: _AlbumEmpty(onAddPhotos: onAddPhotos))
                else
                  SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final (start, chunk) = chunks[index];
                      return ImPhotoMosaic(photos: chunk, onOpen: (i) => onOpenPhotos?.call(photos, start + i));
                    }, childCount: chunks.length),
                  ),
                if (loadingMore) const SliverToBoxAdapter(child: SizedBox(height: 24)),
                // 浮动「添加照片」按钮会盖住最后一行，底部始终留出空间。
                const SliverToBoxAdapter(child: SizedBox(height: 130)),
              ],
            ),
          ),
          if (onAddPhotos != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.lg),
                  child: Center(
                    child: FilledButton.icon(
                      onPressed: onAddPhotos,
                      icon: const ImIcon(ImGlyph.plus, size: 16, color: Color(0xFFFFFDF8)),
                      label: Text(strings('albums.addPhotos')),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: ImSpace.xxl, vertical: ImSpace.md),
                        shadowColor: colors.shadow,
                        elevation: 6,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AlbumEmpty extends StatelessWidget {
  const _AlbumEmpty({this.onAddPhotos});

  final VoidCallback? onAddPhotos;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(ImSpace.xxxl, ImSpace.lg, ImSpace.xxxl, ImSpace.xxl),
      child: Column(
        children: [
          SizedBox(
            height: 220,
            child: Image.asset(
              'assets/imemory/illustrations/empty_library.webp',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
          ),
          const SizedBox(height: ImSpace.lg),
          Text(strings('library.emptyTitle'), style: ImType.title.copyWith(color: colors.ink)),
          const SizedBox(height: ImSpace.xs),
          Text(
            strings('library.emptyBody'),
            textAlign: TextAlign.center,
            style: ImType.bodySmall.copyWith(color: colors.inkFaint),
          ),
        ],
      ),
    );
  }
}
