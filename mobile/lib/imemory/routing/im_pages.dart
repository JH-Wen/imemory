import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/domain/models/album/album.model.dart';
import 'package:immich_mobile/domain/models/asset/base_asset.model.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/pages/albums/im_album_options_page.dart';
import 'package:immich_mobile/imemory/pages/albums/im_albums_page.dart';
import 'package:immich_mobile/imemory/pages/library/im_library_page.dart';
import 'package:immich_mobile/imemory/pages/people/im_people_page.dart';
import 'package:immich_mobile/imemory/pages/search/im_search_page.dart';
import 'package:immich_mobile/imemory/providers/im_providers.dart';
import 'package:immich_mobile/imemory/routing/im_navigation.dart';
import 'package:immich_mobile/providers/auth.provider.dart';
import 'package:immich_mobile/providers/infrastructure/album.provider.dart';
import 'package:immich_mobile/providers/infrastructure/readonly_mode.provider.dart';
import 'package:immich_mobile/providers/user.provider.dart';
import 'package:immich_mobile/routing/router.dart';

/// 这些页面把「预览用的纯 UI」接到真实 provider 与导航上。
/// 页面本身因此可以在截图里直接实例化，不必起数据库、服务器或 Riverpod 容器。
class ImemoryLibraryPage extends ConsumerWidget {
  const ImemoryLibraryPage({super.key, this.initialFilter = ImLibraryFilter.all});

  final ImLibraryFilter initialFilter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 不传 previewData：页面自己 watch provider，滚动到底才能真正触发 loadMore。
    final readOnly = ref.watch(readonlyModeProvider);
    return ImLibraryPage(
      initialFilter: initialFilter,
      onOpenPhotos: (photos, index, {includeArchive = false}) =>
          unawaited(openImViewer(context, photos, index, includeArchive: includeArchive)),
      onSetUpBackup: readOnly ? null : () => unawaited(context.pushRoute(const BackupRoute())),
    );
  }
}

class ImemorySearchPage extends ConsumerWidget {
  const ImemorySearchPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ImSearchPage(
      onOpenPeople: () => unawaited(openIm(context, const ImemoryPeoplePage())),
      // 日期入口在搜索页内部选时间范围，不再跳去普通时光流。
      onOpenPlaces: () => unawaited(context.pushRoute(PlaceRoute(currentLocation: null))),
      onOpenVideos: () => unawaited(openIm(context, const ImemoryLibraryPage(initialFilter: ImLibraryFilter.videos))),
      onOpenArchive: () => unawaited(context.pushRoute(const ArchiveRoute())),
      onOpenPhotos: (photos, index, live, onDelete, onFullActionsClosed) => unawaited(
        openImViewer(
          context,
          photos,
          index,
          live: live,
          missingIsHidden: false,
          includeArchive: false,
          onDelete: onDelete,
          onFullActionsClosed: onFullActionsClosed,
        ),
      ),
    );
  }
}

class ImemoryAlbumsPage extends ConsumerWidget {
  const ImemoryAlbumsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(imAlbumsProvider);
    final readOnly = ref.watch(readonlyModeProvider);
    return ImAlbumsPage(
      albums: async.valueOrNull ?? const [],
      loading: async.isLoading && !async.hasValue,
      onOpenAlbum: (album) => unawaited(openIm(context, ImemoryAlbumPage(album: album))),
      onCreateAlbum: readOnly ? null : () => unawaited(_createAlbum(context, ref)),
    );
  }

  Future<void> _createAlbum(BuildContext context, WidgetRef ref) async {
    await context.pushRoute(const CreateAlbumRoute());
    if (context.mounted) {
      ref.invalidate(imAlbumsProvider);
    }
  }
}

class ImemoryAlbumPage extends ConsumerStatefulWidget {
  const ImemoryAlbumPage({super.key, required this.album});

  final ImAlbumRef album;

