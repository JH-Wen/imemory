import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';

/// 首次启动的三页引导。它只出现一次，之后直接进入登录。
///
/// 每一页只讲一件事：光是记忆、人是入口、数据是自己的。插画占大半屏，文字只做注解。
class ImWelcomeScreen extends StatefulWidget {
  const ImWelcomeScreen({super.key, this.onDone, this.onSkip, this.initialPage = 0});

  final VoidCallback? onDone;
  final VoidCallback? onSkip;
  final int initialPage;

  @override
  State<ImWelcomeScreen> createState() => _ImWelcomeScreenState();
}

class _ImWelcomeScreenState extends State<ImWelcomeScreen> {
  late final PageController _controller;
  late int _page;

  @override
  void initState() {
    super.initState();
    _page = widget.initialPage.clamp(0, 2);
    _controller = PageController(initialPage: _page);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static const _illustrations = [
    'assets/imemory/illustrations/onboarding_hero.webp',
    'assets/imemory/illustrations/empty_people.webp',
    'assets/imemory/illustrations/login_scene.webp',
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final slides = [
      (strings('login.onboarding1Title'), strings('login.onboarding1Body')),
      (strings('login.onboarding2Title'), strings('login.onboarding2Body')),
      (strings('login.onboarding3Title'), strings('login.onboarding3Body')),
    ];
    final last = _page == slides.length - 1;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ImWash(
        accent: ImWashAccent.terracotta,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(ImSpace.page, ImSpace.md, ImSpace.page, 0),
                child: Row(
                  children: [
                    Text('iMemory', style: ImType.title.copyWith(color: colors.ink, fontSize: 21, letterSpacing: -0.4)),
                    const SizedBox(width: 6),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(color: colors.gold, shape: BoxShape.circle),
                    ),
                    const Spacer(),
                    ImPress(
                      onTap: widget.onSkip,
                      borderRadius: ImRadius.brPill,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: ImSpace.sm, vertical: 4),
                        child: Text(strings('login.skip'), style: ImType.label.copyWith(color: colors.inkFaint)),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: slides.length,
                  onPageChanged: (index) => setState(() => _page = index),
                  itemBuilder: (context, index) {
                    final slide = slides[index];
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(ImSpace.page, ImSpace.lg, ImSpace.page, ImSpace.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: ImReveal(
                              key: ValueKey(index),
                              index: 0,
                              child: Center(
                                child: AspectRatio(
                                  aspectRatio: index == 2 ? 0.86 : 1.0,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: colors.surface,
                                      borderRadius: BorderRadius.circular(ImRadius.xxl),
                                      boxShadow: [
                                        BoxShadow(
                                          color: colors.shadow.withValues(alpha: 0.5),
                                          blurRadius: 38,
                                          spreadRadius: -10,
                                          offset: const Offset(0, 20),
                                        ),
                                      ],
                                      border: Border.all(color: colors.line.withValues(alpha: 0.6), width: 0.7),
                                    ),
                                    padding: const EdgeInsets.all(8),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(ImRadius.xxl - 6),
                                      child: Image.asset(
                                        _illustrations[index],
                                        fit: BoxFit.cover,
                                        filterQuality: FilterQuality.medium,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: ImSpace.xxl),
                          Row(
                            children: [
                              Text(
                                '0${index + 1}',
                                style: ImType.numeralSmall.copyWith(color: colors.gold, fontSize: 18),
                              ),
                              const SizedBox(width: ImSpace.sm),
                              ImScribble(width: 34, height: 9, color: colors.terracotta),
                            ],
                          ),
                          const SizedBox(height: ImSpace.sm),
                          Text(slide.$1, style: ImType.display.copyWith(color: colors.ink, fontSize: 27)),
                          const SizedBox(height: ImSpace.sm),
                          Text(slide.$2, style: ImType.bodySmall.copyWith(color: colors.inkSoft, height: 1.55)),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(ImSpace.page, ImSpace.md, ImSpace.page, ImSpace.xxl),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < slides.length; i++) ...[
                          AnimatedContainer(
                            duration: ImMotion.fast,
                            width: i == _page ? 20 : 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: i == _page ? colors.sage : colors.line,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          if (i != slides.length - 1) const SizedBox(width: 6),
                        ],
                      ],
                    ),
                    const SizedBox(height: ImSpace.lg),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: last
                            ? widget.onDone
                            : () => _controller.nextPage(duration: ImMotion.base, curve: ImMotion.enter),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(last ? strings('login.begin') : strings('login.next')),
                            const SizedBox(width: 6),
                            const ImIcon(ImGlyph.chevronRight, size: 15, color: Color(0xFFFFFDF8)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 引导门：读过一次直接放行到登录表单；没读过就先展示三页引导。
class ImWelcomeGate extends StatefulWidget {
  const ImWelcomeGate({super.key, required this.child});

  final Widget child;

  static const _seenKey = 'imemory_welcome_seen';
  static const _storage = FlutterSecureStorage();

  @override
  State<ImWelcomeGate> createState() => _ImWelcomeGateState();
}

class _ImWelcomeGateState extends State<ImWelcomeGate> {
  var _checked = false;
  var _needsWelcome = false;

  @override
  void initState() {
    super.initState();
    unawaited(_checkSeen());
  }

  Future<void> _checkSeen() async {
    try {
      final seen = await ImWelcomeGate._storage.read(key: ImWelcomeGate._seenKey);
      if (!mounted) {
        return;
      }
      setState(() {
        _needsWelcome = seen != '1';
        _checked = true;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _needsWelcome = true;
          _checked = true;
        });
      }
    }
  }

  Future<void> _finish() async {
    try {
      await ImWelcomeGate._storage.write(key: ImWelcomeGate._seenKey, value: '1');
    } catch (_) {
      // 写不进去也放行，最多下次再看一遍引导。
    }
    if (mounted) {
      setState(() => _needsWelcome = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked) {
      return const ColoredBox(color: Color(0xFFFAF7F1));
    }
    if (_needsWelcome) {
      return ImWelcomeScreen(onDone: () => unawaited(_finish()), onSkip: () => unawaited(_finish()));
    }
    return widget.child;
  }
}
