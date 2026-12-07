import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/pages/sharing/im_shared_links_page.dart';

/// iMemory 的共享链接页。路由名保持不变。
@RoutePage()
class SharedLinkPage extends StatelessWidget {
  const SharedLinkPage({super.key});

  @override
  Widget build(BuildContext context) => const ImSharedLinksPage();
}
