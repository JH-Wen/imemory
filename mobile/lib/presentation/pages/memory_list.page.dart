import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/pages/memories/im_memory_list_page.dart';

/// iMemory 的回忆列表。路由名保持不变。
@RoutePage()
class MemoryListPage extends StatelessWidget {
  const MemoryListPage({super.key});

  @override
  Widget build(BuildContext context) => const ImMemoryListPage();
}
