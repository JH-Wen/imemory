import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:immich_mobile/domain/models/album/album.model.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/pages/viewer/im_viewer_page.dart';

/// 新 UI 的页面转场：纸被放下——淡入、上移 6px、轻微缩小回正。
/// 用系统 Navigator 而不是再加一层 auto_route，避免为了几个页面改上游路由表。
Route<T> imPageRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: ImMotion.base,
    reverseTransitionDuration: ImMotion.fast,
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (ImMotion.reduced(context)) {
        return child;
      }
      final curved = CurvedAnimation(parent: animation, curve: ImMotion.enter, reverseCurve: ImMotion.exit);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.018), end: Offset.zero).animate(curved),
          child: ScaleTransition(scale: Tween<double>(begin: 0.994, end: 1).animate(curved), child: child),
        ),
      );
    },
  );
}

Future<T?> openIm<T>(BuildContext context, Widget page) {
  return Navigator.of(context, rootNavigator: true).push<T>(imPageRoute<T>(page));
}

Future<void> openImViewer(
  BuildContext context,
  List<ImPhotoRef> photos,
  int index, {
  ValueListenable<List<ImPhotoRef>>? live,
  bool missingIsHidden = true,
  bool includeArchive = true,
  RemoteAlbum? album,
  ValueChanged<ImPhotoRef>? onDelete,
  VoidCallback? onFullActionsClosed,
}) {
  if (photos.isEmpty) {
    return Future<void>.value();
  }
  return openIm<void>(
    context,
    ImLiveViewer(
      photos: photos,
      initialIndex: index,
      livePhotos: live,
      missingIsHidden: missingIsHidden,
      includeArchive: includeArchive,
      album: album,
      onDelete: onDelete,
      onFullActionsClosed: onFullActionsClosed,
      onClose: () => Navigator.of(context, rootNavigator: true).maybePop(),
    ),
  );
}
