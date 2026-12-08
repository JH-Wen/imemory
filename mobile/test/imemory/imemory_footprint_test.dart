import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immich_mobile/data/db/main/database.dart';
import 'package:immich_mobile/data/db/main/table/remote/asset.drift.dart';
import 'package:immich_mobile/data/db/main/table/remote/exif.drift.dart';
import 'package:immich_mobile/data/db/main/table/user/user.drift.dart';
import 'package:immich_mobile/domain/models/asset/base_asset.model.dart';
import 'package:immich_mobile/imemory/data/im_footprint.dart';
import 'package:immich_mobile/imemory/widgets/im_footprint_map.dart';

void main() {
  group('loadImFootprint', () {
    late Drift db;

    setUp(() async {
      db = Drift(drift.DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
      await db.userEntity.insertOne(UserEntityCompanion.insert(id: 'me', name: 'Me', email: 'me@x'));
      await db.userEntity.insertOne(UserEntityCompanion.insert(id: 'other', name: 'O', email: 'o@x'));
    });

    tearDown(() => db.close());

    Future<void> photo(
      String id, {
      String owner = 'me',
      String? city,
      double? lat,
      double? lng,
      DateTime? at,
      AssetVisibility visibility = AssetVisibility.timeline,
      DateTime? deletedAt,
    }) async {
      await db.remoteAssetEntity.insertOne(
        RemoteAssetEntityCompanion.insert(
          id: id,
          name: '$id.jpg',
          type: AssetType.image,
          checksum: id,
          ownerId: owner,
          visibility: visibility,
          createdAt: drift.Value(at ?? DateTime(2024)),
          deletedAt: drift.Value(deletedAt),
        ),
      );
      await db.remoteExifEntity.insertOne(
        RemoteExifEntityCompanion.insert(
          assetId: id,
          city: drift.Value(city),
          latitude: drift.Value(lat),
          longitude: drift.Value(lng),
        ),
      );
    }

    test('按城市汇总平均坐标与张数，并按第一次到访排序', () async {
      await photo('a', city: '京都', lat: 35.0, lng: 135.7, at: DateTime(2020, 5, 1));
      await photo('b', city: '京都', lat: 35.2, lng: 135.9, at: DateTime(2021, 1, 1));
      await photo('c', city: '上海', lat: 31.2, lng: 121.4, at: DateTime(2018, 3, 1));

      final cities = await loadImFootprint(db, 'me');

      expect(cities.map((city) => city.name), ['上海', '京都']);
      final kyoto = cities[1];
      expect(kyoto.count, 2);
      expect(kyoto.latitude, closeTo(35.1, 1e-9));
      expect(kyoto.longitude, closeTo(135.8, 1e-9));
      expect(kyoto.firstSeen.year, 2020);
    });

    test('订阅会在照片被锁定后去掉那座城市', () async {
      // 回归：足迹曾只查询一次，照片被移进锁定文件夹后返回地点页仍显示旧城市。
      await photo('k1', city: '京都', lat: 35.0, lng: 135.7);
      await photo('s1', city: '上海', lat: 31.2, lng: 121.4);
      final updates = <List<String>>[];
      final subscription = watchImFootprint(
        db,
        'me',
      ).listen((cities) => updates.add(cities.map((city) => city.name).toList()));
      await pumpEventQueue();
      expect(updates.last, containsAll(['京都', '上海']));

      await (db.remoteAssetEntity.update()..where((row) => row.id.equals('k1'))).write(
        const RemoteAssetEntityCompanion(visibility: drift.Value(AssetVisibility.locked)),
      );
      await pumpEventQueue();
      expect(updates.last, ['上海']);
      await subscription.cancel();
    });

    test('排除别人的、已删除、归档 / 锁定、没坐标和 (0,0) 的照片', () async {
      await photo('mine', city: '杭州', lat: 30.2, lng: 120.1);
      await photo('theirs', owner: 'other', city: '大阪', lat: 34.6, lng: 135.5);
      await photo('trashed', city: '成都', lat: 30.5, lng: 104.0, deletedAt: DateTime(2025));
      await photo('archived', city: '冲绳', lat: 26.2, lng: 127.6, visibility: AssetVisibility.archive);
      await photo('locked', city: '札幌', lat: 43.0, lng: 141.3, visibility: AssetVisibility.locked);
      await photo('nowhere', city: '北京');
      // 相机没定位时写进去的 0,0 不能算成一次「去过」。
      await photo('null-island', city: '西宁', lat: 0, lng: 0);

      final cities = await loadImFootprint(db, 'me');

      expect(cities.map((city) => city.name), ['杭州']);
    });
  });

  group('imFootprintPlan', () {
    ImFootprintCity city(String name, double lat, double lng, {int count = 1}) =>
        ImFootprintCity(name: name, latitude: lat, longitude: lng, count: count, firstSeen: DateTime(2024));

    test('北在上、东在右', () {
      final positions = imFootprintPlan([city('上海', 31.2, 121.4), city('札幌', 43.0, 141.3)], 350, 196).positions;
      expect(positions[1].dy, lessThan(positions[0].dy), reason: '札幌更靠北，应该画在上面');
      expect(positions[1].dx, greaterThan(positions[0].dx), reason: '札幌更靠东，应该画在右边');
    });

    test('回归：关东几个县 + 大阪 + 上海、景德镇，方位都对', () {
      // 曾经埼玉画到东京下面、福岛画到千叶下面：上海 / 景德镇把经度拉得很开，关东挤成一团后被推乱。
      final cities = [
        city('东京都', 35.68, 139.7, count: 1303),
        city('千叶县', 35.6, 140.1, count: 347),
        city('新潟县', 37.0, 138.8, count: 178),
        city('群马县', 36.6, 138.9, count: 184),
        city('福岛县', 37.5, 139.9, count: 327),
        city('大阪府', 34.69, 135.5, count: 324),
        city('埼玉县', 35.86, 139.65, count: 305),
        city('神奈川县', 35.44, 139.6, count: 279),
        city('上海市', 31.2, 121.5, count: 309),
        city('景德镇', 29.3, 117.2, count: 341),
      ];
      final widths = [for (final c in cities) imFootprintNodeWidth(c.name, c.count, TextScaler.noScaling)];
      for (final width in [300.0, 330.0, 390.0]) {
        final plan = expectSound(cities, width, 196, widths);
        Offset at(String name) => plan.positions[cities.indexWhere((c) => c.name == name)];
        expect(at('埼玉县').dy, lessThan(at('东京都').dy), reason: '$width: 埼玉在东京北边');
        expect(at('神奈川县').dy, greaterThan(at('东京都').dy), reason: '$width: 神奈川在东京南边');
        expect(at('千叶县').dx, greaterThan(at('东京都').dx), reason: '$width: 千叶在东京东边');
        expect(at('大阪府').dx, lessThan(at('东京都').dx), reason: '$width: 大阪在东京西边');
        expect(at('新潟县').dy, lessThan(at('埼玉县').dy), reason: '$width: 新潟在埼玉北边');
        expect(at('福岛县').dy, lessThan(at('千叶县').dy), reason: '$width: 福岛在千叶北边');
        expect(plan.height, lessThanOrEqualTo(196 + 46), reason: '$width: 最多加一行');
      }
    });

    test('扎堆、分布全球、窄屏长名字时都互不重叠且方位对', () {
      final kanto = [
        city('东京', 35.68, 139.69),
        city('千叶', 35.61, 140.12),
        city('横滨', 35.44, 139.64),
        city('埼玉', 35.86, 139.65),
        city('镰仓', 35.32, 139.55),
        city('大阪', 34.69, 135.50),
        city('京都', 35.01, 135.77),
        city('神户', 34.69, 135.20),
        city('奈良', 34.69, 135.80),
        city('巴黎', 48.86, 2.35),
      ];
      final world = [
        city('柏林', 52.52, 13.40),
        city('奈良', 34.69, 135.80),
        city('纽约', 40.71, -74.01),
        city('米兰', 45.46, 9.19),
        city('横滨', 35.44, 139.64),
        city('东京', 35.68, 139.69),
        city('伦敦', 51.51, -0.13),
        city('洛杉矶', 34.05, -118.24),
        city('西雅图', 47.61, -122.33),
        city('上海', 31.23, 121.47),
      ];
      final yangtze = [
        city('上海', 31.23, 121.47),
        city('苏州', 31.30, 120.58),
        city('杭州', 30.27, 120.15),
        city('嘉兴', 30.75, 120.75),
        city('成都', 30.57, 104.07),
      ];
      for (final cities in [kanto, world, yangtze]) {
        for (final (width, label) in [(350.0, 70.0), (275.0, 140.0), (240.0, 132.0)]) {
          expectSound(cities, width, 196, List.filled(cities.length, label));
        }
      }
    });

    test('同一个点的多座城市也能摆开，十座叠在一点也很快算完', () {
      final pair = imFootprintPlan([city('A', 10, 10), city('B', 10, 10)], 300, 196).positions;
      expect(pair.every((p) => p.dx.isFinite && p.dy.isFinite), isTrue);
      expect((pair[0] - pair[1]).dx.abs() >= 69 || (pair[0] - pair[1]).dy.abs() >= 45, isTrue);
      final stack = [for (var i = 0; i < imFootprintMaxCities; i++) city('c$i', 35, 139)];
      final watch = Stopwatch()..start();
      expectSound(stack, 240, 196, List.filled(stack.length, 90));
      expect(watch.elapsedMilliseconds, lessThan(1000));
    });

    test('回归：画布比两个标签还窄时不抛错，标签（必要时收窄）不出画布', () {
      // 152 宽、两个 140 宽的标签：两个圆心都只能在 76，曾在取横坐标时强制解包抛错；
      // 142 宽时标签比可用宽度还宽，曾越出右边界 4px。
      for (final width in [152.0, 142.0, 100.0]) {
        final plan = imFootprintPlan([city('A', 35, 139), city('B', 35.5, 140)], width, 196, widths: [140, 140]);
        for (var i = 0; i < plan.positions.length; i++) {
          final p = plan.positions[i];
          expect(p.dx.isFinite && p.dy.isFinite, isTrue);
          expect(p.dx - plan.widths[i] / 2, greaterThanOrEqualTo(5.5), reason: '$width');
          expect(p.dx + plan.widths[i] / 2, lessThanOrEqualTo(width - 5.5), reason: '$width');
        }
      }
    });

    test('回归：注定排不下的行数不会用光预算，后面排得下的行数照样找得到', () {
      // 350×196、十个 100 宽标签：4 行搜满预算后，曾连 5 行的可行方案都没机会试，退成一城一行（466 高）。
      final cities = [for (var i = 0; i < imFootprintMaxCities; i++) city('c$i', 35 + 0.025 * i, 139 + 0.22 * i)];
      final plan = expectSound(cities, 350, 196, List<double>.filled(cities.length, 100));
      expect(plan.height, lessThanOrEqualTo(196 + 46));
    });

    test('回归：一行明显只放得下一个时不白搜，很快算完', () {
      // 275 宽、十个 132 宽的标签：每行只能放一个。曾在注定无解的行数上搜满预算。
      final cities = [for (var i = 0; i < imFootprintMaxCities; i++) city('c$i', 35 + i * 0.005, 139 + i * 0.3)];
      final widths = List<double>.filled(cities.length, 132);
      imFootprintPlan(cities, 275, 196, widths: widths);
      final watch = Stopwatch()..start();
      for (var k = 0; k < 20; k++) {
        imFootprintPlan(cities, 275, 196, widths: widths);
      }
      expect(watch.elapsedMicroseconds / 20, lessThan(5000));
      expectSound(cities, 275, 196, widths);
    });

    test('放得下时保持默认高度', () {
      final cities = [city('上海', 31.2, 121.4), city('札幌', 43.0, 141.3), city('大阪', 34.69, 135.5)];
      expect(imFootprintPlan(cities, 350, 196).height, 196);
    });

    test('超过上限时保留照片多的城市，顺序仍按到访先后', () {
      final cities = [
        for (var i = 0; i < imFootprintMaxCities + 3; i++)
          ImFootprintCity(
            name: 'c$i',
            latitude: i.toDouble(),
            longitude: i.toDouble(),
            count: i,
            firstSeen: DateTime(2000 + i),
          ),
      ];
      final stops = imFootprintStops(cities);
      expect(stops, hasLength(imFootprintMaxCities));
      expect(stops.first.name, 'c3', reason: '照片最少的 c0–c2 让出位置');
      expect(stops.map((city) => city.firstSeen.year), orderedEquals([for (var i = 3; i < 13; i++) 2000 + i]));
    });
  });

  test('邮戳上的张数保持两三个字符宽', () {
    expect(imCompactCount(7), '7');
    expect(imCompactCount(412), '412');
    expect(imCompactCount(1000), '1k');
    expect(imCompactCount(1840), '1.8k');
    expect(imCompactCount(12345), '12k');
  });

  test('规模权重按在场城市的最少到最多归一', () {
    ImFootprintCity c(int n) =>
        ImFootprintCity(name: '$n', latitude: 0, longitude: 0, count: n, firstSeen: DateTime(2024));
    final stops = [c(95), c(412), c(1840)];
    expect(imFootprintWeight(95, stops), 0);
    expect(imFootprintWeight(1840, stops), 1);
    expect(imFootprintWeight(412, stops), inExclusiveRange(0.3, 0.7));
    expect(imFootprintWeight(5, [c(5), c(5)]), 0.5);
  });

  test('名字长短不一时按各自宽度摆放，互不重叠、方位对且不出画布', () {
    // 回归：节点曾固定 70 宽，罗马字地名被截成「Minat…」；现在按名字量宽度，布局也按各自宽度避让。
    final cities = [
      ImFootprintCity(
        name: 'Aizu-Wakamatsu',
        latitude: 37.49,
        longitude: 139.93,
        count: 327,
        firstSeen: DateTime(2024),
      ),
      ImFootprintCity(name: '东京都', latitude: 35.68, longitude: 139.69, count: 1303, firstSeen: DateTime(2024)),
      ImFootprintCity(name: '埼玉县', latitude: 35.86, longitude: 139.65, count: 304, firstSeen: DateTime(2024)),
      ImFootprintCity(name: '神奈川县', latitude: 35.44, longitude: 139.64, count: 279, firstSeen: DateTime(2024)),
      ImFootprintCity(name: '千叶县', latitude: 35.61, longitude: 140.12, count: 347, firstSeen: DateTime(2024)),
      ImFootprintCity(name: 'Kanda-awajichō', latitude: 35.69, longitude: 139.77, count: 12, firstSeen: DateTime(2024)),
    ];
    final widths = [for (final c in cities) imFootprintNodeWidth(c.name, c.count, TextScaler.noScaling)];
    expect(widths.first, greaterThan(70), reason: '长名字要比原来的固定宽度宽');
    expectSound(cities, 350, 196, widths);
  });

  test('本地足迹只有城市、张数、首次到访或坐标变了才算变化', () {
    // 同步期间 drift 会反复重跑查询；内容不变时不能触发对服务端的重新请求。
    ImFootprintCity c(String name, int n) =>
        ImFootprintCity(name: name, latitude: 0, longitude: 0, count: n, firstSeen: DateTime(2024));
    expect(imSameFootprint([c('a', 1), c('b', 2)], [c('a', 1), c('b', 2)]), isTrue);
    expect(imSameFootprint([c('a', 1)], [c('a', 2)]), isFalse);
    expect(imSameFootprint([c('a', 1)], [c('a', 1), c('b', 1)]), isFalse);
    final moved = ImFootprintCity(name: 'a', latitude: 3, longitude: 0, count: 1, firstSeen: DateTime(2024));
    expect(imSameFootprint([c('a', 1)], [moved]), isFalse, reason: '改到另一个同名地点时要重新取区域');
    final earlier = ImFootprintCity(name: 'a', latitude: 0, longitude: 0, count: 1, firstSeen: DateTime(2023));
    expect(imSameFootprint([c('a', 1)], [earlier]), isFalse);
  });
}

/// 互不重叠、不出画布，任意两地南北 / 东西的先后与真实一致（差得很少的不计）。
ImFootprintPlan expectSound(List<ImFootprintCity> cities, double width, double base, List<double> widths) {
  final plan = imFootprintPlan(cities, width, base, widths: widths);
  final positions = plan.positions;
  expect(plan.height, greaterThanOrEqualTo(base));
  expect(imFootprintSound(cities, positions, widths), isTrue, reason: '$width: 有重叠或方位反了');
  for (var i = 0; i < cities.length; i++) {
    expect(positions[i].dx - widths[i] / 2, greaterThanOrEqualTo(-0.5), reason: '${cities[i].name} 出了左边');
    expect(positions[i].dx + widths[i] / 2, lessThanOrEqualTo(width + 0.5), reason: '${cities[i].name} 出了右边');
    expect(positions[i].dy - 12, greaterThanOrEqualTo(0), reason: '${cities[i].name} 出了上边');
    expect(positions[i].dy - 12 + 46, lessThanOrEqualTo(plan.height + 0.5), reason: '${cities[i].name} 出了底边');
    for (var j = 0; j < cities.length; j++) {
      if (cities[i].latitude - cities[j].latitude >= imFootprintOrderTolerance) {
        expect(positions[i].dy, lessThanOrEqualTo(positions[j].dy), reason: '${cities[i].name} 应不低于 ${cities[j].name}');
      }
      if (cities[j].longitude - cities[i].longitude >= imFootprintOrderTolerance) {
        expect(positions[i].dx, lessThan(positions[j].dx), reason: '${cities[i].name} 应在 ${cities[j].name} 西边');
      }
    }
  }
  return plan;
}
