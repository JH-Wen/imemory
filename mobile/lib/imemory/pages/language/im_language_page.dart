import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import 'package:immich_mobile/constants/locales.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';
import 'package:immich_mobile/imemory/widgets/im_sheet.dart';
import 'package:immich_mobile/services/localization.service.dart';

@immutable
class ImLanguageOption {
  const ImLanguageOption({required this.name, required this.code, required this.locale, required this.selected});

  final String name;
  final String code;
  final Locale locale;
  final bool selected;
}

/// 语言选择的纯 UI：搜索框 + 一张可滚动的纸面列表。
class ImLanguageScreen extends StatelessWidget {
  const ImLanguageScreen({
    super.key,
    required this.options,
    required this.query,
    required this.onQueryChanged,
    required this.onSelect,
    this.applying,
    this.onBack,
    this.controller,
  });

  final List<ImLanguageOption> options;
  final String query;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<Locale> onSelect;
  final Locale? applying;
  final VoidCallback? onBack;
  final TextEditingController? controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final current = options.where((option) => option.selected).firstOrNull;

    return ImPage(
      title: strings('language.title'),
      eyebrow: 'iMEMORY · LANGUAGE',
      subtitle: current?.name,
      onBack: onBack,
      padding: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.md),
            child: TextField(
              controller: controller,
              onChanged: onQueryChanged,
              textInputAction: TextInputAction.search,
              style: ImType.body.copyWith(color: colors.ink),
              decoration: InputDecoration(
                isDense: true,
                hintText: strings('language.search'),
                prefixIcon: Center(widthFactor: 1, child: ImIcon(ImGlyph.lens, size: 18, color: colors.inkFaint)),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          controller?.clear();
                          onQueryChanged('');
                        },
                        icon: ImIcon(ImGlyph.close, size: 15, color: colors.inkFaint),
                        tooltip: strings('common.close'),
                      ),
              ),
            ),
          ),
          Expanded(
            child: ImScrollFade(
              leading: 10,
              trailing: 28,
              child: options.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: ImSpace.huge),
                        ImEmptyState(
                          icon: ImGlyph.globe,
                          title: strings('language.noResults'),
                          body: strings('language.noResultsBody'),
                        ),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, 120),
                      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                      children: [
                        ImPaper(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (var i = 0; i < options.length; i++) ...[
                                if (i > 0)
                                  Divider(
                                    height: 0.8,
                                    thickness: 0.8,
                                    color: colors.line.withValues(alpha: 0.6),
                                    indent: ImSpace.lg + 34 + ImSpace.md,
                                    endIndent: ImSpace.lg,
                                  ),
                                _LanguageRow(
                                  option: options[i],
                                  busy: applying == options[i].locale,
                                  enabled: applying == null,
                                  onTap: () => onSelect(options[i].locale),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: ImSpace.xl),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: ImSpace.xs),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ImIcon(ImGlyph.info, size: 13, color: colors.inkFaint),
                              const SizedBox(width: ImSpace.sm),
                              Expanded(
                                child: Text(
                                  strings('language.note'),
                                  style: ImType.caption.copyWith(color: colors.inkFaint, height: 1.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({required this.option, required this.busy, required this.enabled, required this.onTap});

  final ImLanguageOption option;
  final bool busy;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return ImPress(
      onTap: enabled && !option.selected ? onTap : null,
      borderRadius: BorderRadius.circular(ImRadius.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: ImSpace.lg, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: option.selected ? colors.sage : colors.sageWash.withValues(alpha: 0.7),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  _initials(option.code),
                  style: ImType.caption.copyWith(
                    color: option.selected ? colors.onSage : colors.sageDeep,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              const SizedBox(width: ImSpace.md),
              Expanded(
                child: Text(
                  option.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ImType.body.copyWith(
                    color: colors.ink,
                    fontSize: 14.5,
                    fontWeight: option.selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              const SizedBox(width: ImSpace.sm),
              if (busy)
                ImSpinner(size: 16, color: colors.sage)
              else if (option.selected)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: colors.sageWash, borderRadius: ImRadius.brPill),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ImIcon(ImGlyph.check, size: 11, color: colors.sageDeep, strokeWidth: 2),
                      const SizedBox(width: 4),
                      Text(
                        strings('language.current'),
                        style: ImType.caption.copyWith(color: colors.sageDeep, fontSize: 9.5),
                      ),
                    ],
                  ),
                )
              else
                Text(option.code, style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 9.5)),
            ],
          ),
        ),
      ),
    );
  }

  static String _initials(String code) {
    final primary = code.split(RegExp('[-_]')).first;
    return primary.isEmpty ? '??' : primary.substring(0, primary.length.clamp(0, 2)).toUpperCase();
  }
}

/// 生产环境的语言页：读 easy_localization 的当前语言，点一下立即切换。
class ImLanguagePage extends StatefulWidget {
  const ImLanguagePage({super.key});

  @override
  State<ImLanguagePage> createState() => _ImLanguagePageState();
}

class _ImLanguagePageState extends State<ImLanguagePage> {
  final _search = TextEditingController();
  String _query = '';
  Locale? _applying;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<ImLanguageOption> get _options {
    final current = context.locale;
    final query = _query.trim().toLowerCase();
    return [
      for (final entry in locales.entries)
        if (query.isEmpty ||
            entry.key.toLowerCase().contains(query) ||
            entry.value.toLanguageTag().toLowerCase().contains(query))
          ImLanguageOption(
            name: _displayName(entry.key),
            code: entry.value.toLanguageTag(),
            locale: entry.value,
            selected: _sameLocale(current, entry.value),
          ),
    ];
  }

  Future<void> _apply(Locale locale) async {
    if (_applying != null) {
      return;
    }
    setState(() => _applying = locale);
    try {
      await context.setLocale(locale);
      await loadTranslations();
    } finally {
      if (mounted) {
        setState(() => _applying = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ImLanguageScreen(
      options: _options,
      query: _query,
      controller: _search,
      applying: _applying,
      onQueryChanged: (value) => setState(() => _query = value),
      onSelect: (locale) => unawaited(_apply(locale)),
      onBack: () => Navigator.of(context).maybePop(),
    );
  }

  static bool _sameLocale(Locale a, Locale b) {
    return a.languageCode == b.languageCode &&
        (a.scriptCode ?? '') == (b.scriptCode ?? '') &&
        (a.countryCode ?? '') == (b.countryCode ?? '');
  }

  /// `Chinese Simplified (zh_CN)` → `Chinese Simplified`；代码单独放在右侧。
  static String _displayName(String key) {
    final stripped = key.replaceFirst(RegExp(r'\s*\([^()]*\)\s*$'), '').trim();
    return stripped.isEmpty ? key : stripped;
  }
}
