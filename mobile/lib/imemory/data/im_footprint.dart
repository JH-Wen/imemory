import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/data/db/main/database.dart';
import 'package:immich_mobile/domain/models/asset/base_asset.model.dart';
import 'package:immich_mobile/providers/api.provider.dart';
import 'package:immich_mobile/providers/infrastructure/db.provider.dart';
import 'package:immich_mobile/providers/user.provider.dart';
import 'package:openapi/api.dart' show ImemoryFootprintResponseDto;

/// 足迹上的一个区域。日本是都道府县、中国是地级市、其他国家是地点本身（服务端聚合，见
/// server/src/services/imemory-place.service.ts）；离线退回本地数据时，每个城市各自是一个区域。
@immutable
class ImFootprintCity {
  const ImFootprintCity({
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.count,
    required this.firstSeen,
    this.country,
    String? key,
    this.places = const [],
  }) : key = key ?? name;

  /// 稳定的区域标识（`JP.40`、`CN.32.5115`、`place:<id>`），用作邮戳的身份。
  final String key;

  /// 显示名（按界面语言本地化过）。
  final String name;
  final String? country;
  final double latitude;
  final double longitude;
  final int count;
  final DateTime firstSeen;

  /// 这个区域里的城市（照片里记录的原名 + 显示名 + 张数），照片多的在前。
  final List<ImFootprintMember> places;
}

/// 区域里的一个城市。[city] 是照片里记录的原名，打开地点详情要用它。
@immutable
class ImFootprintMember {
  const ImFootprintMember({required this.city, required this.name, required this.count});

  final String city;
  final String name;
  final int count;
}

/// 地点列表里一个城市所属的区域（日本的都道府县、中国的地级市，其他国家是地点本身）。
@immutable
class ImPlaceRegion {
  const ImPlaceRegion({required this.key, required this.name});

  final String key;
  final String name;
}

/// 足迹与地点显示名。
@immutable
class ImFootprintData {
  const ImFootprintData({this.regions = const [], this.placeNames = const {}, this.placeRegions = const {}});

  final List<ImFootprintCity> regions;

  /// 照片里记录的城市名 → 显示名（地点列表用）；离线时为空，列表显示原名。
  final Map<String, String> placeNames;

  /// 照片里记录的城市名 → 所属区域（地点列表按它分组）；离线时为空，列表不分组。
  final Map<String, ImPlaceRegion> placeRegions;
}

/// 足迹：优先用服务端按区域聚合、本地化过的结果；取不到（离线、旧服务端）时退回本机同步库，
/// 每个城市各自一个区域、显示原名。
///
/// 本机同步库的查询一直订阅着：照片被归档、锁定、删除或新同步进来时会重新取一次，停在地点页上
/// 也不会显示旧足迹。参数是界面语言（BCP 47）。
final imFootprintProvider = FutureProvider.autoDispose.family<ImFootprintData, String>((ref, language) async {
  final local = await ref.watch(_localFootprintProvider.future);
  try {
    final dto = await ref.read(apiServiceProvider).mapApi.getFootprint(language: language);
    if (dto != null) {
      final labels = imPlaceLabelsOf(dto);
      return ImFootprintData(
        regions: [
          for (final region in dto.regions)
            ImFootprintCity(
              key: region.key,
              name: region.name,
              latitude: region.latitude,
              longitude: region.longitude,
              count: region.count,
              firstSeen: region.firstSeen.toLocal(),
              places: [
                for (final place in region.places)
                  ImFootprintMember(city: place.city, name: place.name, count: place.count),
              ],
            ),
        ],
        placeNames: labels.names,
        placeRegions: labels.regions,
      );
    }
  } catch (_) {
    // 退回本地数据。
  }
  return ImFootprintData(regions: local);
});

