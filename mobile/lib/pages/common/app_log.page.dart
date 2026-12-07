import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/pages/system/im_system_pages.dart';

/// iMemory 的应用日志页。路由名保持不变。
@RoutePage()
class AppLogPage extends StatelessWidget {
  const AppLogPage({super.key});

  @override
  Widget build(BuildContext context) => const ImAppLogPage();
}
