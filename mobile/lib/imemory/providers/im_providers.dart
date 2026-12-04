import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/data/store.dart';
import 'package:immich_mobile/domain/models/album/album.model.dart';
import 'package:immich_mobile/domain/models/asset/base_asset.model.dart';
import 'package:immich_mobile/domain/models/events.model.dart';
import 'package:immich_mobile/domain/models/memory.model.dart';
import 'package:immich_mobile/domain/services/timeline.service.dart';
import 'package:immich_mobile/domain/utils/event_stream.dart';
import 'package:immich_mobile/imemory/data/im_visibility.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/models/search/search_filter.model.dart';
import 'package:immich_mobile/providers/infrastructure/album.provider.dart';
import 'package:immich_mobile/providers/infrastructure/db.provider.dart';
import 'package:immich_mobile/providers/infrastructure/memory.provider.dart';
import 'package:immich_mobile/providers/infrastructure/search.provider.dart';
import 'package:immich_mobile/providers/infrastructure/timeline.provider.dart';
import 'package:immich_mobile/providers/server_info.provider.dart';
import 'package:immich_mobile/providers/user.provider.dart';

/// 时间线按 [start, start+count) 整段校验，越界会抛 [RangeError]；图库可能比请求的窗口小，
/// 冷启动时 bucket 流也可能还没写入总数。这里统一夹到范围内，并在总数为 0 时短暂重试，
/// 避免「图库非空却显示空页面」。
Future<List<BaseAsset>> _loadTimeline(TimelineService service, int start, int requested) async {
  for (var attempt = 0; attempt < 3; attempt++) {
    final total = service.totalAssets;
    if (total > start) {
      final count = math.min(requested, total - start);
      try {
        return await service.loadAssets(start, count);
      } on RangeError {
        // 总数在读取期间被更新（例如同步刚写入新照片），重算后再试一次。
        continue;
      }
    }
    if (total == 0) {
      await _waitForTimeline(service);
      continue;
    }
    return const [];
  }
  // 最后一次等待期间可能刚好就绪；循环结束后再读一次，避免发布「total 为正、photos 为空」。
  final total = service.totalAssets;
  if (total > start) {
    try {
      return await service.loadAssets(start, math.min(requested, total - start));
    } on RangeError {
      return const [];
    }
  }
  return const [];
}

/// 新建的 TimelineService 要等 bucket 流首批查询完成才写入 totalAssets。
/// 在大相册 / 同步期间，这个查询可能超过几百毫秒；直接读取会得到空数组。
///
/// 三种结果要分开：bucket 确认为空（立即返回，空库是正常状态）、
/// 等待超时、查询本身报错。后两种必须抛出去，让上层显示错误页和重试，
/// 而不是把数据库故障画成「这里还没有照片」。
/// 整个等待窗口内都保留 bucket 查询本身的结果：慢查询正常返回空集合时，
/// 不能因为 300ms 的第一段超时就把「空库」当成「读取失败」。
Future<void> _waitForTimeline(TimelineService service) async {
  if (service.totalAssets > 0) {
    return;
  }

  final completer = Completer<void>();
  void complete() {
    if (!completer.isCompleted) {
      completer.complete();
    }
  }

  final buckets = service.watchBuckets().listen(
    (snapshot) {
      if (snapshot.every((bucket) => bucket.assetCount == 0) || service.totalAssets > 0) {
        complete();
      }
    },
    onError: (Object error, StackTrace stack) {
      if (!completer.isCompleted) {
        completer.completeError(error, stack);
      }
    },
  );
  final events = EventStream.shared.listen<TimelineReloadEvent>((_) {
    if (service.totalAssets > 0) {
      complete();
    }
  });
  final timer = Timer.periodic(const Duration(milliseconds: 60), (_) {
    if (service.totalAssets > 0) {
      complete();
    }
  });

  try {
    await completer.future.timeout(const Duration(milliseconds: 2000));
  } on TimeoutException {
    throw TimeoutException('timeline buckets did not arrive');
  } finally {
    timer.cancel();
    await events.cancel();
    await buckets.cancel();
  }
}

