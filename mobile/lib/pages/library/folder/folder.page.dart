import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/pages/folders/im_folder_page.dart';
import 'package:immich_mobile/models/folder/recursive_folder.model.dart';

/// iMemory 的文件夹浏览。路由名与参数保持不变。
@RoutePage()
class FolderPage extends StatelessWidget {
  final RecursiveFolder? folder;

  const FolderPage({super.key, this.folder});

  @override
  Widget build(BuildContext context) => ImFolderPage(folder: folder);
}
