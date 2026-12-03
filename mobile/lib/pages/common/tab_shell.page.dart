import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/pages/shell/imemory_shell_page.dart';

/// 上游路由表仍然把登录后的落点叫 [TabShellRoute]；这里只做一件事：
/// 把它的内容换成 iMemory 的整屏首页。保留这个路由名，所有深链、通知、
/// view intent、退出登录的既有跳转都不必改。
@RoutePage()
class TabShellPage extends StatelessWidget {
  const TabShellPage({super.key});

  @override
  Widget build(BuildContext context) => const ImemoryShellPage();
}