/// 图库内容一旦变化（后台同步、上传、删除），上游会发出 [TimelineReloadEvent]。
/// 首页与二级页都 watch 这个计数，事件到达时重新读取 TimelineService 的 buffer，
/// 而不是一直显示第一次进入时的旧照片。
class _TimelineRevision extends AutoDisposeNotifier<int> {
  @override
  int build() {
    final subscription = EventStream.shared.listen<TimelineReloadEvent>((_) {
      // 回忆查询是一次性读取：时间线变化后要让首页重新取一次，
      // 否则封面被锁定 / 删除后首页仍显示旧照片，直到回忆 provider 因别的原因失效。
      ref.invalidate(memoryLaneProvider);
      state++;
    });
    ref.onDispose(subscription.cancel);
    return 0;
  }
}

final _timelineRevisionProvider = NotifierProvider.autoDispose<_TimelineRevision, int>(_TimelineRevision.new);

/// 首页数据的适配器：把上游的「记忆」「时间线」「当前用户」合成页面真正需要的形状。
///
/// 任何一步失败都只让对应的那一块消失（没有记忆就展示最近一张），不要让整页报错——
/// 首页是打开 App 的第一眼。
final imHomeProvider = FutureProvider.autoDispose<ImHomeData>((ref) async {
  ref.watch(_timelineRevisionProvider);
  final user = ref.watch(currentUserProvider);

  List<Memory> memories = const [];
  try {
    memories = await ref.watch(memoryLaneProvider.future);
  } catch (error, stack) {
    debugPrint('imemory: failed to load memories: $error\n$stack');
  }

  List<BaseAsset> assets = const [];
  var total = 0;
  try {
    final service = ref.watch(timelineServiceProvider);
    assets = await _loadTimeline(service, 0, 120);
    total = service.totalAssets;

    // 「近七日」不能只看首屏：先补到跨过七天边界，最多扫 600 张，避免一次读整库。
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    while (assets.isNotEmpty &&
        assets.last.createdAt.toLocal().isAfter(cutoff) &&
        assets.length < total &&
        assets.length < 600) {
      final more = await _loadTimeline(service, assets.length, 120);
      if (more.isEmpty) {
        break;
      }
      assets = [...assets, ...more];
    }
  } catch (error, stack) {
    debugPrint('imemory: failed to load timeline: $error\n$stack');
  }

  final memoryRefs = memories
      .map(ImMemoryRef.fromMemory)
      .where((memory) => memory.cover != null && memory.photos.isNotEmpty)
      .toList(growable: false);
  final recent = assets.map(ImPhotoRef.fromAsset).toList(growable: false);
  final hero = memoryRefs.firstOrNull?.cover ?? recent.firstOrNull;

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final days = {
    for (final asset in assets)
      if (today
              .difference(
                DateTime(
                  asset.createdAt.toLocal().year,
                  asset.createdAt.toLocal().month,
                  asset.createdAt.toLocal().day,
                ),
              )
              .inDays
          case final diff when diff >= 0 && diff < 7)
        diff,
  };

  final name = user?.name.trim() ?? '';
  return ImHomeData(
    userName: name,
    hero: hero,
    heroIsMemory: hero != null && memoryRefs.isNotEmpty && identical(hero, memoryRefs.first.cover),
    memories: memoryRefs,
    recent: recent,
    totalPhotos: total > recent.length ? total : recent.length,
    lastSevenDays: List<bool>.generate(7, (index) => days.contains(index)),
    avatar: null,
  );
});

/// 时光流的数据范围。收藏在主时间线里会漏掉已归档的照片，所以单独走上游的收藏查询。
enum ImLibraryScope { timeline, favorites }

/// 时光流：首屏 90 张，滚到底再取 90 张。按天分组交给 UI 处理。
class ImLibraryNotifier extends AutoDisposeFamilyAsyncNotifier<ImLibraryData, ImLibraryScope> {
  TimelineService? _service;
  int _requested = 0;
  bool _loadingMore = false;
  int _generation = 0;

