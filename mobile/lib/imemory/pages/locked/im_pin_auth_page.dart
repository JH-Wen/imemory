import 'dart:async';
import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_sheet.dart';
import 'package:immich_mobile/providers/auth.provider.dart';
import 'package:immich_mobile/providers/local_auth.provider.dart';
import 'package:immich_mobile/routing/router.dart';
import 'package:pinput/pinput.dart';

/// 锁定文件夹的 PIN 码页（输入与首次设置）。
///
/// 流程与上游 `PinAuthPage` 一致：已有 PIN 时输入 6 位解锁并进入锁定文件夹；没有时先设置
/// （输两次），再回到输入；可选「使用生物识别」——先验证一次 PIN，再登记指纹 / 面容。
/// 外观换成一枚「封蜡」徽章 + 六格纸签，错误时徽章轻摇、变成陶土色。
class ImPinAuthPage extends ConsumerStatefulWidget {
  const ImPinAuthPage({super.key, this.createPinCode = false});

  final bool createPinCode;

  @override
  ConsumerState<ImPinAuthPage> createState() => _ImPinAuthPageState();
}

enum _Step { verify, create, confirm }

class _ImPinAuthPageState extends ConsumerState<ImPinAuthPage> {
  late _Step _step = widget.createPinCode ? _Step.create : _Step.verify;
  final _controller = TextEditingController();
  final _focus = FocusNode();
  String _firstPin = '';
  bool _error = false;
  bool _busy = false;
  bool _unlocked = false;

