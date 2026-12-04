import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/pages/albums/im_create_album_page.dart';

/// iMemory 的新建相册页。路由名与返回值（是否创建成功）保持不变。
@RoutePage()
class CreateAlbumPage extends StatelessWidget {
  const CreateAlbumPage({super.key});

  @override
  Widget build(BuildContext context) => const ImCreateAlbumPage();
}
