import 'package:flutter/material.dart';

import 'package:immich_mobile/domain/models/album/album.model.dart';
import 'package:immich_mobile/domain/models/asset/base_asset.model.dart';
import 'package:immich_mobile/domain/models/memory.model.dart';
import 'package:immich_mobile/domain/models/person.model.dart';

/// 新 UI 与上游数据层之间唯一的桥。
///
/// 页面只认识这些轻量模型，不认识 Drift 行、`RemoteAsset` 或 `TimelineService`。
/// 好处有两个：截图/预览时可以塞本地图片；上游改数据模型时只需要改这里的适配函数。
/// 每个模型都能从「真实数据」与「演示数据」两条路构造。
@immutable
class ImPhotoRef {
  const ImPhotoRef({
    required this.id,
    required this.createdAt,
    this.remoteId,
    this.localId,
    this.asset,
    this.image,
    this.thumbHash,
    this.width,
    this.height,
    this.duration,
    this.isVideo = false,
    this.isMotionPhoto = false,
    this.isFavorite = false,
  });

  factory ImPhotoRef.fromAsset(BaseAsset asset) {
    return ImPhotoRef(
      id: asset.id,
      createdAt: asset.createdAt,
      remoteId: asset.remoteId,
      localId: asset.localId,
      asset: asset,
      width: asset.width,
      height: asset.height,
      duration: asset.durationMs == null ? null : Duration(milliseconds: asset.durationMs!),
      isVideo: asset.isVideo,
      isMotionPhoto: asset.isMotionPhoto,
      isFavorite: asset.isFavorite,
    );
  }

  final String id;
  final DateTime createdAt;
  final String? remoteId;
  final String? localId;
  final BaseAsset? asset;

  /// 演示/预览用的本地图片。生产数据为 null，走上游缩略图。
  final ImageProvider? image;
  final String? thumbHash;
  final int? width;
  final int? height;
  final Duration? duration;
  final bool isVideo;
  final bool isMotionPhoto;
  final bool isFavorite;

  double get aspectRatio {
    final w = width;
    final h = height;
    if (w == null || h == null || w == 0 || h == 0) {
      return 1;
    }
    return w / h;
  }
}

@immutable
class ImMemoryRef {
  const ImMemoryRef({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.date,
    required this.cover,
    required this.photos,
  });

  factory ImMemoryRef.fromMemory(Memory memory) {
    final photos = memory.assets.map(ImPhotoRef.fromAsset).toList(growable: false);
    final year = memory.data.year;
    final title = switch (memory.type) {
      MemoryTypeEnum.onThisDay => '$year',
      MemoryTypeEnum.birthday => memory.data.personName ?? '',
    };
    final subtitle = switch (memory.type) {
      MemoryTypeEnum.onThisDay => memory.memoryAt.isUtc ? memory.memoryAt.toLocal().toString() : '',
      MemoryTypeEnum.birthday => '',
    };
    return ImMemoryRef(
      id: memory.id,
      title: title,
      subtitle: subtitle,
      date: memory.memoryAt,
      cover: photos.isEmpty ? null : photos.first,
      photos: photos,
    );
  }

  final String id;
  final String title;
  final String subtitle;
  final DateTime date;
  final ImPhotoRef? cover;
  final List<ImPhotoRef> photos;

  int get yearsAgo => DateTime.now().year - date.year;
}

@immutable
class ImAlbumRef {
  const ImAlbumRef({
    required this.id,
    required this.name,
    required this.photoCount,
    this.cover,
    this.isShared = false,
    this.description = '',
    this.ownerName = '',
  });

  factory ImAlbumRef.fromAlbum(RemoteAlbum album, {ImPhotoRef? cover}) {
    return ImAlbumRef(
      id: album.id,
      name: album.name,
      photoCount: album.assetCount,
      cover: cover,
      isShared: album.isShared,
      description: album.description,
      ownerName: album.ownerName,
    );
  }

  final String id;
  final String name;
  final int photoCount;
  final ImPhotoRef? cover;
  final bool isShared;
  final String description;
  final String ownerName;
}

@immutable
class ImPersonRef {
  const ImPersonRef({
    required this.id,
    required this.name,
    this.image,
    this.photoCount,
    this.birthDate,
    this.updatedAt,
  });

  factory ImPersonRef.fromPerson(Person person, {int? photoCount}) {
    return ImPersonRef(
      id: person.id,
      name: person.name,
      photoCount: photoCount,
      birthDate: person.birthDate,
      updatedAt: person.updatedAt,
    );
  }

  final String id;
  final String name;

  /// 演示/预览用；生产数据用 [faceUrl]。
  final ImageProvider? image;
  final int? photoCount;
  final DateTime? birthDate;

  /// 头像 URL 的缓存版本：换封面后必须换 key，否则旧图会一直命中缓存。
  final DateTime? updatedAt;
}

@immutable
class ImBackupSummary {
  const ImBackupSummary({
    required this.enabled,
    required this.total,
    required this.backedUp,
    required this.remaining,
    required this.processing,
    required this.uploading,
    required this.syncing,
    required this.failed,
    this.currentName,
    this.currentProgress = 0,
    this.error = false,
  });

  const ImBackupSummary.unknown()
    : enabled = false,
      total = 0,
      backedUp = 0,
      remaining = 0,
      processing = 0,
      uploading = 0,
      syncing = false,
      failed = 0,
      currentName = null,
      currentProgress = 0,
      error = false;

  /// 用户是否开启了自动备份。关闭时首页只给一个安静的「备份已关闭」提示。
  final bool enabled;
  final int total;
  final int backedUp;
  final int remaining;

  /// 缺少校验和、正在准备的照片数；不是「正在上传」。
  final int processing;