  @override
  Future<ImLibraryData> build(ImLibraryScope scope) async {
    ref.watch(_timelineRevisionProvider);
    ref.watch(currentUserProvider.select((user) => user?.id));
    // 刷新会从第一页重建；旧的分页请求返回时不能再写回 state。
    final generation = ++_generation;
    _loadingMore = false;
    try {
      final service = switch (scope) {
        ImLibraryScope.timeline => ref.watch(timelineServiceProvider),
        ImLibraryScope.favorites => ref.watch(imFavoriteTimelineProvider),
      };
      if (service == null) {
        return const ImLibraryData.empty();
      }
      _service = service;
      final assets = await _loadTimeline(service, 0, 90);
      if (generation != _generation) {
        return const ImLibraryData.empty();
      }
      _requested = assets.length;
      return _toData(assets.map(ImPhotoRef.fromAsset).toList(growable: false), service.totalAssets);
    } catch (error, stack) {
      debugPrint('imemory: failed to load library ($scope): $error\n$stack');
      if (generation != _generation) {
        return const ImLibraryData.empty();
      }
      // 首屏读不出来（数据库未就绪 / 迁移中）时必须进错误页，不能伪装成空图库。
      return const ImLibraryData.empty().copyWith(loadFailed: true);
    }
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    final service = _service;
    // 刷新期间 state 还是 AsyncLoading，valueOrNull 仍是旧列表；这时分页会把旧页写回新一代。
    if (current == null || service == null || !current.hasMore || _loadingMore || state.isLoading) {
      return;
    }
    _loadingMore = true;
    final generation = _generation;
    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final more = await _loadTimeline(service, _requested, 90);
      if (generation != _generation) {
        return;
      }
      if (more.isEmpty) {
        state = AsyncData(current.copyWith(loadingMore: false, hasMore: false));
        return;
      }
      _requested += more.length;
      final seen = <String>{};
      final merged = <ImPhotoRef>[
        for (final group in current.groups) ...group.photos,
        ...more.map(ImPhotoRef.fromAsset),
      ].where((photo) => seen.add(photo.id)).toList(growable: false);
      final total = service.totalAssets;
      state = AsyncData(_toData(merged, total).copyWith(hasMore: merged.length < total, loadingMore: false));
    } catch (_) {
      if (generation != _generation) {
        return;
      }
      state = AsyncData(current.copyWith(loadingMore: false, loadFailed: true));
    } finally {
      if (generation == _generation) {
        _loadingMore = false;
      }
    }
  }
}

final imLibraryProvider = AsyncNotifierProvider.autoDispose.family<ImLibraryNotifier, ImLibraryData, ImLibraryScope>(
  ImLibraryNotifier.new,
);

/// 收藏时间线：上游的收藏查询包含已归档照片，和资料库 → 收藏的范围一致。
/// 单独做成 provider，切换筛选时不会因为 notifier 重建而反复新建查询。
final imFavoriteTimelineProvider = Provider.autoDispose<TimelineService?>((ref) {
  final userId = ref.watch(currentUserProvider.select((user) => user?.id));
  if (userId == null) {
    return null;
  }
  final service = ref.watch(timelineFactoryProvider).favorite(userId);
  ref.onDispose(service.dispose);
  return service;
});

/// 查看器用的隐藏集合。family 参数是照片 ID 以 NUL 连接：同一批照片共用一条订阅，
/// 照片被锁定 / 删除 / 清空回收站后，查看器能立即撤下它。
/// 缺行与归档的判定跟随入口的查询范围（搜索 / 普通时间线与收藏墙不同）。
typedef ImVisibilityKey = ({String ids, bool missingIsHidden, bool includeArchive});

final imHiddenAssetIdsProvider = StreamProvider.autoDispose.family<Set<String>, ImVisibilityKey>((ref, key) {
  final ids = key.ids.isEmpty ? const <String>[] : key.ids.split('\u0000');
  return watchHiddenAssetIds(
    ref.watch(driftProvider),
    ids,
    missingIsHidden: key.missingIsHidden,
    includeArchive: key.includeArchive,
  );
});

/// 纯本地照片的可见性：系统相册同步删除后，查看器也不能继续停在旧图上。
final imHiddenLocalAssetIdsProvider = StreamProvider.autoDispose.family<Set<String>, String>((ref, key) {
  final ids = key.isEmpty ? const <String>[] : key.split('\u0000');
  return watchHiddenLocalAssetIds(ref.watch(driftProvider), ids);
});

ImLibraryData _toData(List<ImPhotoRef> photos, int total) {
  final sorted = [...photos]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  final groups = <DateTime, List<ImPhotoRef>>{};
  for (final photo in sorted) {
    final local = photo.createdAt.toLocal();
    final day = DateTime(local.year, local.month, local.day);
    groups.putIfAbsent(day, () => []).add(photo);
  }
  final ordered = groups.entries
      .map((entry) => ImDayGroup(day: entry.key, photos: entry.value))
      .toList(growable: false);
  final count = total > sorted.length ? total : sorted.length;
  return ImLibraryData(groups: ordered, total: count, hasMore: sorted.length < count);
}

