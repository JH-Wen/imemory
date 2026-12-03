import 'dart:async';
import 'dart:io';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/domain/models/store.model.dart';
import 'package:immich_mobile/domain/utils/background_sync.dart';
import 'package:immich_mobile/entities/store.entity.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/pages/login/im_welcome_page.dart';
import 'package:immich_mobile/imemory/routing/im_navigation.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/infrastructure/repositories/settings.repository.dart';
import 'package:immich_mobile/providers/auth.provider.dart';
import 'package:immich_mobile/providers/background_sync.provider.dart';
import 'package:immich_mobile/providers/feature_message.provider.dart';
import 'package:immich_mobile/providers/gallery_permission.provider.dart';
import 'package:immich_mobile/providers/server_info.provider.dart';
import 'package:immich_mobile/providers/view_intent/view_intent_handler.provider.dart';
import 'package:immich_mobile/providers/websocket.provider.dart';
import 'package:immich_mobile/repositories/permission.repository.dart';
import 'package:immich_mobile/routing/router.dart';
import 'package:immich_mobile/utils/provider_utils.dart';
import 'package:immich_mobile/utils/url_helper.dart';
import 'package:immich_mobile/widgets/forms/login/login_form.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// 登录页的纯 UI：一张窗边书桌的插画 + 一张写着三个字段的纸。
/// 逻辑（验证服务器、登录、OAuth / Passkey）由 [ImLoginPage] 注入。
class ImLoginScreen extends StatefulWidget {
  const ImLoginScreen({
    super.key,
    required this.onSubmit,
    this.onAdvanced,
    this.onLogs,
    this.initialServer,
    this.loading = false,
    this.error,
    this.version,
  });

  final void Function(String server, String email, String password) onSubmit;
  final VoidCallback? onAdvanced;
  final VoidCallback? onLogs;
  final String? initialServer;
  final bool loading;
  final String? error;
  final String? version;

  @override
  State<ImLoginScreen> createState() => _ImLoginScreenState();
}

class _ImLoginScreenState extends State<ImLoginScreen> {
  late final TextEditingController _server;
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _obscure = true;

  @override
  void initState() {
    super.initState();
    _server = TextEditingController(text: widget.initialServer ?? '');
  }

