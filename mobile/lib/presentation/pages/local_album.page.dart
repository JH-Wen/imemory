import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/pages/albums/im_local_albums_page.dart';

/// iMemory 的「设备上的相册」。路由名保持不变。
@RoutePage()
class LocalAlbumsPage extends StatelessWidget {
  const LocalAlbumsPage({super.key});

  @override
  Widget build(BuildContext context) => const ImLocalAlbumsPage();
}
