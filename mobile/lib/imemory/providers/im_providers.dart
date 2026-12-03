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
/// 这里等首批 bucket（空相册立即返回）或最多约 2 秒，再让调用方重试。
Future<void> _waitForTimeline(TimelineService service) async {
  if (service.totalAssets > 0) {
    return;
  }
  try {
    final buckets = await service.watchBuckets().first.timeout(const Duration(milliseconds: 300));
    final count = buckets.fold<int>(0, (sum, bucket) => sum + bucket.assetCount);
    if (count == 0) {
      return;
    }
  } catch (_) {
    // 拿不到 bucket 快照就退回轮询 totalAssets。
  }

  final completer = Completer<void>();
  final subscription = EventStream.shared.listen<TimelineReloadEvent>((_) {
    if (service.totalAssets > 0 && !completer.isCompleted) {
      completer.complete();
    }
  });
  final timer = Timer.periodic(const Duration(milliseconds: 60), (_) {
    if (service.totalAssets > 0 && !completer.isCompleted) {
      completer.complete();
    }
  });
  try {
    await completer.future.timeout(const Duration(milliseconds: 2000), onTimeout: () {});
  } finally {
    timer.cancel();
    await subscription.cancel();
  }
}

/// 图库内容一旦变化（后台同步、上传、删除），上游会发出 [TimelineReloadEvent]。
/// 首页与二级页都 watch 这个计数，事件到达时重新读取 TimelineService 的 buffer，
/// 而不是一直显示第一次进入时的旧照片。
class _TimelineRevision extends AutoDisposeNotifier<int> {
  @override
  int build() {
    final subscription = EventStream.shared.listen<TimelineReloadEvent>((_) => state++);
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
final imAlbumsProvider = FutureProvider.autoDispose<List<ImAlbumRef>>((ref) async {
  ref.watch(currentUserProvider.select((user) => user?.id));
  try {
    await ref.read(remoteAlbumProvider.notifier).refresh();
  } catch (error, stack) {
    debugPrint('imemory: failed to load albums: $error\n$stack');
    // 不要把常驻 provider 里上一个账号的列表继续交给当前用户。
    return const [];
  }
  return ref
      .read(remoteAlbumProvider)
      .albums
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
      return const ImAlbumPhotosData.empty();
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
      return const ImAlbumPhotosData.empty();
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
    extends AutoDisposeFamilyAsyncNotifier<ImAlbumPhotosData, ({String text, String language})> {
  SearchFilter? _filter;
  int? _nextPage;
  bool _loadingMore = false;
  StreamSubscription<Set<String>>? _hidden;

  @override
  Future<ImAlbumPhotosData> build(({String text, String language}) query) async {
    ref.onDispose(() => unawaited(_hidden?.cancel()));
    final text = query.text.trim();
    if (text.isEmpty) {
      return const ImAlbumPhotosData.empty();
    }
    final smartSearch = ref.watch(serverInfoProvider.select((state) => state.serverFeatures.smartSearch));
    final filter = SearchFilter(
      context: smartSearch ? text : null,
      filename: smartSearch ? null : text,
      language: query.language,
      people: const {},
      location: const SearchLocationFilter(),
      camera: const SearchCameraFilter(),
      date: const SearchDateFilter(),
      rating: const SearchRatingFilter(),
      display: const SearchDisplayFilters(isNotInAlbum: false, isArchive: false, isFavorite: false),
      mediaType: AssetType.other,
    );
    _filter = filter;
    _nextPage = 1;
    try {
      final result = await ref.watch(searchServiceProvider).search(filter, 1);
      final photos = result?.assets.map(ImPhotoRef.fromAsset).toList(growable: false) ?? const <ImPhotoRef>[];
      _nextPage = result?.nextPage;
      _watchHidden(photos);
      return ImAlbumPhotosData(photos: photos, total: photos.length, hasMore: _nextPage != null);
    } catch (error, stack) {
      debugPrint('imemory: search failed: $error\n$stack');
      return const ImAlbumPhotosData.empty();
    }
  }

  /// 搜索结果是请求时的快照。照片被删除或移入锁定文件夹后，本地库会先知道；
  /// 跟着本地可见性把结果摘掉，避免新搜索页继续显示、继续能点开已隐藏的照片。
  void _watchHidden(List<ImPhotoRef> photos) {
    unawaited(_hidden?.cancel());
    final ids = photos.map((photo) => photo.id).toList(growable: false);
    _hidden = ref
        .read(driftProvider)
        .remoteAssetRepository
        .watchDeletedAssetIds(ids, AssetVisibility.timeline)
        .listen(_dropHidden);
  }

  void _dropHidden(Set<String> hiddenIds) {
    final current = state.valueOrNull;
    if (current == null || hiddenIds.isEmpty) {
      return;
    }
    final visible = current.photos.where((photo) => !hiddenIds.contains(photo.id)).toList(growable: false);
    if (visible.length == current.photos.length) {
      return;
    }
    state = AsyncData(
      ImAlbumPhotosData(
        photos: visible,
        total: visible.length,
        hasMore: current.hasMore,
        loadingMore: current.loadingMore,
      ),
    );
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    final filter = _filter;
    final page = _nextPage;
    if (current == null || filter == null || page == null || !current.hasMore || _loadingMore) {
      return;
    }
    _loadingMore = true;
    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final result = await ref.read(searchServiceProvider).search(filter, page);
      if (result == null) {
        // 上游把超时 / 断网吞成 null。保留当前页游标，网络恢复后继续滚动还能重试，
        // 不能把它当成「没有下一页」，否则要重开搜索才能恢复。
        state = AsyncData(current.copyWith(loadingMore: false));
        return;
      }
      _nextPage = result.nextPage;
      final seen = {for (final photo in current.photos) photo.id};
      final photos = [
        ...current.photos,
        ...result.assets.map(ImPhotoRef.fromAsset).where((photo) => seen.add(photo.id)),
      ];
      _watchHidden(photos);
      state = AsyncData(ImAlbumPhotosData(photos: photos, total: photos.length, hasMore: _nextPage != null));
    } catch (_) {
      state = AsyncData(current.copyWith(loadingMore: false));
    } finally {
      _loadingMore = false;
    }
  }
}

final imSearchResultsProvider = AsyncNotifierProvider.autoDispose
    .family<ImSearchResultsNotifier, ImAlbumPhotosData, ({String text, String language})>(ImSearchResultsNotifier.new);
