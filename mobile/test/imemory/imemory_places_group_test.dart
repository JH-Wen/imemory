import 'package:flutter_test/flutter_test.dart';
import 'package:immich_mobile/imemory/data/im_footprint.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/pages/places/im_places_page.dart';
import 'package:openapi/api.dart';

void main() {
  ImPlace place(String name, [String? regionKey, String? regionName]) => ImPlace(
    name: name,
    cover: ImPhotoRef(id: name, createdAt: DateTime(2024)),
    region: regionKey == null ? null : ImPlaceRegion(key: regionKey, name: regionName ?? regionKey),
  );

  List<(String?, bool, String)> shape(List<ImPlaceSection> sections) => [
    for (final s in sections) (s.title, s.others, s.places.map((p) => p.name).join(',')),
  ];

  test('同一区域的地点放在一节，节按地点数从多到少，单张卡的区域收进「其他地方」', () {
    final places = [
      place('Aizu-Wakamatsu', 'JP.08', '福岛县'),
      place('Minato', 'JP.40', '东京都'),
      place('Atsugi', 'JP.19', '神奈川县'),
      place('Kanda', 'JP.40', '东京都'),
      place('Kitakata', 'JP.08', '福岛县'),
      place('Shinjuku', 'JP.40', '东京都'),
      place('Atlantis'),
    ];

    expect(shape(imGroupPlaces(places)), [
      ('东京都', false, 'Minato,Kanda,Shinjuku'),
      ('福岛县', false, 'Aizu-Wakamatsu,Kitakata'),
      (null, true, 'Atsugi,Atlantis'),
    ]);
  });

  test('地点数相同的节按名字排，结果稳定', () {
    final places = [place('b1', 'B', '乙'), place('a1', 'A', '甲'), place('b2', 'B', '乙'), place('a2', 'A', '甲')];
    expect(imGroupPlaces(places).map((s) => s.title), ['乙', '甲'].toList()..sort());
  });

  test('凑不出两个地点的区域、或离线没有区域时不分组', () {
    final singles = [place('a', 'A'), place('b', 'B')];
    expect(shape(imGroupPlaces(singles)), [(null, false, 'a,b')]);
    final offline = [place('a'), place('b')];
    expect(shape(imGroupPlaces(offline)), [(null, false, 'a,b')]);
    expect(imGroupPlaces(const []).single.places, isEmpty);
  });

  test('回归：地点墙的区域和名字按本人的足迹定，不被伙伴的同名地点带走；旧服务端没有区域时为空', () {
    // 本人在东京有 3 张 Minato，伙伴在和歌山有 50 张：places[] 合计后给的是和歌山，地点墙要用东京。
    ImemoryFootprintRegionDto region(String key, String name, Map<String, int> members) => ImemoryFootprintRegionDto(
      count: members.values.fold(0, (a, b) => a + b),
      firstSeen: DateTime(2024),
      key: key,
      latitude: 0,
      longitude: 0,
      name: name,
      places: [
        for (final e in members.entries) ImemoryFootprintPlaceDto(city: e.key, name: '$name·${e.key}', count: e.value),
      ],
    );
    final dto = ImemoryFootprintResponseDto(
      regions: [
        region('JP.40', '东京都', {'Minato': 3, 'Kanda': 2}),
      ],
      places: [
        ImemoryPlaceNameDto(
          city: 'Minato',
          name: '湊',
          regionKey: const Optional.present('JP.43'),
          regionName: const Optional.present('和歌山县'),
        ),
        ImemoryPlaceNameDto(
          city: 'Paris',
          name: '巴黎',
          regionKey: const Optional.present('place:1'),
          regionName: const Optional.present('巴黎'),
        ),
        ImemoryPlaceNameDto(city: 'Old', name: 'Old'),
      ],
    );

    final labels = imPlaceLabelsOf(dto);

    expect(labels.regions['Minato']?.name, '东京都');
    expect(labels.names['Minato'], '东京都·Minato', reason: '名字也要用本人东京那一处的译名，不是伙伴和歌山的「湊」');
    expect(labels.regions['Kanda']?.key, 'JP.40');
    expect(labels.regions['Paris']?.key, 'place:1');
    expect(labels.names['Paris'], '巴黎');
    expect(labels.regions.containsKey('Old'), isFalse, reason: '旧服务端不给区域时不分组，也不报错');
    expect(labels.names['Old'], 'Old');
  });

  test('本人同名地点张数相同时，和服务端一样取区域 key 小的', () {
    // 回归：曾取响应里先出现（先去过）的区域，网页端（服务端规则）取的是 key 小的，两端分到不同的组。
    ImemoryFootprintRegionDto region(String key) => ImemoryFootprintRegionDto(
      count: 3,
      firstSeen: DateTime(2024),
      key: key,
      latitude: 0,
      longitude: 0,
      name: key,
      places: [ImemoryFootprintPlaceDto(city: 'Same', name: key, count: 3)],
    );
    final dto = ImemoryFootprintResponseDto(regions: [region('JP.43'), region('JP.40')], places: []);
    expect(imPlaceLabelsOf(dto).regions['Same']?.key, 'JP.40');
  });
}
