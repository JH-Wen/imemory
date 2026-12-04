import 'package:drift/drift.dart';

import 'package:immich_mobile/data/db/main/database.dart';
import 'package:immich_mobile/domain/models/asset/base_asset.model.dart';

/// 监听一批远端资产在本机是否仍然可见。
///
/// 上游的 `watchDeletedAssetIds` 只返回「本地行还在、但已删除或不可见」的 ID；
/// 关闭回收站后直接永久删除时，本地行整个消失，那个查询不会报出它。
/// 这里反过来读取仍可见的 ID，再取差集。
///
/// [includeArchive] 跟随入口自己的查询范围：收藏墙会展示已归档照片，
/// 普通时间线与搜索不会；锁定与回收站始终排除。
///
/// [missingIsHidden] 为真时（本地时间线 / 相册列表），缺失的行视为已删除；
/// 为假时（搜索结果）只把「见过、后来消失」的行视为删除，避免首次同步尚未写入
/// 远端表时把服务端刚返回的结果全部撤掉。[seen] 由调用方持有，翻页重建订阅后
/// 仍记得上一页见过的行——否则新订阅会把已永久删除的照片当成「尚未同步」。
Stream<Set<String>> watchHiddenAssetIds(
  Drift db,
  List<String> ids, {
  bool missingIsHidden = true,
  bool includeArchive = true,
  Set<String>? seen,
}) {
  if (ids.isEmpty) {
    return Stream.value(const <String>{});
  }

  final query = db.remoteAssetEntity.selectOnly()
    ..addColumns([db.remoteAssetEntity.id, db.remoteAssetEntity.deletedAt, db.remoteAssetEntity.visibility])
    ..where(db.remoteAssetEntity.id.isIn(ids));

  final known = seen ?? <String>{};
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
      final inScope =
          visibility == AssetVisibility.timeline.index ||
          (includeArchive && visibility == AssetVisibility.archive.index);
      if (row.read(db.remoteAssetEntity.deletedAt) == null && inScope) {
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

/// 纯本地照片（尚未上传）没有远端行，只看系统相册同步进本地的记录。
/// 行消失说明照片已被移出设备或已转为远端资产，查看器应随之撤下它。
Stream<Set<String>> watchHiddenLocalAssetIds(Drift db, List<String> ids) {
  if (ids.isEmpty) {
    return Stream.value(const <String>{});
  }

  final query = db.localAssetEntity.selectOnly()
    ..addColumns([db.localAssetEntity.id])
    ..where(db.localAssetEntity.id.isIn(ids));

  return query.watch().map((rows) {
    final present = {for (final row in rows) ?row.read(db.localAssetEntity.id)};
    return {
      for (final id in ids)
        if (!present.contains(id)) id,
    };
  });
}
