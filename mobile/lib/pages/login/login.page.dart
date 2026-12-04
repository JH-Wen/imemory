import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/pages/login/im_login_page.dart';

@RoutePage()
class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) => const ImLoginPage();
}
