import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/pages/backup/im_backup_page.dart';

/// iMemory 的备份页。上游的 `BackupPage` 只保留这个路由入口，
/// 数据与上传逻辑仍走 `backupProvider` / `backgroundSyncProvider`。
@RoutePage()
class BackupPage extends StatelessWidget {
  const BackupPage({super.key});

  @override
  Widget build(BuildContext context) => const ImBackupPage();
}