/// 相册列表。每次进入都向上游要一次最新列表：`remoteAlbumProvider` 是常驻的，
/// 同一进程切换账号后旧列表仍留在内存里，直接复用会显示上一个账号的相册。
/// 与刷新分开，是因为下面的相册列表还要 watch `remoteAlbumProvider`；
/// 若在 body 里直接 refresh，watch 会让刷新与重建互相触发。
/// 刚退出、但本地库还没清掉成员关系的共享相册。
///
/// 退出只删服务端成员关系，本地库要等下一次同步；这期间任何全量刷新都会把相册
/// 重新读回来。先在本进程里按住，等下次启动或真正的列表刷新后再自然消失。
class ImHiddenAlbums extends Notifier<Map<String, DateTime>> {
  Timer? _expiry;

  @override
  Map<String, DateTime> build() {
    ref.onDispose(() => _expiry?.cancel());
    return const {};
  }

  void hide(String userId, String albumId) {
    state = {...state, '$userId/$albumId': DateTime.now()};
    _scheduleExpiry();
  }

  // TTL 到期时主动重算一次；否则只有下一次相册架刷新才会发现过期。
  void _scheduleExpiry() {
    _expiry?.cancel();
    _expiry = Timer(const Duration(minutes: 5), () {
      final cutoff = DateTime.now().subtract(const Duration(minutes: 5));
      state = Map.fromEntries(state.entries.where((entry) => entry.value.isAfter(cutoff)));
      if (state.isNotEmpty) {
        _scheduleExpiry();
      }
    });
  }
}

final imHiddenAlbumsProvider = NotifierProvider<ImHiddenAlbums, Map<String, DateTime>>(ImHiddenAlbums.new);

/// 已经删除 / 退出的相册。选项页可能在请求返回前被别的页面盖住，
/// 详情页靠这个标记在路由回来时仍然退出，而不是收到 null。
class ImDeletedAlbums extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void mark(String userId, String albumId) => state = {...state, '$userId/$albumId'};

  bool contains(String userId, String albumId) => state.contains('$userId/$albumId');

  void clear(String userId, String albumId) => state = state.where((id) => id != '$userId/$albumId').toSet();
}

final imDeletedAlbumsProvider = NotifierProvider<ImDeletedAlbums, Set<String>>(ImDeletedAlbums.new);

final _imAlbumsRefreshProvider = FutureProvider.autoDispose<void>((ref) async {
  await ref.read(remoteAlbumProvider.notifier).refresh();
});

final imAlbumsProvider = FutureProvider.autoDispose<List<ImAlbumRef>>((ref) async {
  final userId = ref.watch(currentUserProvider.select((user) => user?.id));
  try {
    await ref.watch(_imAlbumsRefreshProvider.future);
  } catch (error, stack) {
    debugPrint('imemory: failed to load albums: $error\n$stack');
    // 不要把常驻 provider 里上一个账号的列表继续交给当前用户。
    return const [];
  }
  final hidden = ref.watch(imHiddenAlbumsProvider);
  final now = DateTime.now();
  final prefix = '${userId ?? ''}/';
  final hiddenIds = hidden.entries
      .where((entry) => entry.key.startsWith(prefix) && now.difference(entry.value) < const Duration(minutes: 5))
      .map((entry) => entry.key.substring(prefix.length))
      .toSet();
  return ref
      .watch(remoteAlbumProvider)
      .albums
      .where((album) => !hiddenIds.contains(album.id))
      .map(
        (album) => ImAlbumRef(
          id: album.id,
          name: album.name,
          photoCount: album.assetCount,
          cover: album.thumbnailAssetId == null
              ? null
              : ImPhotoRef(id: album.thumbnailAssetId!, remoteId: album.thumbnailAssetId, createdAt: album.updatedAt),
          isShared: album.isShared,
          description: album.description,
          ownerName: album.ownerName,
        ),
      )
      .toList(growable: false);
});

/// 当前用户在某个相册里的角色。拿不到时返回 null：写操作默认隐藏，等确定后再出现。
final imAlbumRoleProvider = FutureProvider.autoDispose.family<AlbumUserRole?, ({String albumId, String? userId})>((
  ref,
  key,
) async {
  final userId = key.userId;
  if (userId == null) {
    return null;
  }
  try {
    return await ref.watch(remoteAlbumServiceProvider).getUserRole(key.albumId, userId);
  } catch (error, stack) {
    debugPrint('imemory: failed to read album role ${key.albumId}: $error\n$stack');
    return null;
  }
});

