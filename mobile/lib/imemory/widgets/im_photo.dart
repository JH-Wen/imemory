import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/presentation/widgets/images/full_image.widget.dart';
import 'package:immich_mobile/presentation/widgets/images/thumbnail.widget.dart';

/// 一张照片。缩略图、查看器大图、演示数据都走这一个组件。
///
/// 数据来源按优先级：演示用 [ImPhotoRef.image] → 上游 [ImPhotoRef.asset] →
/// 只有 remoteId 时的缩略图。全都没有时画一块暖色骨架，而不是空白。
class ImPhoto extends StatelessWidget {
  const ImPhoto({
    super.key,
    required this.photo,
    this.fit = BoxFit.cover,
    this.radius = ImRadius.md,
    this.hero = false,
    this.heroTag,
    this.showVideoBadge = true,
    this.overlay,
    this.background,
  });

  final ImPhotoRef photo;
  final BoxFit fit;
  final double radius;
  final bool hero;
  final String? heroTag;
  final bool showVideoBadge;
  final Widget? overlay;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    Widget image = _buildImage(context);
    if (hero) {
      image = Hero(tag: heroTag ?? 'im-photo-${photo.id}', flightShuttleBuilder: _flightShuttle, child: image);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(
        color: background ?? colors.surfaceMuted,
        child: Stack(
          fit: StackFit.expand,
          children: [
            image,
            if (showVideoBadge && photo.isVideo)
              Positioned(
                left: ImSpace.sm,
                bottom: ImSpace.sm,
                child: ImVideoBadge(duration: photo.duration),
              ),
            if (photo.isFavorite)
              Positioned(
                right: ImSpace.sm,
                top: ImSpace.sm,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(color: colors.viewer.withValues(alpha: 0.5), shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: const ImIcon(ImGlyph.heartFilled, size: 12, color: Color(0xFFFFF3E4)),
                ),
              ),
            if (overlay != null) Positioned.fill(child: overlay!),
          ],
        ),
      ),
    );
  }

  Widget _buildImage(BuildContext context) {
    final local = photo.image;
    if (local != null) {
      return Image(image: local, fit: fit, width: double.infinity, height: double.infinity, gaplessPlayback: true);
    }
    final asset = photo.asset;
    if (asset != null) {
      return Thumbnail.fromAsset(asset: asset, fit: fit);
    }
    final remoteId = photo.remoteId;
    if (remoteId != null) {
      return Thumbnail.remote(remoteId: remoteId, thumbhash: photo.thumbHash ?? '', fit: fit);
    }
    return const ImPhotoPlaceholder();
  }

  static Widget _flightShuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection flightDirection,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
  ) {
    final hero = (flightDirection == HeroFlightDirection.push ? toHeroContext : fromHeroContext).widget as Hero;
    return ClipRRect(borderRadius: BorderRadius.circular(ImRadius.md), child: hero.child);
  }
}

class ImPhotoPlaceholder extends StatelessWidget {
  const ImPhotoPlaceholder({super.key, this.icon = ImGlyph.photo, this.radius = 0});

  final ImGlyph icon;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return ImShimmer(
      radius: radius,
      child: Center(child: ImIcon(icon, size: 26, color: colors.inkFaint.withValues(alpha: 0.5), strokeWidth: 1.4)),
    );
  }
}

/// 查看器里的大图：有上游 asset 时走 FullImage（原图/渐进加载），演示数据走本地图。
class ImFullPhoto extends StatelessWidget {
  const ImFullPhoto({super.key, required this.photo, this.heroTag});

  final ImPhotoRef photo;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final local = photo.image;
    if (local != null) {
      return Hero(
        tag: heroTag ?? 'im-photo-${photo.id}',
        child: Image(image: local, fit: BoxFit.contain, gaplessPlayback: true),
      );
    }
    final asset = photo.asset;
    if (asset != null) {
      return Hero(
        tag: heroTag ?? 'im-photo-${photo.id}',
        child: LayoutBuilder(
          builder: (context, constraints) => FullImage(
            asset,
            size: Size(constraints.maxWidth, constraints.maxHeight),
            fit: BoxFit.contain,
            placeholder: const SizedBox.shrink(),
          ),
        ),
      );
    }
    return ImPhoto(photo: photo, fit: BoxFit.contain, radius: 0, hero: true, heroTag: heroTag);
  }
}

class ImVideoBadge extends StatelessWidget {
  const ImVideoBadge({super.key, this.duration});

  final Duration? duration;

  @override
  Widget build(BuildContext context) {
    final text = _format(duration);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(color: const Color(0xB315120D), borderRadius: BorderRadius.circular(ImRadius.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ImIcon(ImGlyph.play, size: 9, color: Color(0xFFFFF6E8)),
          if (text != null) ...[
            const SizedBox(width: 3),
            Text(
              text,
              style: const TextStyle(
                color: Color(0xFFFFF6E8),
                fontSize: 10,
                fontWeight: FontWeight.w500,
                height: 1,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String? _format(Duration? duration) {
    if (duration == null || duration == Duration.zero) {
      return null;
    }
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}

/// 带白边、阴影与轻微旋转的「拍立得」。首页横条与相册架用它。
class ImPrint extends StatelessWidget {
  const ImPrint({
    super.key,
    required this.photo,
    this.width = 92,
    this.caption,
    this.rotation = 0,
    this.onTap,
    this.hero = true,
    this.border = 4,
  });

  final ImPhotoRef photo;
  final double width;
  final String? caption;
  final double rotation;
  final VoidCallback? onTap;
  final bool hero;
  final double border;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final height = width * 1.18;
    final card = Transform.rotate(
      angle: rotation,
      child: Container(
        width: width,
        padding: EdgeInsets.fromLTRB(border, border, border, caption == null ? border : ImSpace.sm),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(ImRadius.sm),
          boxShadow: ImShadow.print,
          border: Border.all(color: colors.line.withValues(alpha: 0.5), width: 0.5),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: width - border * 2,
              height: height - border * 2 - (caption == null ? 0 : 18),
              child: ImPhoto(photo: photo, radius: 6, hero: hero),
            ),
            if (caption != null) ...[
              const SizedBox(height: 5),
              Text(
                caption!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 9.5, color: colors.inkSoft, height: 1.1, letterSpacing: 0.2),
              ),
            ],
          ],
        ),
      ),
    );
    final aligned = Align(alignment: Alignment.topCenter, child: card);
    if (onTap == null) {
      return aligned;
    }
    return GestureDetector(onTap: onTap, behavior: HitTestBehavior.opaque, child: aligned);
  }
}