  /// 每次出错 +1，用来重新触发徽章的摇晃。
  int _shake = 0;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _fail() {
    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _error = true;
      _shake++;
    });
    _controller.clear();
  }

  Future<void> _onCompleted(String pin) async {
    if (_busy) {
      return;
    }
    switch (_step) {
      case _Step.verify:
        setState(() => _busy = true);
        final ok = await ref.read(authProvider.notifier).unlockPinCode(pin);
        if (!mounted) {
          return;
        }
        setState(() => _busy = false);
        if (!ok) {
          _fail();
          return;
        }
        setState(() => _unlocked = true);
        // 让「打开」的徽章停留一下，再换到锁定文件夹。
        await Future<void>.delayed(const Duration(milliseconds: 600));
        if (mounted) {
          unawaited(context.replaceRoute(const LockedFolderRoute()));
        }
      case _Step.create:
        _firstPin = pin;
        _controller.clear();
        setState(() {
          _step = _Step.confirm;
          _error = false;
        });
      case _Step.confirm:
        if (pin != _firstPin) {
          _firstPin = '';
          _fail();
          setState(() => _step = _Step.create);
          return;
        }
        setState(() => _busy = true);
        try {
          await ref.read(authProvider.notifier).setupPinCode(pin);
          if (!mounted) {
            return;
          }
          _controller.clear();
          setState(() {
            _busy = false;
            _error = false;
            _step = _Step.verify;
          });
        } catch (error) {
          if (!mounted) {
            return;
          }
          setState(() => _busy = false);
          _fail();
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(error.toString())));
        }
    }
  }

  Future<void> _useBiometric() async {
    final pin = await showImSheet<String>(
      context: context,
      builder: (sheetContext) => _BiometricSheet(onVerified: (pin) => Navigator.of(sheetContext).pop(pin)),
    );
    if (pin == null || !mounted) {
      return;
    }
    final registered = await ref.read(localAuthProvider.notifier).registerBiometric(context, pin);
    if (!registered || !mounted) {
      return;
    }
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(ImStrings.of(context)('locked.biometricOn'))));
    unawaited(context.replaceRoute(const LockedFolderRoute()));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final canBiometric = ref.watch(localAuthProvider.select((state) => state.canAuthenticate));
    final title = switch (_step) {
      _Step.verify => strings('locked.enter'),
      _Step.create => strings('locked.create'),
      _Step.confirm => strings('locked.confirm'),
    };
    final caption = switch (_step) {
      _Step.verify => _error ? strings('locked.wrong') : strings('locked.caption'),
      _Step.create => _error ? strings('locked.mismatch') : strings('locked.createCaption'),
      _Step.confirm => strings('locked.confirmCaption'),
    };

    return ImPage(
      title: strings('locked.title'),
      eyebrow: 'iMemory · Locked',
      accent: ImWashAccent.gold,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _focus.requestFocus,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(ImSpace.page, ImSpace.xxl, ImSpace.page, 120),
          children: [
            Center(
              child: _Seal(unlocked: _unlocked, error: _error, shake: _shake),
            ),
            const SizedBox(height: ImSpace.xxl),
            AnimatedSwitcher(
              duration: ImMotion.resolve(context, ImMotion.fast),
              child: Text(
                title,
                key: ValueKey(title),
                textAlign: TextAlign.center,
                style: ImType.title.copyWith(color: colors.ink),
              ),
            ),
            const SizedBox(height: ImSpace.sm),
            AnimatedSwitcher(
              duration: ImMotion.resolve(context, ImMotion.fast),
              child: Text(
                caption,
                key: ValueKey(caption),
                textAlign: TextAlign.center,
                style: ImType.bodySmall.copyWith(color: _error ? colors.terracottaDeep : colors.inkSoft, height: 1.5),
              ),
            ),
            const SizedBox(height: ImSpace.xxl),
            if (_step != _Step.verify) ...[
              _StepDots(step: _step == _Step.create ? 0 : 1),
              const SizedBox(height: ImSpace.lg),
            ],
            ImPinField(
              controller: _controller,
              focusNode: _focus,
              error: _error,
              enabled: !_busy && !_unlocked,
              onChanged: (value) {
                if (_error && value.isNotEmpty) {
                  setState(() => _error = false);
                }
              },
              onCompleted: (pin) => unawaited(_onCompleted(pin)),
            ),
            if (_step == _Step.verify && canBiometric) ...[
              const SizedBox(height: ImSpace.xxxl),
              Center(
                child: TextButton.icon(
                  onPressed: () => unawaited(_useBiometric()),
                  icon: ImIcon(ImGlyph.scan, size: 18, color: colors.sageDeep),
                  label: Text(strings('locked.biometric')),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 六格 PIN：每格一张小纸签，填入后显示一颗墨点；当前格描鼠尾草绿，出错整排变陶土色。
class ImPinField extends StatelessWidget {
  const ImPinField({
    super.key,
    required this.controller,
    this.focusNode,
    this.onCompleted,
    this.onChanged,
    this.error = false,
    this.enabled = true,
    this.autofocus = true,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onCompleted;
  final ValueChanged<String>? onChanged;
  final bool error;
  final bool enabled;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final width = math.min(48.0, (MediaQuery.sizeOf(context).width - ImSpace.page * 2 - 5 * 10) / 6);
    final base = PinTheme(
      width: width,
      height: width * 1.18,
      textStyle: ImType.title.copyWith(color: colors.ink),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(ImRadius.sm),
        border: Border.all(color: colors.line, width: 1),
      ),
    );
    return Center(
      child: Pinput(
        length: 6,
        controller: controller,
        focusNode: focusNode,
        autofocus: autofocus,
        enabled: enabled,
        obscureText: true,
        obscuringWidget: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: error ? colors.terracottaDeep : colors.ink, shape: BoxShape.circle),
        ),
        forceErrorState: error,
        separatorBuilder: (_) => const SizedBox(width: 10),
        hapticFeedbackType: HapticFeedbackType.selectionClick,
        defaultPinTheme: base,
        focusedPinTheme: base.copyDecorationWith(
          color: colors.surface,
          border: Border.all(color: colors.sage, width: 1.6),
        ),
        submittedPinTheme: base.copyDecorationWith(
          color: colors.sageWash.withValues(alpha: 0.6),
          border: Border.all(color: colors.sage.withValues(alpha: 0.35), width: 1),
        ),
        errorPinTheme: base.copyDecorationWith(
          color: colors.terracottaWash,
          border: Border.all(color: colors.terracotta, width: 1.4),
        ),
        showCursor: false,
        onChanged: onChanged,
        onCompleted: onCompleted,
      ),
    );
  }
}

/// 封蜡徽章：锁住时是暖金色的蜡封，解锁变鼠尾草绿；出错轻摇三下。
class _Seal extends StatelessWidget {
  const _Seal({required this.unlocked, required this.error, required this.shake});

  final bool unlocked;
  final bool error;
  final int shake;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final tint = unlocked ? colors.sage : (error ? colors.terracotta : colors.gold);
    final wash = unlocked ? colors.sageWash : (error ? colors.terracottaWash : colors.goldWash);
    final seal = AnimatedContainer(
      duration: ImMotion.resolve(context, ImMotion.base),
      curve: ImMotion.enter,
      width: 104,
      height: 104,
      decoration: BoxDecoration(
        color: wash,
        shape: BoxShape.circle,
        border: Border.all(color: tint.withValues(alpha: 0.35), width: 1),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 70,
        height: 70,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: tint.withValues(alpha: 0.5), width: 1.2),
        ),
        alignment: Alignment.center,
        child: AnimatedSwitcher(
          duration: ImMotion.resolve(context, ImMotion.base),
          transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child),
          child: ImIcon(
            unlocked ? ImGlyph.check : ImGlyph.lock,
            key: ValueKey(unlocked),
            size: 30,
            color: tint,
            strokeWidth: 1.7,
          ),
        ),
      ),
    );
    if (ImMotion.reduced(context) || shake == 0) {
      return seal;
    }
    return TweenAnimationBuilder<double>(
      key: ValueKey(shake),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      builder: (context, t, child) =>
          Transform.translate(offset: Offset(math.sin(t * math.pi * 6) * 8 * (1 - t), 0), child: child),
      child: seal,
    );
  }
}

