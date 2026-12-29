import 'dart:ui';

import 'package:easy_localization/easy_localization.dart' show AssetLoader;
import 'package:immich_mobile/generated/codegen_loader.g.dart';

/// 这些文案说的确实是上游项目本身（购买许可证、官方支持渠道、上游版本发布、官方 App 的安装），
/// 换成 iMemory 反而是错的，保留原文。与网页端 `web/src/lib/imemory/design/brand.ts` 保持一致。
final _upstreamKeys = RegExp(r'^(buy|purchase_|official_immich|support_|my_immich|obtainium_|version_announcement)');

Object? _rename(String key, Object? value) => switch (value) {
  final String text => _upstreamKeys.hasMatch(key) ? text : text.replaceAll('Immich', 'iMemory'),
  final Map<String, dynamic> children => _renameAll(children),
  _ => value,
};

Map<String, dynamic> _renameAll(Map<String, dynamic> messages) => {
  for (final MapEntry(:key, :value) in messages.entries) key: _rename(key, value),
};

/// 加载语言包时把界面文案里的「Immich」换成「iMemory」。不直接改 `i18n/*.json` 的译文：
/// 那些文件由上游的翻译平台持续更新，改了每次升级都会冲突。
class ImBrandLoader extends AssetLoader {
  const ImBrandLoader();

  @override
  Future<Map<String, dynamic>?> load(String path, Locale locale) async {
    final messages = await const CodegenLoader().load(path, locale);
    return messages == null ? null : _renameAll(messages);
  }
}
