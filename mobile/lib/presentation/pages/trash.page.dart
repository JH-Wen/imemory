import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/pages/collections/im_trash_page.dart';

/// iMemory 的回收站：保留天数与「全部恢复 / 清空」放在时间线顶上的纸签里。
@RoutePage()
class TrashPage extends StatelessWidget {
  const TrashPage({super.key});

  @override
  Widget build(BuildContext context) => const ImTrashPage();
}