/// 地点墙每个城市的显示名和所属区域。地点墙只放本人的照片，所以先按足迹（只算本人）里各区域的成员定：
/// 同一原名落在几个区域时取张数最多的（平票取区域 key 小的，与服务端、网页端一致），名字也用那个成员的译名。
/// 不能直接用 places[]——它把时间线伙伴的照片也算进去了，伙伴在和歌山拍的 50 张 Minato 会把本人东京的
/// Minato 拉到和歌山、名字也变成「湊」。足迹里没有的城市才退回 places[]；旧服务端不给区域时 regions 为空。
@visibleForTesting
({Map<String, String> names, Map<String, ImPlaceRegion> regions}) imPlaceLabelsOf(ImemoryFootprintResponseDto dto) {
  final names = <String, String>{};
  final regions = <String, ImPlaceRegion>{};
  for (final place in dto.places) {
    names[place.city] = place.name;
    final key = place.regionKey.orElse(null);
    final name = place.regionName.orElse(null);
    if (key != null && name != null) {
      regions[place.city] = ImPlaceRegion(key: key, name: name);
    }
  }
  final best = <String, (int, String)>{};
  for (final region in dto.regions) {
    for (final member in region.places) {
      final current = best[member.city];
      if (current != null &&
          !(member.count > current.$1 || (member.count == current.$1 && region.key.compareTo(current.$2) < 0))) {
        continue;
      }
      best[member.city] = (member.count, region.key);
      names[member.city] = member.name;
      regions[member.city] = ImPlaceRegion(key: region.key, name: region.name);
    }
  }
  return (names: names, regions: regions);
}

final _localFootprintProvider = StreamProvider.autoDispose<List<ImFootprintCity>>((ref) {
  final userId = ref.watch(currentUserProvider.select((user) => user?.id));
  if (userId == null) {
    return Stream.value(const []);
  }
  // 同步时表一变 drift 就会重跑查询；只有城市或张数真的变了才往下传，避免同步期间反复请求服务端。
  return watchImFootprint(ref.watch(driftProvider), userId).distinct(imSameFootprint);
});

/// 两份本地足迹是否相同：城市、张数、首次到访与平均坐标都一样。
/// 坐标也要比——把照片的位置改到另一个同名地点时，城市名和张数可以不变，但服务端会把它归到别的区域。
@visibleForTesting
bool imSameFootprint(List<ImFootprintCity> a, List<ImFootprintCity> b) {
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i].key != b[i].key ||
        a[i].count != b[i].count ||
        a[i].firstSeen != b[i].firstSeen ||
        (a[i].latitude - b[i].latitude).abs() > 1e-6 ||
        (a[i].longitude - b[i].longitude).abs() > 1e-6) {
      return false;
    }
  }
  return true;
}

@visibleForTesting
Future<List<ImFootprintCity>> loadImFootprint(Drift db, String userId) => _footprintQuery(db, userId).get().then(_map);

@visibleForTesting
Stream<List<ImFootprintCity>> watchImFootprint(Drift db, String userId) =>
    _footprintQuery(db, userId).watch().map(_map);

Selectable<QueryRow> _footprintQuery(Drift db, String userId) {
  return db.customSelect(
    'SELECT e.city AS city, MAX(e.country) AS country, AVG(e.latitude) AS lat, AVG(e.longitude) AS lng, '
    'COUNT(*) AS n, MIN(a.created_at) AS first_seen '
    'FROM remote_exif_entity e INNER JOIN remote_asset_entity a ON a.id = e.asset_id '
    'WHERE a.owner_id = ? AND a.deleted_at IS NULL AND a.visibility = ? '
    'AND e.city IS NOT NULL AND e.latitude IS NOT NULL AND e.longitude IS NOT NULL '
    // 0,0 是很多相机没定位时写进去的默认值，不是真的去过几内亚湾。
    'AND NOT (e.latitude = 0 AND e.longitude = 0) '
    'GROUP BY e.city ORDER BY first_seen ASC',
    variables: [Variable.withString(userId), Variable.withInt(AssetVisibility.timeline.index)],
    readsFrom: {db.remoteExifEntity, db.remoteAssetEntity},
  );
}

List<ImFootprintCity> _map(List<QueryRow> rows) {
  return [
    for (final row in rows)
      ImFootprintCity(
        name: row.read<String>('city'),
        places: [
          ImFootprintMember(city: row.read<String>('city'), name: row.read<String>('city'), count: row.read<int>('n')),
        ],
        country: row.readNullable<String>('country'),
        latitude: row.read<double>('lat'),
        longitude: row.read<double>('lng'),
        count: row.read<int>('n'),
        firstSeen: _parseDate(row.data['first_seen']),
      ),
  ];
}

/// 库里日期按文本存（`store_date_time_values_as_text`），聚合函数返回的是原始字符串。
DateTime _parseDate(Object? raw) {
  if (raw is String) {
    return DateTime.tryParse(raw) ?? DateTime.fromMillisecondsSinceEpoch(0);
  }
  if (raw is int) {
    return DateTime.fromMillisecondsSinceEpoch(raw * 1000);
  }
  return DateTime.fromMillisecondsSinceEpoch(0);
}