  @override
  ConsumerState<ImemoryAlbumPage> createState() => _ImemoryAlbumPageState();
}

class _ImemoryAlbumPageState extends ConsumerState<ImemoryAlbumPage> {
  ImAlbumRef get album => widget.album;

  /// 查看器打开后相册仍可能在下面重新取照片（删除、移出相册）。
  /// 用同一个 notifier 把新列表推给已经打开的查看器，避免它继续停在旧成员上。
  final _live = ValueNotifier<List<ImPhotoRef>>(const []);
  bool _albumGone = false;
  bool _gonePopped = false;

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  void _refreshAlbum() {
    ref.invalidate(imAlbumPhotosProvider(album.id));
    // 相册架 watch 的是 remoteAlbumProvider；重新算一次张数，删除的照片才会从架上的数字里消失。
    unawaited(ref.read(remoteAlbumProvider.notifier).refresh());
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(imAlbumPhotosProvider(album.id));
    final data = async.valueOrNull ?? const ImAlbumPhotosData.empty();
    ref.listen(imAlbumPhotosProvider(album.id), (previous, next) {
      final photos = next.valueOrNull?.photos;
      if (photos == null) {
        return;
      }
      // 列表更新可能由 build 期间的 provider 重建触发，推迟到帧末再通知查看器。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _live.value = photos;
        }
      });
    });
    ref.listen(imDeletedAlbumsProvider, (previous, next) {
      final userId = ref.read(authProvider).userId;
      if (!_albumGone && next.contains('$userId/${album.id}')) {
        setState(() => _albumGone = true);
      }
    });
    if (_albumGone) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_gonePopped && (ModalRoute.of(context)?.isCurrent ?? false)) {
          _popGone();
        }
      });
    }
    final live = ref.watch(imAlbumsProvider).valueOrNull?.where((item) => item.id == album.id).firstOrNull;
    final currentAlbum = ref.watch(remoteAlbumProvider).albums.where((item) => item.id == album.id).firstOrNull;
    final canAdd = ref.watch(imAlbumCanAddProvider(album.id)).valueOrNull ?? false;
    final readOnly = ref.watch(readonlyModeProvider);
    return ImAlbumDetailPage(
      album: live ?? album,
      photos: data.photos,
      loading: async.isLoading && !async.hasValue,
      loadingMore: data.loadingMore,
      loadFailed: data.loadFailed,
      onRetry: () => unawaited(ref.read(imAlbumPhotosProvider(album.id).notifier).retry()),
      onLoadMore: () => unawaited(ref.read(imAlbumPhotosProvider(album.id).notifier).loadMore()),
      onAddPhotos: canAdd && !readOnly ? () => unawaited(_addPhotos(context, ref)) : null,
      onOpenOptions: currentAlbum == null ? null : () => unawaited(_openOptions(context, ref, currentAlbum)),
      onOpenPhotos: (photos, index) {
        _live.value = photos;
        unawaited(
          openImViewer(
            context,
            photos,
            index,
            live: _live,
            album: currentAlbum,
            onDelete: (_) => _refreshAlbum(),
            onFullActionsClosed: _refreshAlbum,
          ),
        );
      },
    );
  }

  Future<void> _openOptions(BuildContext context, WidgetRef ref, RemoteAlbum current) async {
    final deleted = await openIm<bool>(context, ImAlbumOptionsPage(album: current));
    if (!context.mounted) {
      return;
    }
    // 选项页可能在请求返回前被「相册动态」盖住；此时靠全局标记在路由回来时补一次退出。
    final userId = ref.read(authProvider).userId;
    final gone = deleted == true || ref.read(imDeletedAlbumsProvider).contains('$userId/${current.id}');
    if (gone) {
      _popGone();
    }
  }

  /// 删除 / 退出的结果可能晚于选项路由返回；只关闭一次详情，避免把下面的页面也弹掉。
  void _popGone() {
    if (_gonePopped || !mounted) {
      return;
    }
    _gonePopped = true;
    ref.read(imDeletedAlbumsProvider.notifier).clear(ref.read(authProvider).userId, album.id);
    Navigator.of(context).maybePop();
  }

  Future<void> _addPhotos(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(remoteAlbumProvider.notifier);
    final loaded = ref.read(imAlbumPhotosProvider(album.id)).valueOrNull?.photos ?? const <ImPhotoRef>[];
    List<BaseAsset> members;
    try {
      // 选择器需要完整成员集合；只锁已加载的 90 张会让后面的照片被重复加入。
      members = await notifier.getAssets(album.id);
    } catch (_) {
      members = loaded.map((photo) => photo.asset).whereType<BaseAsset>().toList(growable: false);
    }
    if (!context.mounted) {
      return;
    }
    final selected = await context.pushRoute<Set<BaseAsset>>(
      AssetSelectionTimelineRoute(lockedSelectionAssets: members.toSet()),
    );
    if (selected == null || selected.isEmpty || !context.mounted) {
      return;
    }
    // 选择期间相册可能被降权；先复查角色，避免本地照片先上传、再关联失败。
    try {
      final userId = ref.read(currentUserProvider)?.id;
      final role = userId == null ? null : await ref.read(remoteAlbumServiceProvider).getUserRole(album.id, userId);
      if (!context.mounted) {
        return;
      }
      if (role != AlbumUserRole.owner && role != AlbumUserRole.editor) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ImStrings.of(context)('common.failed'))));
        return;
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ImStrings.of(context)('common.failed'))));
      }
      return;
    }
    final int added;
    try {
      // 上游对本地照片先上传再关联；单张失败会记入 pending 状态并只返回成功数。
      added = await notifier.addAssetsToAlbum(album.id, selected);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ImStrings.of(context)('common.failed'))));
      }
      return;
    }
    if (!context.mounted) {
      return;
    }
    if (added < selected.length) {
      final strings = ImStrings.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings('albums.addPartial', args: {'added': added, 'total': selected.length}))),
      );
    }
    ref.invalidate(imAlbumPhotosProvider(album.id));
    ref.invalidate(imAlbumsProvider);
  }
}