  /// 正在上传的非失败项。
  final int uploading;
  final bool syncing;
  final int failed;
  final String? currentName;
  final double currentProgress;
  final bool error;

  bool get isRunning => uploading > 0 || (syncing && total > 0);

  bool get isComplete => total > 0 && remaining == 0 && processing == 0 && uploading == 0 && !syncing && failed == 0;

  double get ratio => total <= 0 ? 0 : (backedUp / total).clamp(0.0, 1.0);

  bool get hasData => total > 0;
}

@immutable
class ImBackupUpload {
  const ImBackupUpload({required this.name, required this.progress, this.speed = '', this.failed = false});

  final String name;
  final double progress;
  final String speed;
  final bool failed;
}

/// 首页所需的一切。所有字段都能为空，页面必须因此也好看。
@immutable
class ImHomeData {
  const ImHomeData({
    required this.userName,
    required this.hero,
    required this.heroIsMemory,
    required this.memories,
    required this.recent,
    required this.totalPhotos,
    required this.lastSevenDays,
    required this.avatar,
    this.backup,
    this.albumCount,
    this.peopleCount,
    this.serverReachable = true,
  });

  const ImHomeData.empty()
    : userName = '',
      hero = null,
      heroIsMemory = false,
      memories = const [],
      recent = const [],
      totalPhotos = 0,
      lastSevenDays = const [false, false, false, false, false, false, false],
      avatar = null,
      backup = null,
      albumCount = null,
      peopleCount = null,
      serverReachable = true;

  final String userName;

  /// 主视觉照片。优先「往年今天」，没有就用最近一张。
  final ImPhotoRef? hero;
  final bool heroIsMemory;
  final List<ImMemoryRef> memories;
  final List<ImPhotoRef> recent;
  final int totalPhotos;

  /// 最近七天每天是否有照片，用来画一条「记忆脉冲」。
  final List<bool> lastSevenDays;
  final ImageProvider? avatar;

  /// 首页的备份状态。拿不到时为 null，不显示这一枚状态。
  final ImBackupSummary? backup;
  final int? albumCount;
  final int? peopleCount;

  /// 服务器最近一次请求是否成功；断网时首页需要安静地告诉用户「照片在本地」。
  final bool serverReachable;

  bool get isEmpty => hero == null && recent.isEmpty;

  ImHomeData copyWith({
    String? userName,
    ImPhotoRef? hero,
    bool? heroIsMemory,
    List<ImMemoryRef>? memories,
    List<ImPhotoRef>? recent,
    int? totalPhotos,
    List<bool>? lastSevenDays,
    ImageProvider? avatar,
    ImBackupSummary? backup,
    int? albumCount,
    int? peopleCount,
    bool? serverReachable,
  }) {
    return ImHomeData(
      userName: userName ?? this.userName,
      hero: hero ?? this.hero,
      heroIsMemory: heroIsMemory ?? this.heroIsMemory,
      memories: memories ?? this.memories,
      recent: recent ?? this.recent,
      totalPhotos: totalPhotos ?? this.totalPhotos,
      lastSevenDays: lastSevenDays ?? this.lastSevenDays,
      avatar: avatar ?? this.avatar,
      backup: backup ?? this.backup,
      albumCount: albumCount ?? this.albumCount,
      peopleCount: peopleCount ?? this.peopleCount,
      serverReachable: serverReachable ?? this.serverReachable,
    );
  }
}

@immutable
class ImDayGroup {
  const ImDayGroup({required this.day, required this.photos});

  final DateTime day;
  final List<ImPhotoRef> photos;
}

@immutable
class ImLibraryData {
  const ImLibraryData({
    required this.groups,
    required this.total,
    required this.hasMore,
    this.loadingMore = false,
    this.loadFailed = false,
  });

  const ImLibraryData.empty() : groups = const [], total = 0, hasMore = false, loadingMore = false, loadFailed = false;

  final List<ImDayGroup> groups;
  final int total;
  final bool hasMore;
  final bool loadingMore;

  /// 上一页读取失败时置真：收藏 / 视频筛选不要在同一页上无限自动重试。
  final bool loadFailed;

  ImLibraryData copyWith({int? total, bool? hasMore, bool? loadingMore, bool? loadFailed}) => ImLibraryData(
    groups: groups,
    total: total ?? this.total,
    hasMore: hasMore ?? this.hasMore,
    loadingMore: loadingMore ?? this.loadingMore,
    loadFailed: loadFailed ?? this.loadFailed,
  );

  bool get isEmpty => groups.isEmpty;
}

@immutable
class ImAlbumPhotosData {
  const ImAlbumPhotosData({
    required this.photos,
    required this.total,
    required this.hasMore,
    this.loadingMore = false,
    this.loadFailed = false,
  });

  const ImAlbumPhotosData.empty()
    : photos = const [],
      total = 0,
      hasMore = false,
      loadingMore = false,
      loadFailed = false;

  final List<ImPhotoRef> photos;
  final int total;
  final bool hasMore;
  final bool loadingMore;

  /// 首屏读取失败（数据库未就绪 / 超时）：详情页要显示重试，而不是空态。
  final bool loadFailed;

  ImAlbumPhotosData copyWith({
    List<ImPhotoRef>? photos,
    int? total,
    bool? hasMore,
    bool? loadingMore,
    bool? loadFailed,
  }) {
    return ImAlbumPhotosData(
      photos: photos ?? this.photos,
      total: total ?? this.total,
      hasMore: hasMore ?? this.hasMore,
      loadingMore: loadingMore ?? this.loadingMore,
      loadFailed: loadFailed ?? this.loadFailed,
    );
  }
}

@immutable
class ImPersonData {
  const ImPersonData({required this.person, required this.photos});

  final ImPersonRef person;
  final List<ImPhotoRef> photos;
}
