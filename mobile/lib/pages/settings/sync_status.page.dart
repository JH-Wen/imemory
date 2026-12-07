import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/pages/system/im_system_pages.dart';

/// iMemory 的同步状态页（内容仍是上游的 `SyncStatusAndActions`）。
@RoutePage()
class SyncStatusPage extends StatelessWidget {
  const SyncStatusPage({super.key});

  @override
  Widget build(BuildContext context) => const ImSyncStatusPage();
}
