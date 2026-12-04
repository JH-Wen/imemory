import 'package:drift/drift.dart';

import 'package:immich_mobile/data/db/main/database.dart';
import 'package:immich_mobile/domain/models/asset/base_asset.model.dart';

/// 监听一批远端资产在本机是否仍然可见。
///
/// 上游的 `watchDeletedAssetIds` 只返回「本地行还在、但已删除或不可见」的 ID；
/// 关闭回收站后直接永久删除时，本地行整个消失，那个查询不会报出它。
/// 这里反过来读取仍可见的 ID，再取差集。
///
/// 可见范围是 `timeline` + `archive`：收藏墙允许展示已归档照片，锁定与回收站仍排除。
///
/// [missingIsHidden] 为真时（本地时间线 / 相册列表），缺失的行视为已删除；
/// 为假时（搜索结果）只把「见过、后来消失」的行视为删除，避免首次同步尚未写入
/// 远端表时把服务端刚返回的结果全部撤掉。
Stream<Set<String>> watchHiddenAssetIds(Drift db, List<String> ids, {bool missingIsHidden = true}) {
  if (ids.isEmpty) {
    return Stream.value(const <String>{});
  }

  final query = db.remoteAssetEntity.selectOnly()
    ..addColumns([db.remoteAssetEntity.id, db.remoteAssetEntity.deletedAt, db.remoteAssetEntity.visibility])
    ..where(db.remoteAssetEntity.id.isIn(ids));

  final known = <String>{};
  return query.watch().map((rows) {
    final present = <String>{};
    final visible = <String>{};
    for (final row in rows) {
      final id = row.read(db.remoteAssetEntity.id);
      if (id == null) {
        continue;
      }
      present.add(id);
      final visibility = row.read(db.remoteAssetEntity.visibility);
      if (row.read(db.remoteAssetEntity.deletedAt) == null &&
          (visibility == AssetVisibility.timeline.index || visibility == AssetVisibility.archive.index)) {
        visible.add(id);
      }
    }
    known.addAll(present);

    return {
      for (final id in ids)
        if (!visible.contains(id) && (missingIsHidden || known.contains(id))) id,
    };
  });
}
