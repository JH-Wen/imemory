import 'package:drift/drift.dart';

import 'package:immich_mobile/data/db/main/database.dart';
import 'package:immich_mobile/domain/models/asset/base_asset.model.dart';

/// 监听一批远端资产在本机是否仍然可见。
///
/// 上游的 `watchDeletedAssetIds` 只返回「本地行还在、但已删除或不可见」的 ID；
/// 关闭回收站后直接永久删除时，本地行整个消失，那个查询不会报出它。
/// 这里反过来读取仍处于 timeline 且未删除的 ID，再取差集：
/// 缺失的行、进回收站的行、被锁定的行都会进入隐藏集合。
Stream<Set<String>> watchHiddenAssetIds(Drift db, List<String> ids) {
  if (ids.isEmpty) {
    return Stream.value(const <String>{});
  }

  final query = db.remoteAssetEntity.selectOnly()
    ..addColumns([db.remoteAssetEntity.id, db.remoteAssetEntity.deletedAt, db.remoteAssetEntity.visibility])
    ..where(db.remoteAssetEntity.id.isIn(ids));

  return query.watch().map((rows) {
    final visible = <String>{};
    for (final row in rows) {
      final id = row.read(db.remoteAssetEntity.id);
      if (id != null &&
          row.read(db.remoteAssetEntity.deletedAt) == null &&
          row.read(db.remoteAssetEntity.visibility) == AssetVisibility.timeline.index) {
        visible.add(id);
      }
    }
    return {
      for (final id in ids)
        if (!visible.contains(id)) id,
    };
  });
}