  @override
  void dispose() {
    _server.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    widget.onSubmit(_server.text.trim(), _email.text.trim(), _password.text);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return Scaffold(
      backgroundColor: colors.canvas,
      body: ImWash(
        accent: ImWashAccent.terracotta,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 300,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      'assets/imemory/illustrations/login_scene.webp',
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.medium,
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [const Color(0x4D1A140C), const Color(0x001A140C), colors.canvas],
                          stops: const [0, 0.55, 1],
                        ),
                      ),
                    ),
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(ImSpace.page, ImSpace.md, ImSpace.page, 0),
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'iMemory',
                                style: ImType.title.copyWith(
                                  color: const Color(0xFFFFFBF3),
                                  fontSize: 23,
                                  letterSpacing: -0.4,
                                  shadows: const [Shadow(color: Color(0x66000000), blurRadius: 14)],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(color: colors.gold, shape: BoxShape.circle),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Transform.translate(
                offset: const Offset(0, -54),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: ImSpace.page),
                  child: ImPaper(
                    padding: const EdgeInsets.fromLTRB(ImSpace.xxl, ImSpace.xxl, ImSpace.xxl, ImSpace.xl),
                    radius: ImRadius.xxl,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(strings('login.title'), style: ImType.display.copyWith(color: colors.ink, fontSize: 25)),
                        const SizedBox(height: ImSpace.xs),
                        Text(
                          strings('login.subtitle'),
                          style: ImType.bodySmall.copyWith(color: colors.inkFaint, height: 1.5),
                        ),
                        const SizedBox(height: ImSpace.xl),
                        _Field(
                          controller: _server,
                          label: strings('login.server'),
                          hint: strings('login.serverHint'),
                          icon: ImGlyph.cloud,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                        ),
                        const SizedBox(height: ImSpace.md),
                        _Field(
                          controller: _email,
                          label: strings('login.email'),
                          icon: ImGlyph.faces,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                        ),
                        const SizedBox(height: ImSpace.md),
                        _Field(
                          controller: _password,
                          label: strings('login.password'),
                          icon: ImGlyph.lock,
                          obscure: _obscure,
                          onObscureToggle: () => setState(() => _obscure = !_obscure),
                          onSubmitted: (_) => _submit(),
                        ),
                        if (widget.error != null) ...[
                          const SizedBox(height: ImSpace.md),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: ImSpace.md, vertical: ImSpace.sm),
                            decoration: BoxDecoration(
                              color: colors.terracottaWash,
                              borderRadius: BorderRadius.circular(ImRadius.sm),
                            ),
                            child: Row(
                              children: [
                                ImIcon(ImGlyph.info, size: 14, color: colors.terracottaDeep),
                                const SizedBox(width: ImSpace.sm),
                                Expanded(
                                  child: Text(
                                    widget.error!,
                                    style: ImType.caption.copyWith(color: colors.terracottaDeep),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: ImSpace.xl),
                        SizedBox(
                          height: 52,
                          child: FilledButton(
                            onPressed: widget.loading ? null : _submit,
                            child: widget.loading
                                ? SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: colors.onSage),
                                  )
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(strings('login.submit')),
                                      const SizedBox(width: 6),
                                      const ImIcon(ImGlyph.arrowUpRight, size: 15, color: Color(0xFFFFFDF8)),
                                    ],
                                  ),
                          ),
                        ),
                        if (widget.onAdvanced != null) ...[
                          const SizedBox(height: ImSpace.sm),
                          Center(
                            child: TextButton(
                              onPressed: widget.onAdvanced,
                              child: Text(
                                strings('login.advanced'),
                                style: ImType.caption.copyWith(color: colors.inkSoft),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              Transform.translate(
                offset: const Offset(0, -48),
                child: SafeArea(
                  top: false,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'iMemory${widget.version == null ? '' : ' · v${widget.version}'}',
                        style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 9.5, letterSpacing: 0.4),
                      ),
                      if (widget.onLogs != null) ...[
                        const SizedBox(width: ImSpace.md),
                        GestureDetector(
                          onTap: widget.onLogs,
                          child: Text(
                            ImStrings.of(context)('login.logs'),
                            style: ImType.caption.copyWith(color: colors.sageDeep, fontSize: 9.5),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.icon,
    this.hint,
    this.obscure = false,
    this.onObscureToggle,
    this.keyboardType,
    this.autocorrect = true,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final ImGlyph icon;
  final bool obscure;
  final VoidCallback? onObscureToggle;
  final TextInputType? keyboardType;
  final bool autocorrect;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      autocorrect: autocorrect,
      onSubmitted: onSubmitted,
      textInputAction: onSubmitted == null ? TextInputAction.next : TextInputAction.done,
      style: ImType.body.copyWith(color: colors.ink, fontSize: 14.5),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        hintStyle: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 10),
        labelStyle: ImType.caption.copyWith(color: colors.inkFaint),
        floatingLabelStyle: ImType.caption.copyWith(color: colors.sageDeep),
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: ImSpace.md, right: ImSpace.sm),
          child: ImIcon(icon, size: 18, color: colors.sageDeep, strokeWidth: 1.6),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        suffixIcon: onObscureToggle == null
            ? null
            : IconButton(
                onPressed: onObscureToggle,
                icon: ImIcon(obscure ? ImGlyph.scan : ImGlyph.lock, size: 17, color: colors.inkFaint),
              ),
        filled: true,
        fillColor: colors.canvasDeep.withValues(alpha: 0.6),
        contentPadding: const EdgeInsets.symmetric(horizontal: ImSpace.lg, vertical: 17),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ImRadius.md),
          borderSide: BorderSide(color: colors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ImRadius.md),
          borderSide: BorderSide(color: colors.line.withValues(alpha: 0.8)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ImRadius.md),
          borderSide: BorderSide(color: colors.sage, width: 1.4),
        ),
      ),
    );
  }
}

/// 生产登录页：保留上游完整的账号逻辑，只把外观换成 iMemory。
class ImLoginPage extends ConsumerStatefulWidget {
  const ImLoginPage({super.key});