class ImemoryPeoplePage extends ConsumerWidget {
  const ImemoryPeoplePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(imPeopleProvider);
    return ImPeoplePage(
      people: async.valueOrNull ?? const [],
      loading: async.isLoading && !async.hasValue,
      onOpenPerson: (person) => unawaited(openIm(context, ImemoryPersonPage(person: person))),
    );
  }
}

class ImemoryPersonPage extends ConsumerWidget {
  const ImemoryPersonPage({super.key, required this.person});

  final ImPersonRef person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(imPersonPhotosProvider(person.id));
    final data = async.valueOrNull ?? const ImAlbumPhotosData.empty();
    return ImPersonDetailPage(
      person: person,
      photos: data.photos,
      total: data.total,
      loading: async.isLoading && !async.hasValue,
      loadingMore: data.loadingMore,
      loadFailed: data.loadFailed,
      onRetry: () => unawaited(ref.read(imPersonPhotosProvider(person.id).notifier).retry()),
      onLoadMore: () => unawaited(ref.read(imPersonPhotosProvider(person.id).notifier).loadMore()),
      onOpenPhotos: (photos, index) => unawaited(
        openImViewer(
          context,
          photos,
          index,
          includeArchive: false,
          onDelete: (_) {
            ref.invalidate(imPersonPhotosProvider(person.id));
            ref.invalidate(imPeopleProvider);
          },
          onFullActionsClosed: () {
            // 上游完整查看器里也可能删除照片；返回时重新取人物照片与封面。
            ref.invalidate(imPersonPhotosProvider(person.id));
            ref.invalidate(imPeopleProvider);
          },
        ),
      ),
    );
  }
}
