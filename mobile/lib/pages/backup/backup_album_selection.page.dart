import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/pages/backup/im_backup_album_selection_page.dart';

/// iMemory 的「备份相册」页。路由名保持不变，其它调用点不需要改。
@RoutePage()
class BackupAlbumSelectionPage extends StatelessWidget {
  const BackupAlbumSelectionPage({super.key});

  @override
  Widget build(BuildContext context) => const ImBackupAlbumSelectionPage();
}
