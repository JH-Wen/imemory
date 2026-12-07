import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/data/db/main/database.dart';
import 'package:immich_mobile/domain/models/asset/base_asset.model.dart';
import 'package:immich_mobile/providers/infrastructure/db.provider.dart';
import 'package:immich_mobile/providers/user.provider.dart';

/// 足迹上的一座城市：照片里这座城市的大致位置、拍了多少张、第一次在这里拍照是哪天。
@immutable
class ImFootprintCity {
  const ImFootprintCity({
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.count,
    required this.firstSeen,
    this.country,
  });

  final String name;
  final String? country;
  final double latitude;
  final double longitude;
  final int count;
  final DateTime firstSeen;
}

/// 本机同步库里按城市汇总的足迹。
///
/// 和上游 `getPlaces` 同一个口径（自己的、未删除、时间线可见、有城市名），另外要求有经纬度，
/// 位置取这座城市所有照片坐标的平均值。按第一次到访的先后排序，星图的虚线就按这个顺序连。
/// 只读本地库，不发请求；照片很多时也只是一条 GROUP BY。用 watch 订阅：照片被归档、锁定、
/// 删除或新同步进来时，停在地点页上的星图也会跟着更新。
final imFootprintProvider = StreamProvider.autoDispose<List<ImFootprintCity>>((ref) {
  final userId = ref.watch(currentUserProvider.select((user) => user?.id));
  if (userId == null) {
    return Stream.value(const []);
  }
  return watchImFootprint(ref.watch(driftProvider), userId);
});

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
