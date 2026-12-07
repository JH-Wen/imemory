import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/widgets/im_timeline_header.dart';

/// iMemory 的时间线页头。类名与构造参数保持不变，收藏、归档、锁定文件夹等页面无需改动。
class MesmerizingSliverAppBar extends StatelessWidget {
  const MesmerizingSliverAppBar({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => ImTimelineHeader(title: title);
}