/// 当前用户是否有权往相册里加照片：所有者或共享编辑者。只读共享成员不该看到添加入口。
final imAlbumCanAddProvider = FutureProvider.autoDispose.family<bool, String>((ref, albumId) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) {
    return false;
  }
  try {
    final role = await ref.watch(remoteAlbumServiceProvider).getUserRole(albumId, user.id);
    return role == AlbumUserRole.owner || role == AlbumUserRole.editor;
  } catch (error, stack) {
    debugPrint('imemory: failed to read album role $albumId: $error\n$stack');
    return false;
  }
});

class ImAlbumPhotosNotifier extends AutoDisposeFamilyAsyncNotifier<ImAlbumPhotosData, String> {
  TimelineService? _service;
  int _requested = 0;
  bool _loadingMore = false;
  int _generation = 0;

  @override
  Future<ImAlbumPhotosData> build(String albumId) async {
    ref.watch(currentUserProvider.select((user) => user?.id));
    final generation = ++_generation;
    _loadingMore = false;
    try {
      final service = ref.watch(timelineFactoryProvider).remoteAlbum(albumId: albumId);
      _service = service;
      ref.onDispose(service.dispose);
      final assets = await _loadTimeline(service, 0, 90);
      if (generation != _generation) {
        return const ImAlbumPhotosData.empty();
      }
      _requested = assets.length;
      final total = service.totalAssets;
      return ImAlbumPhotosData(
        photos: assets.map(ImPhotoRef.fromAsset).toList(growable: false),
        total: total,
        hasMore: _requested < total,
      );
    } catch (error, stack) {
      debugPrint('imemory: failed to load album $albumId: $error\n$stack');
      if (generation != _generation) {
        return const ImAlbumPhotosData.empty();
      }
      return const ImAlbumPhotosData.empty().copyWith(loadFailed: true);
    }
  }

  /// 重试首屏：优先复用当前 TimelineService。
  /// 超时可能只是首批读取慢——立即 invalidate 会在用户每次点重试时把仍在工作的查询
  /// 从头再来，4 秒的相册永远等不到结果。这里先再等一轮；仍然失败（查询真的报错，
  /// 或确实等不到）才重建服务，重建会重新发起那次失败的资产读取。
  Future<void> retry() async {
    final service = _service;
    if (service == null) {
      ref.invalidateSelf();
      return;
    }
    final generation = ++_generation;
    _loadingMore = false;
    state = const AsyncLoading();
    try {
      final assets = await _loadTimeline(service, 0, 90);
      if (generation != _generation) {
        return;
      }
      _requested = assets.length;
      final total = service.totalAssets;
      state = AsyncData(
        ImAlbumPhotosData(
          photos: assets.map(ImPhotoRef.fromAsset).toList(growable: false),
          total: total,
          hasMore: _requested < total,
        ),
      );
    } catch (error, stack) {
      debugPrint('imemory: retry album failed: $error\n$stack');
      if (generation != _generation) {
        return;
      }
      ref.invalidateSelf();
    }
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    final service = _service;
    if (current == null || service == null || !current.hasMore || _loadingMore || state.isLoading) {
      return;
    }
    _loadingMore = true;
    final generation = _generation;
    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final more = await _loadTimeline(service, _requested, 90);
      if (generation != _generation) {
        return;
      }
      if (more.isEmpty) {
        state = AsyncData(current.copyWith(loadingMore: false, hasMore: false));
        return;
      }
      _requested += more.length;
      final seen = <String>{};
      final photos = <ImPhotoRef>[
        ...current.photos,
        ...more.map(ImPhotoRef.fromAsset),
      ].where((photo) => seen.add(photo.id)).toList(growable: false);
      final total = service.totalAssets;
      state = AsyncData(
        ImAlbumPhotosData(photos: photos, total: total, hasMore: photos.length < total, loadingMore: false),
      );
    } catch (_) {
      if (generation != _generation) {
        return;
      }
      state = AsyncData(current.copyWith(loadingMore: false));
    } finally {
      if (generation == _generation) {
        _loadingMore = false;
      }
    }
  }
}