class _StepDots extends StatelessWidget {
  const _StepDots({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 2; i++)
          AnimatedContainer(
            duration: ImMotion.resolve(context, ImMotion.fast),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == step ? 18 : 6,
            height: 6,
            decoration: BoxDecoration(color: i == step ? colors.sage : colors.line, borderRadius: ImRadius.brPill),
          ),
      ],
    );
  }
}

/// 登记生物识别前先验证一次 PIN。
class _BiometricSheet extends ConsumerStatefulWidget {
  const _BiometricSheet({required this.onVerified});

  final ValueChanged<String> onVerified;

  @override
  ConsumerState<_BiometricSheet> createState() => _BiometricSheetState();
}

class _BiometricSheetState extends ConsumerState<_BiometricSheet> {
  final _controller = TextEditingController();
  bool _error = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _verify(String pin) async {
    final ok = await ref.read(authProvider.notifier).unlockPinCode(pin);
    if (!mounted) {
      return;
    }
    if (!ok) {
      setState(() => _error = true);
      _controller.clear();
      return;
    }
    widget.onVerified(pin);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    // 键盘避让由 ImSheetBody 统一处理，这里不再加一次，否则小屏弹出键盘时会溢出。
    return Padding(
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ImSheetHeader(title: strings('locked.biometric')),
          Text(
            _error ? strings('locked.wrong') : strings('locked.biometricCaption'),
            style: ImType.bodySmall.copyWith(color: _error ? colors.terracottaDeep : colors.inkSoft),
          ),
          const SizedBox(height: ImSpace.xl),
          ImPinField(
            controller: _controller,
            error: _error,
            onChanged: (value) {
              if (_error && value.isNotEmpty) {
                setState(() => _error = false);
              }
            },
            onCompleted: (pin) => unawaited(_verify(pin)),
          ),
          const SizedBox(height: ImSpace.lg),
        ],
      ),
    );
  }
}
