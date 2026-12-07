import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/pages/locked/im_pin_auth_page.dart';

/// iMemory 的 PIN 码页。路由名与参数保持不变。
@RoutePage()
class PinAuthPage extends StatelessWidget {
  final bool createPinCode;

  const PinAuthPage({super.key, this.createPinCode = false});

  @override
  Widget build(BuildContext context) => ImPinAuthPage(createPinCode: createPinCode);
}