final imAlbumPhotosProvider = AsyncNotifierProvider.autoDispose
    .family<ImAlbumPhotosNotifier, ImAlbumPhotosData, String>(ImAlbumPhotosNotifier.new);

/// 人物列表。首帧之后由本地库的 watch 流持续更新。
final imPeopleProvider = FutureProvider.autoDispose<List<ImPersonRef>>((ref) async {
  ref.watch(currentUserProvider.select((user) => user?.id));
  try {
    final people = await ref.watch(Store.people.all().future);
    final named = people.where((person) => person.name.isNotEmpty).toList()..sort((a, b) => a.name.compareTo(b.name));
    final unnamed = people.where((person) => person.name.isEmpty).toList();
    return [...named, ...unnamed].map((person) => ImPersonRef.fromPerson(person)).toList(growable: false);
  } catch (error, stack) {
    debugPrint('imemory: failed to load people: $error\n$stack');
    return const [];
  }
});

class ImPersonPhotosNotifier extends AutoDisposeFamilyAsyncNotifier<ImAlbumPhotosData, String> {
  TimelineService? _service;
  int _requested = 0;
  bool _loadingMore = false;
  int _generation = 0;

  @override
  Future<ImAlbumPhotosData> build(String personId) async {
    final userId = ref.watch(currentUserProvider.select((user) => user?.id));
    if (userId == null) {
      return const ImAlbumPhotosData.empty();
    }
    _generation++;
    _loadingMore = false;
    final generation = _generation;
    try {
      final service = ref.watch(timelineFactoryProvider).person(userId, personId);
      // factory 每次都新建一个会订阅 bucket 流的 TimelineService；不释放的话，
      // 离开人物页后图库更新仍会触发查询。
      _service = service;
      ref.onDispose(service.dispose);
      final assets = await _loadTimeline(service, 0, 90);
      if (generation != _generation) {
        return const ImAlbumPhotosData.empty();
      }
      _requested = assets.length;
      final total = service.totalAssets;
      return ImAlbumPhotosData(
        photos: assets.map(ImPhotoRef.fromAsset).toList(growable: false),
        total: total,
        hasMore: _requested < total,
      );
    } catch (error, stack) {
      debugPrint('imemory: failed to load person $personId: $error\n$stack');
      if (generation != _generation) {
        return const ImAlbumPhotosData.empty();
      }
      return const ImAlbumPhotosData.empty().copyWith(loadFailed: true);
    }
  }

  /// 与相册详情相同：先再等一轮慢查询，仍然失败才重建服务。
  Future<void> retry() async {
    final service = _service;
    if (service == null) {
      ref.invalidateSelf();
      return;
    }
    final generation = ++_generation;
    _loadingMore = false;
    state = const AsyncLoading();
    try {
      final assets = await _loadTimeline(service, 0, 90);
      if (generation != _generation) {
        return;
      }
      _requested = assets.length;
      final total = service.totalAssets;
      state = AsyncData(
        ImAlbumPhotosData(
          photos: assets.map(ImPhotoRef.fromAsset).toList(growable: false),
          total: total,
          hasMore: _requested < total,
        ),
      );
    } catch (error, stack) {
      debugPrint('imemory: retry person failed: $error\n$stack');
      if (generation != _generation) {
        return;
      }
      ref.invalidateSelf();
    }
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    final service = _service;
    if (current == null || service == null || !current.hasMore || _loadingMore || state.isLoading) {
      return;
    }
    _loadingMore = true;
    final generation = _generation;
    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final more = await _loadTimeline(service, _requested, 90);
      if (generation != _generation) {
        return;
      }
      if (more.isEmpty) {
        state = AsyncData(current.copyWith(loadingMore: false, hasMore: false));
        return;
      }
      _requested += more.length;
      final seen = {for (final photo in current.photos) photo.id};
      final photos = [...current.photos, ...more.map(ImPhotoRef.fromAsset).where((photo) => seen.add(photo.id))];
      final total = service.totalAssets;
      state = AsyncData(
        ImAlbumPhotosData(photos: photos, total: total, hasMore: photos.length < total, loadingMore: false),
      );
    } catch (_) {
      if (generation != _generation) {
        return;
      }
      state = AsyncData(current.copyWith(loadingMore: false));
    } finally {
      if (generation == _generation) {
        _loadingMore = false;
      }
    }
  }
}

