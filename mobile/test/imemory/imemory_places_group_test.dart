import 'package:flutter_test/flutter_test.dart';
import 'package:immich_mobile/imemory/data/im_footprint.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/pages/places/im_places_page.dart';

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
}
