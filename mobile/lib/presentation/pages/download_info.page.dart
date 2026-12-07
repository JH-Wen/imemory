import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/pages/system/im_system_pages.dart';

/// iMemory 的下载队列。路由名保持不变。
@RoutePage()
class DownloadInfoPage extends StatelessWidget {
  const DownloadInfoPage({super.key});

  @override
  Widget build(BuildContext context) => const ImDownloadsPage();
}
