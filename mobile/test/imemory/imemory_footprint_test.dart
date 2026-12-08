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

  group('imFootprintLayout', () {
    ImFootprintCity city(String name, double lat, double lng, {int count = 1}) =>
        ImFootprintCity(name: name, latitude: lat, longitude: lng, count: count, firstSeen: DateTime(2024));

    test('北在上、东在右', () {
      final positions = imFootprintLayout([city('上海', 31.2, 121.4), city('札幌', 43.0, 141.3)], const Size(350, 196));
      expect(positions[1].dy, lessThan(positions[0].dy), reason: '札幌更靠北，应该画在上面');
      expect(positions[1].dx, greaterThan(positions[0].dx), reason: '札幌更靠东，应该画在右边');
    });

    test('挨得很近的城市被推开，邮戳互不重叠且都留在画布内', () {
      // 上海 / 苏州 / 杭州 / 嘉兴几乎挤在一点，再加一座远处的拉开比例尺。
      final cities = [
        city('上海', 31.23, 121.47),
        city('苏州', 31.30, 120.58),
        city('杭州', 30.27, 120.15),
        city('嘉兴', 30.75, 120.75),
        city('成都', 30.57, 104.07),
      ];
      const size = Size(350, 196);
      final positions = imFootprintLayout(cities, size);
      for (var i = 0; i < positions.length; i++) {
        expect(positions[i].dx, inInclusiveRange(0, size.width));
        expect(positions[i].dy, inInclusiveRange(0, size.height));
        for (var j = i + 1; j < positions.length; j++) {
          final delta = positions[j] - positions[i];
          final apart = delta.dx.abs() >= 70 - 0.5 || delta.dy.abs() >= 46 - 0.5;
          expect(apart, isTrue, reason: '${cities[i].name} 与 ${cities[j].name} 的邮戳压在一起');
        }
      }
    });

    test('同一个点的多座城市（跨度为 0）也能摆开而不是除零', () {
      final positions = imFootprintLayout([city('A', 10, 10), city('B', 10, 10)], const Size(300, 196));
      expect(positions.every((p) => p.dx.isFinite && p.dy.isFinite), isTrue);
      expect((positions[0] - positions[1]).distance, greaterThan(0));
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

    test('关东、关西扎堆加一座远方城市（10 座）时也互不重叠', () {
      // 回归：只做两两推开时，这组数据在 350×196 上仍有 7 对邮戳重叠，点击会落到别的城市。
      final cities = [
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
      const size = Size(350, 196);
      final positions = imFootprintLayout(cities, size);
      for (var i = 0; i < positions.length; i++) {
        for (var j = i + 1; j < positions.length; j++) {
          final delta = positions[j] - positions[i];
          final apart = delta.dx.abs() >= 70 - 1 || delta.dy.abs() >= 46 - 1;
          expect(apart, isTrue, reason: '${cities[i].name} 与 ${cities[j].name} 的邮戳压在一起');
        }
      }
    });

    test('分布在全球、贪心放置会切碎空处的 10 座城市也互不重叠', () {
      // 回归：按顺序贪心放置时，前面的城市把空处切碎，横滨与上海几乎完全叠在一起。
      final cities = [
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
      final positions = imFootprintLayout(cities, const Size(350, 196));
      for (var i = 0; i < positions.length; i++) {
        for (var j = i + 1; j < positions.length; j++) {
          final delta = positions[j] - positions[i];
          final apart = delta.dx.abs() >= 70 - 1 || delta.dy.abs() >= 46 - 1;
          expect(apart, isTrue, reason: '${cities[i].name} 与 ${cities[j].name} 的邮戳压在一起');
        }
      }
    });

    test('最南端城市的名字留在画布里', () {
      // 回归：底边只按圆心留白，名字（在圆点下方）会被卡片裁掉。
      final positions = imFootprintLayout([city('东京', 35.68, 139.69), city('札幌', 43.06, 141.35)], const Size(350, 196));
      final lowest = positions.map((p) => p.dy).reduce((a, b) => a > b ? a : b);
      expect(lowest - 12 + 46, lessThanOrEqualTo(196));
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

  test('名字长短不一时按各自宽度摆放，互不重叠且不出画布', () {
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
    const size = Size(350, 196);
    final positions = imFootprintLayout(cities, size, widths: widths);
    for (var i = 0; i < positions.length; i++) {
      expect(positions[i].dx - widths[i] / 2, greaterThanOrEqualTo(0));
      expect(positions[i].dx + widths[i] / 2, lessThanOrEqualTo(size.width));
      for (var j = i + 1; j < positions.length; j++) {
        final delta = positions[j] - positions[i];
        final apart = delta.dx.abs() >= (widths[i] + widths[j]) / 2 - 1 || delta.dy.abs() >= 46 - 1;
        expect(apart, isTrue, reason: '${cities[i].name} 与 ${cities[j].name} 压在一起');
      }
    }
  });

  test('窄屏上一排长名字时画布加高，邮戳仍互不重叠', () {
    // 回归：格位按最宽的名字算不够时，曾直接返回仍然压着的位置（350×196 宽 120 有 4 对重叠）。
    final cities = [
      for (final (lat, lon) in [
        (31.23, 121.47),
        (35.68, 139.69),
        (35.44, 139.64),
        (35.61, 140.12),
        (35.86, 139.65),
        (37.75, 140.47),
        (34.69, 135.5),
        (29.27, 117.21),
        (30.27, 120.15),
        (34.98, 138.38),
      ])
        ImFootprintCity(name: '$lat', latitude: lat, longitude: lon, count: 10, firstSeen: DateTime(2024)),
    ];
    for (final (width, label) in [(350.0, 120.0), (275.0, 140.0), (240.0, 132.0)]) {
      final widths = List<double>.filled(cities.length, label);
      final size = Size(width, imFootprintHeight(widths, width, 196));
      expect(size.height, greaterThan(196));
      final positions = imFootprintLayout(cities, size, widths: widths);
      for (var i = 0; i < positions.length; i++) {
        expect(positions[i].dy - 12 + 46, lessThanOrEqualTo(size.height), reason: '$width: 超出画布底边');
        for (var j = i + 1; j < positions.length; j++) {
          final delta = positions[j] - positions[i];
          final apart = delta.dx.abs() >= label - 1 || delta.dy.abs() >= 46 - 1;
          expect(apart, isTrue, reason: '$width×$label: ${cities[i].name} 与 ${cities[j].name} 压在一起');
        }
      }
    }
    expect(imFootprintHeight(List.filled(4, 70), 350, 196), 196, reason: '放得下时保持默认高度');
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
