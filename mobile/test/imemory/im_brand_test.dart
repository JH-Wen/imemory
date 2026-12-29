import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:immich_mobile/constants/locales.dart';
import 'package:immich_mobile/generated/codegen_loader.g.dart';
import 'package:immich_mobile/imemory/design/im_brand.dart';

void main() {
  final upstream = RegExp(r'^(buy|purchase_|official_immich|support_|my_immich|obtainium_|version_announcement)');

  Iterable<(String, String)> flatten(Map<String, dynamic> messages) sync* {
    for (final MapEntry(:key, :value) in messages.entries) {
      if (value is Map<String, dynamic>) {
        yield* flatten(value);
      } else {
        yield (key, value as String);
      }
    }
  }

  List<(String, String)> unbranded(Map<String, dynamic> messages) => [
    for (final (key, text) in flatten(messages)) (key, text.replaceAll('iMemory', 'Immich')),
  ];

  test('每种语言的界面文案都不再出现 Immich，说上游项目本身的文案除外', () async {
    for (final locale in locales.values) {
      final messages = await const ImBrandLoader().load(translationsPath, locale);
      expect(messages, isNotNull, reason: '$locale');

      final leftovers = [
        for (final (key, text) in flatten(messages!))
          if (text.contains('Immich') && !upstream.hasMatch(key)) '$locale $key',
      ];
      expect(leftovers, isEmpty);
    }
  });

  test('只换名字：文案一条不少，嵌套结构不变，上游项目的文案保持原文', () async {
    const locale = Locale('en');
    final original = (await const CodegenLoader().load(translationsPath, locale))!;
    final renamed = (await const ImBrandLoader().load(translationsPath, locale))!;

    expect(renamed['welcome_to_immich'], 'Welcome to iMemory');
    expect(renamed['buy'], original['buy']);
    expect(renamed['admin'], isA<Map<String, dynamic>>());
    expect(unbranded(renamed), unbranded(original));
  });

  test('没有对应语言包时返回 null，由 easy_localization 走兜底语言', () async {
    expect(await const ImBrandLoader().load(translationsPath, const Locale('xx')), isNull);
  });
}