  @override
  ConsumerState<ImLoginPage> createState() => _ImLoginPageState();
}

class _ImLoginPageState extends ConsumerState<ImLoginPage> {
  var _version = '0.0.0';
  var _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadVersion());
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() => _version = info.version);
      }
    } catch (_) {
      // 版本号拿不到不影响登录。
    }
  }

  Future<void> _submit(String server, String email, String password) async {
    if (_loading) {
      return;
    }
    final strings = ImStrings.of(context);
    if (server.isEmpty || email.isEmpty || password.isEmpty) {
      setState(() => _error = strings('login.error'));
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final endpoint = await ref
          .read(authProvider.notifier)
          .validateServerUrl(punycodeEncodeUrl(normalizeServerUrl(server)));
      if (endpoint.isEmpty) {
        throw StateError('invalid server');
      }
      await ref.read(serverInfoProvider.notifier).getServerInfo();
      invalidateAllApiRepositoryProviders(ref);
      final result = await ref.read(authProvider.notifier).login(email, password);
      if (!mounted) {
        return;
      }
      if (result.shouldChangePassword && !result.isAdmin) {
        setState(() => _loading = false);
        unawaited(context.pushRoute(const ChangePasswordRoute()));
        return;
      }
      await _finishLogin();
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = strings('login.error');
          _loading = false;
        });
      }
    }
  }

  /// 登录成功后的收尾与上游 `LoginForm.finishLogin` 保持一致：先拿相册权限、启动首次同步，
  /// 再连 WebSocket 并进首页。新首页读的是本地图库，跳过同步会让已有照片的账号看到空页面。
  Future<void> _finishLogin() async {
    await ref.read(galleryPermissionNotifier.notifier).requestGalleryPermission();
    if (Platform.isAndroid && Store.get(StoreKey.manageLocalMediaAndroid, false)) {
      await _ensureManageMediaPermission();
    }
    // 登录页马上会被路由替换；先把后台任务需要的对象取出来，避免任务在页面销毁后读 ref。
    final background = ref.read(backgroundSyncProvider);
    final viewIntent = ref.read(viewIntentHandlerProvider);
    final syncAlbums = SettingsRepository.instance.appConfig.backup.syncAlbums;
    unawaited(_handleSyncFlow(background, viewIntent, syncAlbums));
    if (!mounted) {
      return;
    }
    ref.read(websocketProvider.notifier).connect();
    unawaited(ref.read(featureMessageServiceProvider).markSeen());
    unawaited(context.router.replaceAll([const TabShellRoute()]));
  }

  Future<void> _handleSyncFlow(BackgroundSyncManager background, ViewIntentHandler viewIntent, bool syncAlbums) async {
    await background.syncLocal(full: true);
    await background.syncRemote();
    await viewIntent.flushDeferredViewIntent();
    await background.hashAssets();
    if (syncAlbums) {
      await background.syncLinkedAlbum();
    }
  }

  Future<void> _ensureManageMediaPermission() async {
    final permission = ref.read(permissionRepositoryProvider);
    if (await permission.hasManageMediaPermission() || !mounted) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.t.manage_media_access_title),
        content: Text(dialogContext.t.manage_media_access_rationale),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(dialogContext.t.cancel)),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.t.manage_media_access_settings),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await permission.requestManageMediaPermission();
    }
  }

  @override
  Widget build(BuildContext context) {
    final server = Store.tryGet(StoreKey.serverEndpoint);
    return ImWelcomeGate(
      child: ImLoginScreen(
        initialServer: server,
        version: _version,
        loading: _loading,
        error: _error,
        onSubmit: (server, email, password) => unawaited(_submit(server, email, password)),
        onAdvanced: _loading ? null : () => unawaited(openIm(context, const _AdvancedLoginPage())),
        onLogs: () => unawaited(context.pushRoute(const AppLogRoute())),
      ),
    );
  }
}

class _AdvancedLoginPage extends StatelessWidget {
  const _AdvancedLoginPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.im.canvas,
      appBar: AppBar(
        leading: ImCircleButton(
          icon: const ImIcon(ImGlyph.chevronLeft, size: 20),
          onTap: () => Navigator.of(context).maybePop(),
        ),
        title: Text(ImStrings.of(context)('login.title')),
      ),
      body: SafeArea(child: LoginForm()),
    );
  }
}