final imPersonPhotosProvider = AsyncNotifierProvider.autoDispose
    .family<ImPersonPhotosNotifier, ImAlbumPhotosData, String>(ImPersonPhotosNotifier.new);

/// 菜单上的两个小计数（相册、人物）。取不到就显示为 null，不阻塞菜单。
final imShellCountsProvider = Provider.autoDispose<({int? albums, int? people})>((ref) {
  final albums = ref.watch(imAlbumsProvider).valueOrNull?.length;
  final people = ref.watch(imPeopleProvider).valueOrNull?.length;
  return (albums: albums, people: people);
});

/// 语义 / 文件名搜索：跟着服务端能力选搜索方式，支持继续翻页。
///
/// 服务端关闭智能搜索时不能只发 `context`（上游会走 smart search 并失败），
/// 要退回文件名搜索；结果超过一页时也要能继续取，而不是只看到前 100 张。
class ImSearchResultsNotifier
    extends
        AutoDisposeFamilyAsyncNotifier<
          ImAlbumPhotosData,
          ({String text, String language, DateTime? after, DateTime? before})
        > {
  SearchFilter? _filter;
  int? _nextPage;
  bool _loadingMore = false;
  int _generation = 0;
  bool _disposed = false;
  StreamSubscription<Set<String>>? _hidden;

  /// 完整结果与当前隐藏集合分开保存：可见列表每次都从两者派生。
  /// 这样分页失败 / 成功都只更新「原始结果」，不会用旧快照把已隐藏的照片写回来。
  final List<ImPhotoRef> _all = [];
  Set<String> _hiddenIds = const {};

  /// 本机同步表里见过的远端 ID。搜索翻页会重建可见性订阅，隐藏判定必须跨订阅保留，
  /// 否则新订阅会把已永久删除的上一页照片当成「尚未同步」而重新放出来。
  final Set<String> _knownRemote = {};

  /// 可见性订阅本身报错（数据库故障）时，列表上的旧缩略图不能再假装可信。
  var _visibilityFailed = false;

  @override
  Future<ImAlbumPhotosData> build(({String text, String language, DateTime? after, DateTime? before}) query) async {
    // invalidate 之后可能复用同一个 notifier 重新 build；旧回调置过的标记必须复位，
    // 否则新一轮的首次请求会被当成「已释放」直接丢掉。
    _disposed = false;
    final generation = ++_generation;
    ref.onDispose(() {
      _disposed = true;
      unawaited(_hidden?.cancel());
    });
    final text = query.text.trim();
    // 日期入口可以不带关键词：只按拍摄时间范围搜索也是上游支持的查询。
    if (text.isEmpty && query.after == null && query.before == null) {
      return const ImAlbumPhotosData.empty();
    }
    final smartSearch = ref.watch(serverInfoProvider.select((state) => state.serverFeatures.smartSearch));
    final filter = SearchFilter(
      context: smartSearch && text.isNotEmpty ? text : null,
      filename: !smartSearch && text.isNotEmpty ? text : null,
      language: query.language,
      people: const {},
      location: const SearchLocationFilter(),
      camera: const SearchCameraFilter(),
      date: SearchDateFilter(takenAfter: query.after, takenBefore: query.before),
      rating: const SearchRatingFilter(),
      display: const SearchDisplayFilters(isNotInAlbum: false, isArchive: false, isFavorite: false),
      mediaType: AssetType.other,
    );
    _filter = filter;
    _nextPage = 1;
    _all.clear();
    _hiddenIds = const {};
    _knownRemote.clear();
    _visibilityFailed = false;
    try {
      final result = await ref.watch(searchServiceProvider).search(filter, 1);
      // 页面已经离开或这一代请求已被新查询取代：不要再订阅数据库、也不要写回结果。
      if (_disposed || generation != _generation) {
        return const ImAlbumPhotosData.empty();
      }
      _nextPage = result?.nextPage;
      _all.addAll(result?.assets.map(ImPhotoRef.fromAsset) ?? const <ImPhotoRef>[]);
      _watchHidden();
      return _data();
    } catch (error, stack) {
      debugPrint('imemory: search failed: $error\n$stack');
      return const ImAlbumPhotosData.empty();
    }
  }

  ImAlbumPhotosData _data({bool loadingMore = false}) {
    // 核验失败时不能再把未经确认的旧结果画出来、让人点开；等重新订阅成功后再恢复。
    if (_visibilityFailed) {
      return ImAlbumPhotosData(
        photos: const [],
        total: 0,
        hasMore: _nextPage != null,
        loadingMore: loadingMore,
        loadFailed: true,
      );
    }
    final visible = _hiddenIds.isEmpty
        ? List<ImPhotoRef>.unmodifiable(_all)
        : _all.where((photo) => photo.remoteId == null || !_hiddenIds.contains(photo.remoteId)).toList(growable: false);
    return ImAlbumPhotosData(
      photos: visible,
      total: visible.length,
      hasMore: _nextPage != null,
      loadingMore: loadingMore,
      loadFailed: _visibilityFailed,
    );
  }

  /// 搜索结果是请求时的快照。照片被删除或移入锁定文件夹后，本地库会先知道；
  /// 跟着本地可见性重算可见列表。隐藏集合整批替换而不是累加，
  /// 照片从回收站恢复 / 解除锁定后还能重新出现。
  void _watchHidden() {
    unawaited(_hidden?.cancel());
    if (_disposed) {
      return;
    }
    final ids = _all.map((photo) => photo.remoteId).whereType<String>().toList(growable: false);
    _hidden =
        watchHiddenAssetIds(
          ref.read(driftProvider),
          ids,
          // 搜索结果是服务端刚确认的；首次同步尚未写入本地表时不能当成已删除。
          missingIsHidden: false,
          // 搜索查询本身排除了归档照片（display.isArchive == false），归档后应从结果里消失。
          includeArchive: false,
          seen: _knownRemote,
        ).listen(
          _applyHidden,
          // 数据库故障时订阅会终止：不能把上一次的隐藏集合当成最新结果继续展示。
          onError: (Object error, StackTrace stack) {
            if (_disposed) {
              return;
            }
            debugPrint('imemory: search visibility failed: $error\n$stack');
            _visibilityFailed = true;
            _publish();
          },
        );
  }

  /// 可见性订阅失败后重新核对；成功后清除失败标记。
  void retryVisibility() {
    if (_disposed) {
      return;
    }
    // 失败标记要等新的快照真正到达才清除，避免重试期间又把旧结果放出来。
    _watchHidden();
    _publish();
  }

  /// 删除成功后从结果里定向移除。服务端已返回、本地还没有同步行的照片
  /// 不会被可见性订阅当成「已隐藏」，只能由这里撤下。
  void drop(String id) {
    final before = _all.length;
    _all.removeWhere((photo) => photo.id == id);
    if (_disposed || _all.length == before) {
      return;
    }
    _watchHidden();
    _publish();
  }

  void _applyHidden(Set<String> hiddenIds) {
    if (_disposed) {
      return;
    }
    // 整批替换即可：监听结果已经包含「行不存在」的 ID，恢复可见时也会从集合里消失。
    _hiddenIds = hiddenIds;
    _visibilityFailed = false;
    _publish();
  }

  void _publish() {
    final current = state.valueOrNull;
    if (current == null) {
      return;
    }
    state = AsyncData(_data(loadingMore: current.loadingMore));
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    final filter = _filter;
    final page = _nextPage;
    if (current == null || filter == null || page == null || !current.hasMore || _loadingMore || _disposed) {
      return;
    }
    _loadingMore = true;
    final generation = _generation;
    state = AsyncData(_data(loadingMore: true));
    try {
      final result = await ref.read(searchServiceProvider).search(filter, page);
      if (_disposed || generation != _generation) {
        return;
      }
      if (result == null) {
        // 上游把超时 / 断网吞成 null。保留当前页游标，网络恢复后继续滚动还能重试，
        // 不能把它当成「没有下一页」，否则要重开搜索才能恢复。
        state = AsyncData(_data());
        return;
      }
      _nextPage = result.nextPage;
      final seen = {for (final photo in _all) photo.id};
      _all.addAll(result.assets.map(ImPhotoRef.fromAsset).where((photo) => seen.add(photo.id)));
      _watchHidden();
      state = AsyncData(_data());
    } catch (_) {
      if (_disposed || generation != _generation) {
        return;
      }
      state = AsyncData(_data());
    } finally {
      _loadingMore = false;
    }
  }
}

final imSearchResultsProvider = AsyncNotifierProvider.autoDispose
    .family<
      ImSearchResultsNotifier,
      ImAlbumPhotosData,
      ({String text, String language, DateTime? after, DateTime? before})
    >(ImSearchResultsNotifier.new);
