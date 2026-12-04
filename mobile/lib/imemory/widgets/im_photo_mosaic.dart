import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/widgets/im_photo.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';

/// 把一段照片按 [size] 切开，供 Sliver 按块懒构建；返回每块的起始下标，便于点击时
/// 映射回完整列表里的位置。
Iterable<(int start, List<ImPhotoRef> photos)> imPhotoChunks(List<ImPhotoRef> photos, {int size = 60}) sync* {
  for (var start = 0; start < photos.length; start += size) {
    yield (start, photos.sublist(start, (start + size).clamp(0, photos.length)));
  }
}

/// 一天（或一个相册）的照片墙。3 列时第一排是一张 2×2 的大图和右侧两张小图，
/// 其余按 3 列排；4 列时退化成均匀网格。大图让每个「日子」有一个视觉落点。
class ImPhotoMosaic extends StatelessWidget {
  const ImPhotoMosaic({
    super.key,
    required this.photos,
    required this.onOpen,
    this.columns = 3,
    this.padding = const EdgeInsets.symmetric(horizontal: ImSpace.page),
    this.gap = 5,
  });

  final List<ImPhotoRef> photos;
  final ValueChanged<int> onOpen;
  final int columns;
  final EdgeInsetsGeometry padding;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontal = padding.horizontal;
        final width = constraints.maxWidth - horizontal;
        final tile = (width - gap * (columns - 1)) / columns;
        final big = columns == 3 && photos.length >= 5;
        final rest = big ? photos.sublist(3) : photos;
        return Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (big)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: tile * 2 + gap,
                      height: tile * 2 + gap,
                      child: _Tile(photo: photos[0], onTap: () => onOpen(0), radius: 14),
                    ),
                    SizedBox(width: gap),
                    Column(
                      children: [
                        SizedBox(
                          width: tile,
                          height: tile,
                          child: _Tile(photo: photos[1], onTap: () => onOpen(1), radius: 10),
                        ),
                        SizedBox(height: gap),
                        SizedBox(
                          width: tile,
                          height: tile,
                          child: _Tile(photo: photos[2], onTap: () => onOpen(2), radius: 10),
                        ),
                      ],
                    ),
                  ],
                ),
              if (big) SizedBox(height: gap),
              Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var i = 0; i < rest.length; i++)
                    SizedBox(
                      width: tile,
                      height: tile,
                      child: _Tile(photo: rest[i], onTap: () => onOpen(big ? i + 3 : i), radius: 10),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.photo, required this.onTap, required this.radius});

  final ImPhotoRef photo;
  final VoidCallback onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ImPress(
      onTap: onTap,
      borderRadius: BorderRadius.circular(radius),
      child: ImPhoto(photo: photo, radius: radius, hero: true),
    );
  }
}
