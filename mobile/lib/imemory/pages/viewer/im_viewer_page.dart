import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/domain/models/album/album.model.dart';
import 'package:immich_mobile/domain/models/asset/base_asset.model.dart';
import 'package:immich_mobile/domain/models/events.model.dart';
import 'package:immich_mobile/domain/services/timeline.service.dart';
import 'package:immich_mobile/domain/utils/event_stream.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_format.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/providers/im_providers.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_photo.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/presentation/widgets/asset_viewer/asset_viewer.page.dart';
import 'package:immich_mobile/presentation/widgets/asset_viewer/video_viewer.widget.dart';
import 'package:immich_mobile/providers/asset_viewer/is_motion_video_playing.provider.dart';
import 'package:immich_mobile/providers/infrastructure/asset.provider.dart';
import 'package:immich_mobile/providers/infrastructure/db.provider.dart';
import 'package:immich_mobile/providers/infrastructure/readonly_mode.provider.dart';
import 'package:immich_mobile/providers/infrastructure/settings.provider.dart';
import 'package:immich_mobile/providers/infrastructure/timeline.provider.dart';
import 'package:immich_mobile/providers/server_info.provider.dart';
import 'package:immich_mobile/providers/user.provider.dart';
import 'package:immich_mobile/repositories/asset_media.repository.dart';
import 'package:immich_mobile/widgets/asset_viewer/video_controls.dart';

/// 生产环境的查看器入口：先跟随本地可见性撤下被锁定 / 删除的照片，
/// 再把可见列表交给 [ImViewerPage]。首页、时光流、相册、人物、搜索都从这里打开。
class ImLiveViewer extends ConsumerStatefulWidget {
  const ImLiveViewer({
    super.key,
    required this.photos,
    this.initialIndex = 0,
    this.livePhotos,
    this.onClose,
    this.onDelete,
    this.onFullActionsClosed,
    this.album,
    this.missingIsHidden = true,
    this.includeArchive = true,
  });

  final List<ImPhotoRef> photos;
  final int initialIndex;
  final ValueListenable<List<ImPhotoRef>>? livePhotos;
  final VoidCallback? onClose;
  final ValueChanged<ImPhotoRef>? onDelete;
  final VoidCallback? onFullActionsClosed;

  /// 从相册打开时传给上游完整查看器，让「移出相册」等操作知道当前相册。
  final RemoteAlbum? album;

  /// 跟随入口的查询范围：搜索保留「服务端刚返回、本机还没同步」的照片；
  /// 普通搜索只看时间线，收藏墙才允许归档照片。
  final bool missingIsHidden;
  final bool includeArchive;

  @override
  ConsumerState<ImLiveViewer> createState() => _ImLiveViewerState();
}

class _ImLiveViewerState extends ConsumerState<ImLiveViewer> {
  /// 已经画过一次查看器。之后列表变空要交给 ImViewerPage 的关闭逻辑
  /// （它会先收掉「更多」菜单 / 删除确认框），只有首帧就为空才直接关闭路由。
  var _rendered = false;

  @override
  Widget build(BuildContext context) {
    final live = widget.livePhotos;
    if (live == null) {
      return _buildFor(context);
    }
    return ValueListenableBuilder<List<ImPhotoRef>>(
      valueListenable: live,
      builder: (context, _, _) => _buildFor(context),
    );
  }

  Widget _buildFor(BuildContext context) {
    final opened = widget.photos;
    // 核验的 ID 固定在打开时的列表上：实时列表增长 / 缩短不应换 provider key，
    // 否则等待期间占位会销毁查看器，把用户滑到的照片、缩放和播放状态一起丢掉。
    final remoteIds = <String>{
      for (final photo in opened)
        if (photo.remoteId != null) photo.remoteId!,
    }.toList(growable: false);
    final localIds = <String>{
      for (final photo in opened)
        if (photo.remoteId == null) photo.id,
    }.toList(growable: false);
    final remoteKey = (
      ids: remoteIds.join('\u0000'),
      missingIsHidden: widget.missingIsHidden,
      includeArchive: widget.includeArchive,
    );
    final localKey = localIds.join('\u0000');
    final remoteAsync = remoteIds.isEmpty
        ? const AsyncData<Set<String>>(<String>{})
        : ref.watch(imHiddenAssetIdsProvider(remoteKey));
    final localAsync = localIds.isEmpty
        ? const AsyncData<Set<String>>(<String>{})
        : ref.watch(imHiddenLocalAssetIdsProvider(localKey));
    void retry() {
      if (remoteIds.isNotEmpty) {
        ref.invalidate(imHiddenAssetIdsProvider(remoteKey));
      }
      if (localIds.isNotEmpty) {
        ref.invalidate(imHiddenLocalAssetIdsProvider(localKey));
      }
    }

    // Riverpod 2 会在 AsyncError 里保留上一次成功值：先判错误，
    // 否则「核验成功过一次、随后查询失败」仍会继续展示上次放行的旧照片。
    if (remoteAsync.hasError || localAsync.hasError) {
      // 原来画过的查看器已被失败占位替换；重试若发现全部不可见，仍应走关闭逻辑。
      _rendered = false;
      return _ViewerGuard(failed: true, onRetry: retry);
    }
    final hiddenRemote = remoteAsync.valueOrNull;
    final hiddenLocal = localAsync.valueOrNull;
    if (hiddenRemote == null || hiddenLocal == null) {
      return _ViewerGuard(failed: false, onRetry: retry);
    }
    final base = widget.livePhotos?.value ?? opened;
    final openedRemote = remoteIds.toSet();
    final openedLocal = localIds.toSet();
    final extraRemote = <String>{
      for (final photo in base)
        if (photo.remoteId != null && !openedRemote.contains(photo.remoteId)) photo.remoteId!,
    };
    final extraLocal = <String>{
      for (final photo in base)
        if (photo.remoteId == null && !openedLocal.contains(photo.id)) photo.id,
    };
    // 打开后才补进来的照片不在固定订阅里：按补入的 ID 再开一组核验订阅，
    // 结果回来前先不渲染；它不会替换下方查看器，当前照片与缩放状态都保留。
    final extraRemoteAsync = extraRemote.isEmpty
        ? const AsyncData<Set<String>>(<String>{})
        : ref.watch(
            imHiddenAssetIdsProvider((
              ids: extraRemote.join('\u0000'),
              missingIsHidden: widget.missingIsHidden,
              includeArchive: widget.includeArchive,
            )),
          );
    final extraLocalAsync = extraLocal.isEmpty
        ? const AsyncData<Set<String>>(<String>{})
        : ref.watch(imHiddenLocalAssetIdsProvider(extraLocal.join('\u0000')));
    // 核验失败时宁可藏起新增照片，也不把未确认的内容放出来。
    final extraHiddenRemote = extraRemoteAsync.hasError ? extraRemote : extraRemoteAsync.valueOrNull;
    final extraHiddenLocal = extraLocalAsync.hasError ? extraLocal : extraLocalAsync.valueOrNull;
    final visible = base
        .where((photo) {
          if (photo.remoteId case final remoteId?) {
            if (openedRemote.contains(remoteId)) {
              return !hiddenRemote.contains(remoteId);
            }
            return extraHiddenRemote != null && !extraHiddenRemote.contains(remoteId);
          }
          if (openedLocal.contains(photo.id)) {
            return !hiddenLocal.contains(photo.id);
          }
          return extraHiddenLocal != null && !extraHiddenLocal.contains(photo.id);
        })
        .toList(growable: false);
    if (visible.isEmpty && !_rendered) {
      return _ViewerCloseOnEmpty(onClose: widget.onClose);
    }
    _rendered = _rendered || visible.isNotEmpty;
    // 首帧可能先拿到过滤后的列表；按打开时的照片 ID 重新定位，避免索引整体前移。
    final targetId = opened.isEmpty ? null : opened[widget.initialIndex.clamp(0, opened.length - 1)].id;
    final targetIndex = targetId == null ? 0 : visible.indexWhere((photo) => photo.id == targetId);
    return ImViewerPage(
      photos: visible,
      initialIndex: targetIndex < 0 ? 0 : targetIndex,
      onClose: widget.onClose,
      onDelete: widget.onDelete,
      onFullActionsClosed: widget.onFullActionsClosed,
      album: widget.album,
    );
  }
}

/// 第一帧核验后一张都不剩：直接弹掉查看器路由，别留下只有深色背景的空白页。
class _ViewerCloseOnEmpty extends StatefulWidget {
  const _ViewerCloseOnEmpty({this.onClose});

  final VoidCallback? onClose;

  @override
  State<_ViewerCloseOnEmpty> createState() => _ViewerCloseOnEmptyState();
}

class _ViewerCloseOnEmptyState extends State<_ViewerCloseOnEmpty> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (widget.onClose != null) {
        widget.onClose!();
      } else {
        Navigator.of(context).maybePop();
      }
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// 可见性核验完成前的深色占位；读取失败时提供重试。
class _ViewerGuard extends StatelessWidget {
  const _ViewerGuard({required this.failed, this.onRetry});

  final bool failed;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return Scaffold(
      backgroundColor: colors.viewer,
      body: Center(
        child: failed
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ImIcon(ImGlyph.refresh, size: 28, color: Color(0xCCFFF9EE)),
                  const SizedBox(height: ImSpace.lg),
                  Text(
                    strings('common.failed'),
                    textAlign: TextAlign.center,
                    style: ImType.bodySmall.copyWith(color: const Color(0xCCFFF9EE)),
                  ),
                  if (onRetry != null) ...[
                    const SizedBox(height: ImSpace.md),
                    TextButton(
                      onPressed: onRetry,
                      child: Text(strings('common.retry'), style: const TextStyle(color: Color(0xFFFFF9EE))),
                    ),
                  ],
                ],
              )
            : const ImSpinner(size: 20),
      ),
    );
  }
}

/// 照片查看器：整屏只有照片，信息收在底部一张可拉起的纸里。
class ImViewerPage extends ConsumerStatefulWidget {
  const ImViewerPage({
    super.key,
    required this.photos,
    this.initialIndex = 0,
    this.livePhotos,
    this.onClose,
    this.onDelete,
    this.onFullActionsClosed,
    this.album,
  });

  final List<ImPhotoRef> photos;
  final int initialIndex;

  /// 搜索结果会随本地可见性变化（删除 / 锁定文件夹）。传入实时列表后，
  /// 查看器会跟着更新，而不是继续横滑到已经不可见的照片。
  final ValueListenable<List<ImPhotoRef>>? livePhotos;
  final VoidCallback? onClose;
  final ValueChanged<ImPhotoRef>? onDelete;

  /// 上游完整查看器返回时通知来源页（相册成员可能已被移除）。
  final VoidCallback? onFullActionsClosed;

  /// 相册上下文：只用于上游完整查看器的相册操作，不参与新界面渲染。
  final RemoteAlbum? album;

  @override
  ConsumerState<ImViewerPage> createState() => _ImViewerPageState();
}

class _ImViewerPageState extends ConsumerState<ImViewerPage> with SingleTickerProviderStateMixin {
  late final PageController _controller;
  late List<ImPhotoRef> _photos;
  late int _index;
  late final Set<String> _favorites;
  var _expanded = false;
  var _currentId = '';
  var _closing = false;
  String? _motionPlayingId;
  late final IsPlayingMotionVideo _motion;
  StreamController<int>? _fullCounts;
  Route<void>? _fullRoute;
  NavigatorState? _fullNavigator;

  /// 已经删掉本机副本的照片（按远端 ID）。远端删除失败后重试时不再重复删本机。
  final Set<String> _localDeleted = {};
  var _upstreamOpen = false;
  var _closed = false;
  var _sharing = false;

  ImPhotoRef get _photo => _photos[_index];

  @override
  void initState() {
    super.initState();
    _motion = ref.read(isPlayingMotionVideoProvider.notifier);
    // 上一次查看器异常退出时可能把播放状态留在了 true。
    _motion.playing = false;
    _photos = widget.livePhotos?.value ?? widget.photos;
    _index = _photos.isEmpty ? 0 : widget.initialIndex.clamp(0, _photos.length - 1);
    _controller = PageController(initialPage: _index);
    _favorites = {
      for (final photo in _photos)
        if (photo.isFavorite) photo.id,
    };
    _currentId = _photos.isEmpty ? '' : _photos[_index].id;
    widget.livePhotos?.addListener(_onLivePhotosChanged);
  }

  @override
  void deactivate() {
    // 播放中退出：先清本地标记，再把 provider 复位推迟到当前生命周期帧之后，
    // 避免在 element 卸载期间同步写入触发 Riverpod 断言、或让监听回调 setState。
    final wasPlaying = _motionPlayingId != null;
    _motionPlayingId = null;
    if (wasPlaying) {
      scheduleMicrotask(() => _motion.playing = false);
    }
    super.deactivate();
  }

  @override
  void dispose() {
    widget.livePhotos?.removeListener(_onLivePhotosChanged);
    // 上层还停着完整查看器时，按路由身份撤下；不再发零计数，避免它自己再弹一层。
    _dismissFullActions();
    unawaited(_fullCounts?.close());
    _controller.dispose();
    super.dispose();
  }

  /// 按路由身份撤下完整查看器，连同它上方的幻灯片 / 确认框。
  /// 只发零计数不够：上游收到后只 maybePop 一层，弹层会先被退掉。
  void _dismissFullActions() {
    final route = _fullRoute;
    final navigator = _fullNavigator;
    _fullRoute = null;
    _fullNavigator = null;
    if (route == null || navigator == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!navigator.mounted || !route.isActive) {
        return;
      }
      navigator.popUntil((current) => current == route);
      navigator.removeRoute(route);
    });
  }

  /// 先清本地标记，`isPlayingMotionVideoProvider` 的监听回调就不会再 setState。
  /// 写入推迟一帧：列表监听可能发生在 build 期间。
  void _stopMotion() {
    if (_motionPlayingId == null) {
      return;
    }
    _motionPlayingId = null;
    scheduleMicrotask(() => _motion.playing = false);
  }

  @override
  void didUpdateWidget(covariant ImViewerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 生产入口都包在 ImLiveViewer 里：本地可见性变化后，父级会传一份更短的列表进来。
    if (!identical(oldWidget.photos, widget.photos)) {
      _syncPhotos(widget.photos);
    }
  }

  void _onLivePhotosChanged() {
    if (!mounted) {
      return;
    }
    _syncPhotos(widget.livePhotos?.value ?? const <ImPhotoRef>[]);
  }

  /// 列表变短或当前照片被隐藏时：尽量停在同一张照片上，
  /// 找不到就落到同位置的相邻照片；全部被隐藏则直接关闭查看器。
  void _syncPhotos(List<ImPhotoRef> live) {
    if (live.isEmpty) {
      _closeAfterClearing();
      return;
    }
    final kept = live.indexWhere((photo) => photo.id == _currentId);
    final index = kept >= 0 ? kept : _index.clamp(0, live.length - 1);
    setState(() {
      _photos = live;
      _index = index;
      _currentId = live[index].id;
      _favorites.removeWhere((id) => !live.any((photo) => photo.id == id));
      if (_motionPlayingId != null && _motionPlayingId != live[index].id) {
        _motionPlayingId = null;
        scheduleMicrotask(() => _motion.playing = false);
      }
    });
    if (_controller.hasClients && _controller.page?.round() != _index) {
      _controller.jumpToPage(_index);
    }
    final counts = _fullCounts;
    if (counts != null && !counts.isClosed) {
      counts.add(_photos.length);
    }
  }

  void _close() {
    if (_closed) {
      return;
    }
    _closed = true;
    _stopMotion();
    if (widget.onClose != null) {
      widget.onClose!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  /// 最后一张照片被隐藏时先清空画面，再连同查看器上方的弹层一起关闭。
  /// 只调 maybePop 会先关掉「更多」菜单或删除确认框，下面的查看器还留着旧照片。
  /// 退栈必须放到帧末：这一步可能由列表监听在 build 期间触发。
  void _closeAfterClearing() {
    if (_closing || _closed) {
      return;
    }
    _closing = true;
    _stopMotion();
    _dismissFullActions();
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    setState(() => _photos = const []);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (route != null && route.isActive) {
        navigator.popUntil((current) => current == route);
      }
      _close();
    });
  }

  void _toggleFavorite() {
    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      if (!_favorites.remove(_photo.id)) {
        _favorites.add(_photo.id);
      }
    });
  }

  void _toggleMotion() {
    unawaited(HapticFeedback.selectionClick());
    final playing = _motionPlayingId != _photo.id;
    setState(() {
      _motionPlayingId = playing ? _photo.id : null;
    });
    _motion.playing = playing;
  }

  Future<void> _confirmDelete() async {
    if (ref.read(readonlyModeProvider)) {
      return;
    }
    // 弹框期间照片可能被另一端锁定 / 删除，查看器会切到相邻一张；
    // 目标必须在弹框前固定，确认时若已撤下就什么都不做。
    final target = _photo;
    final asset = target.asset;
    final strings = ImStrings.of(context);
    final userId = ref.read(currentUserProvider)?.id;
    // 搜索 / 人物返回的 RemoteAsset 可能没带 localId；删除前按远端 ID 重读一次，
    // 否则同一张照片从这些入口删除时只会删服务器副本，设备上的原件还在。
    var localId = asset is RemoteAsset ? asset.localId : null;
    if (asset is RemoteAsset && localId == null) {
      try {
        localId = (await ref.read(driftProvider).remoteAssetRepository.watch(asset.id).first)?.localId;
      } catch (error, stack) {
        debugPrint('imemory: local copy lookup failed: $error $stack');
      }
      if (!mounted) {
        return;
      }
    }
    // 共享相册里别人上传的照片只能从本设备移除，远端副本属于所有者。
    final owned = asset is RemoteAsset && asset.ownerId == userId;
    if (asset is RemoteAsset && !owned && localId == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(strings('viewer.deleteNoPermission'))));
      return;
    }
    final remoteDelete = owned && !asset.isLocked;
    final trashEnabled = ref.read(serverInfoProvider).serverFeatures.trash;
    final willTrash = remoteDelete && trashEnabled && !asset.isTrashed;
    final localOnly = asset is LocalAsset || !remoteDelete;
    final body = asset is LocalAsset
        // 还没备份过的照片只有本机这一份；不能说「服务器上的副本不受影响」。
        ? 'viewer.deleteDeviceOnlyBody'
        : localOnly
        ? 'viewer.deleteLocalBody'
        : willTrash
        ? 'viewer.deleteBody'
        : 'viewer.deletePermanentBody';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings('viewer.delete')),
        content: Text(strings(body)),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(strings('settings.cancel'))),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(strings('viewer.delete'))),
        ],
      ),
    );
    if (confirmed != true || !mounted || !_photos.any((photo) => photo.id == target.id)) {
      return;
    }
    try {
      if (asset != null) {
        final service = ref.read(assetServiceProvider);
        if (asset is RemoteAsset) {
          // 先删本机副本：系统「最近删除」确认框被取消时返回 0，
          // 此时绝不能已经动过服务器上的原图。
          if (localId != null && !_localDeleted.contains(asset.id)) {
            final removed = await service.deleteLocal([localId]);
            if (removed == 0) {
              return;
            }
            _localDeleted.add(asset.id);
          }
          if (remoteDelete) {
            try {
              if (willTrash) {
                await service.trash([asset.id]);
              } else {
                await service.delete([asset.id]);
              }
            } catch (error, stack) {
              // 本机副本已经删掉，远端失败时保留查看器，重试会跳过本机那一步。
              debugPrint('imemory: remote delete failed: $error $stack');
              if (mounted) {
                final removedLocal = localId != null && _localDeleted.contains(asset.id);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ImStrings.of(context)(removedLocal ? 'viewer.deleteRemoteFailed' : 'viewer.deleteFailed'),
                    ),
                  ),
                );
              }
              return;
            }
          }
          _localDeleted.remove(asset.id);
        } else if (asset is LocalAsset) {
          final removed = await service.deleteLocal([asset.id]);
          if (removed == 0) {
            return;
          }
        }
      }
      // 删除后让时光流 / 相册等来源页重新读取，而不是停在打开查看器时的旧列表。
      EventStream.shared.emit(const TimelineReloadEvent());
      widget.onDelete?.call(target);
      if (mounted) {
        _close();
      }
    } catch (error, stack) {
      debugPrint('imemory: delete failed: $error $stack');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ImStrings.of(context)('common.failed'))));
      }
    }
  }

  Future<void> _share() async {
    if (ref.read(readonlyModeProvider) || _sharing) {
      return;
    }
    final asset = _photo.asset;
    if (asset == null) {
      return;
    }
    _sharing = true;
    try {
      final count = await ref
          .read(assetMediaRepositoryProvider)
          .shareAssets([asset], context, fileType: ref.read(appConfigProvider).share.fileType);
      if (count == 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ImStrings.of(context)('common.failed'))));
      }
    } catch (error, stack) {
      debugPrint('imemory: share failed: $error $stack');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ImStrings.of(context)('common.failed'))));
      }
    } finally {
      _sharing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    // 实况动态部分自然播放结束时，上游会把 provider 复位；按钮也要跟着回到「播放」。
    ref.listen<bool>(isPlayingMotionVideoProvider, (previous, next) {
      if (!next && _motionPlayingId != null) {
        setState(() => _motionPlayingId = null);
      }
    });
    if (_photos.isEmpty) {
      return const SizedBox.shrink();
    }

    return Scaffold(
      backgroundColor: colors.viewer,
      body: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: _photos.length,
            onPageChanged: (index) => setState(() {
              _index = index;
              _currentId = _photos[index].id;
              _expanded = false;
              if (_motionPlayingId != null) {
                _motionPlayingId = null;
                scheduleMicrotask(() => _motion.playing = false);
              }
            }),
            itemBuilder: (context, index) {
              final photo = _photos[index];
              final image = ImFullPhoto(photo: photo);
              final sheet = _sheetHeightFor(context, photo.isVideo);
              final playingMotion = !_upstreamOpen && photo.isMotionPhoto && _motionPlayingId == photo.id;
              return Stack(
                key: ValueKey('im-view-${photo.id}'),
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: EdgeInsets.only(bottom: sheet),
                    child: InteractiveViewer(
                      minScale: 1,
                      maxScale: 4,
                      child: Center(
                        // 实时列表变短时，同一位置可能换成另一段视频；key 让播放器重建，
                        // 否则 Flutter 会复用旧播放器状态，画面还停在被隐藏的上一段。
                        child: (photo.isVideo || playingMotion) && photo.asset != null && !_upstreamOpen
                            ? NativeVideoViewer(
                                key: ValueKey('im-video-${photo.id}'),
                                asset: photo.asset!,
                                image: image,
                                isCurrent: index == _index,
                              )
                            : image,
                      ),
                    ),
                  ),
                  // 实况照片默认显示静态帧，点按钮才播放动态部分（与官方 App 的长按播放对应）。
                  if (playingMotion && photo.asset != null && index == _index)
                    Positioned(
                      right: ImSpace.lg,
                      bottom: sheet + 16,
                      child: ImCircleButton(
                        icon: const ImIcon(ImGlyph.pause, size: 18),
                        onTap: _toggleMotion,
                        background: const Color(0x6617140F),
                        foreground: const Color(0xFFFFF9EE),
                        border: false,
                        semanticLabel: strings('viewer.motionStop'),
                      ),
                    )
                  else if (photo.isMotionPhoto && photo.asset != null && index == _index)
                    Positioned(
                      right: ImSpace.lg,
                      bottom: sheet + 16,
                      child: ImCircleButton(
                        icon: const ImIcon(ImGlyph.play, size: 18),
                        onTap: _toggleMotion,
                        background: const Color(0x6617140F),
                        foreground: const Color(0xFFFFF9EE),
                        border: false,
                        semanticLabel: strings('viewer.motionPlay'),
                      ),
                    ),
                  // 控制条放在缩放子树之外、纸卡上方：不会被双指放大带走，也不与顶部返回键重叠。
                  if (photo.isVideo && photo.asset != null && index == _index && _hasRoomForControls(context))
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: sheet + 8,
                      child: SizedBox(
                        height: 112,
                        child: VideoControls(key: ValueKey('im-video-controls-${photo.id}'), videoPlayerName: photo.id),
                      ),
                    ),
                ],
              );
            },
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(ImSpace.lg, ImSpace.sm, ImSpace.lg, 0),
                child: Row(
                  children: [
                    ImCircleButton(
                      icon: const ImIcon(ImGlyph.chevronLeft, size: 20),
                      onTap: _close,
                      background: const Color(0x6617140F),
                      foreground: const Color(0xFFFFF9EE),
                      border: false,
                      semanticLabel: strings('common.back'),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0x6617140F),
                        borderRadius: BorderRadius.circular(ImRadius.pill),
                      ),
                      child: Text(
                        strings('viewer.of', args: {'i': _index + 1, 'n': _photos.length}),
                        style: ImType.caption.copyWith(
                          color: const Color(0xCCFFF9EE),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: ImSpace.sm),
                    ImCircleButton(
                      icon: const ImIcon(ImGlyph.more, size: 20),
                      onTap: () => unawaited(_showMore(context)),
                      background: const Color(0x6617140F),
                      foreground: const Color(0xFFFFF9EE),
                      border: false,
                      semanticLabel: strings('viewer.info'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _ViewerSheet(
              photo: _photo,
              height: _sheetHeightFor(context, _photo.isVideo),
              expanded: _expanded,
              favorite: _favorites.contains(_photo.id),
              onToggleExpand: () => setState(() => _expanded = !_expanded),
              onFavorite: _toggleFavorite,
              onShare: () => unawaited(_share()),
              onDelete: _confirmDelete,
              readOnly: ref.watch(readonlyModeProvider),
            ),
          ),
        ],
      ),
    );
  }

  /// 视频时给控制条和顶部返回键留出空间；横屏展开纸卡也不能把控制条顶到屏幕外。
  /// 极矮的分屏窗口下空间可能算成负数，这里夹到 0：负的 padding / height 会直接触发布局断言。
  double _sheetHeightFor(BuildContext context, bool video) {
    final base = (_expanded ? _expandedHeight(context) : _sheetHeight(context)).clamp(0.0, double.infinity);
    if (!video) {
      return base;
    }
    final media = MediaQuery.of(context);
    final max = math.max(0.0, media.size.height - media.padding.top - 64 - 112 - 12);
    return math.min(base, max);
  }

  /// 窗口矮到放不下「顶部按钮 + 控制条」时先收起控制条，避免两者重叠。
  bool _hasRoomForControls(BuildContext context) {
    final media = MediaQuery.of(context);
    return media.size.height - media.padding.top >= 64 + 112 + 12;
  }

  /// 打开上游的完整查看器：编辑、幻灯片、投屏、下载等操作都在那里，
  /// 新界面不重新实现这些工具，但必须能从照片上到达。
  Future<void> _openFullActions() async {
    // 只读账号也能看照片信息，但上游完整查看器允许改描述、编辑，属于写操作。
    if (ref.read(readonlyModeProvider) || _upstreamOpen) {
      return;
    }
    final assets = [
      for (final photo in _photos)
        if (photo.asset != null) photo.asset!,
    ];
    if (assets.isEmpty) {
      return;
    }
    final current = _photo.asset;
    final found = current == null ? -1 : assets.indexWhere((asset) => asset.id == current.id);
    _stopMotion();

    unawaited(_fullCounts?.close());
    // 由查看器持有：返回时在 finally 里关闭，页面被撤下时在 dispose 里关闭。
    final counts = StreamController<int>.broadcast();
    _fullCounts = counts;
    final service = ref
        .read(timelineFactoryProvider)
        .fromAssetStream(
          () => [
            for (final photo in _photos)
              if (photo.asset != null) photo.asset!,
          ],
          counts.stream,
          TimelineOrigin.remoteAssets,
        );
    // 大相册深处打开时，新服务的首批缓冲从 0 开始；先把目标段读进来，避免首张一直转圈。
    try {
      await service.loadAssets(found < 0 ? 0 : found, 128);
    } catch (_) {
      // 预读取失败让上游查看器自己再取一次。
    }
    if (!mounted) {
      return;
    }
    if (current != null) {
      AssetViewer.setAsset(ref, current);
    }
    setState(() => _upstreamOpen = true);
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) =>
          AssetViewerPage(initialIndex: found < 0 ? 0 : found, timelineService: service, currentAlbum: widget.album),
    );
    _fullRoute = route;
    _fullNavigator = navigator;
    try {
      await navigator.push(route);
      // push 在退场动画开始时就返回；等路由真正结束（或超时）再恢复下层画面、
      // 释放服务，避免退场中的上游查看器读到已被清空的 buffer。
      try {
        await route.completed.timeout(const Duration(seconds: 1));
      } catch (_) {
        // removeRoute 撤下的路由不保证 completed 会完成。
      }
    } finally {
      if (identical(_fullRoute, route)) {
        _fullRoute = null;
        _fullNavigator = null;
      }
      if (mounted) {
        setState(() => _upstreamOpen = false);
        // 上游查看器里可能改过相册成员（移出相册）；返回后让来源页重新读取。
        widget.onFullActionsClosed?.call();
      }
      // 返回后没有人再听这个流；否则每次打开都会多留一份 TimelineService 和它的订阅。
      if (identical(_fullCounts, counts)) {
        _fullCounts = null;
        unawaited(counts.close());
        unawaited(service.dispose());
      }
    }
  }

  Future<void> _showMore(BuildContext context) async {
    final strings = ImStrings.of(context);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!ref.read(readonlyModeProvider))
              ListTile(
                leading: const ImIcon(ImGlyph.edit, size: 20),
                title: Text(strings('viewer.fullActions')),
                onTap: () {
                  Navigator.of(context).pop();
                  unawaited(_openFullActions());
                },
              ),
            ListTile(
              leading: const ImIcon(ImGlyph.info, size: 20),
              title: Text(strings('viewer.info')),
              onTap: () {
                Navigator.of(context).pop();
                setState(() => _expanded = true);
              },
            ),
            if (!ref.read(readonlyModeProvider))
              ListTile(
                leading: const ImIcon(ImGlyph.trash, size: 20),
                title: Text(strings('viewer.delete')),
                onTap: () {
                  Navigator.of(context).pop();
                  unawaited(_confirmDelete());
                },
              ),
            const SizedBox(height: ImSpace.sm),
          ],
        ),
      ),
    );
  }
}

class _ViewerSheet extends StatelessWidget {
  const _ViewerSheet({
    required this.photo,
    required this.height,
    required this.expanded,
    required this.favorite,
    required this.onToggleExpand,
    required this.onFavorite,
    required this.onShare,
    required this.onDelete,
    this.readOnly = false,
  });

  final ImPhotoRef photo;
  final double height;
  final bool expanded;
  final bool favorite;
  final VoidCallback onToggleExpand;
  final VoidCallback onFavorite;
  final VoidCallback onShare;
  final VoidCallback onDelete;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return GestureDetector(
      onTap: onToggleExpand,
      onVerticalDragEnd: (details) {
        if (details.primaryVelocity == null) {
          return;
        }
        if (details.primaryVelocity! < -180 && !expanded) {
          onToggleExpand();
        } else if (details.primaryVelocity! > 180 && expanded) {
          onToggleExpand();
        }
      },
      child: AnimatedContainer(
        duration: ImMotion.base,
        curve: ImMotion.enter,
        height: height,
        clipBehavior: Clip.hardEdge,
        padding: const EdgeInsets.fromLTRB(ImSpace.xxl, ImSpace.sm, ImSpace.xxl, ImSpace.lg),
        decoration: BoxDecoration(
          color: colors.canvas,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(ImRadius.xxl)),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 30, offset: const Offset(0, -10)),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(color: colors.line, borderRadius: BorderRadius.circular(4)),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: ImSpace.lg),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  imRelativeDay(context, photo.createdAt, includeYear: true),
                                  style: ImType.title.copyWith(color: colors.ink, fontSize: 21),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${imTime(context, photo.createdAt)} · ${photo.isVideo ? strings('viewer.video') : strings('viewer.photo')}',
                                  style: ImType.caption.copyWith(color: colors.inkFaint),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '${photo.width ?? '—'} × ${photo.height ?? '—'}',
                            style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 10),
                          ),
                        ],
                      ),
                      const SizedBox(height: ImSpace.lg),
                      Row(
                        spacing: ImSpace.sm,
                        children: [
                          Expanded(
                            child: _ViewerAction(
                              icon: favorite ? ImGlyph.heartFilled : ImGlyph.heart,
                              label: favorite ? strings('viewer.favorited') : strings('viewer.favorite'),
                              active: favorite,
                              onTap: onFavorite,
                            ),
                          ),
                          if (!readOnly)
                            Expanded(
                              child: _ViewerAction(icon: ImGlyph.share, label: strings('viewer.share'), onTap: onShare),
                            ),
                          Expanded(
                            child: _ViewerAction(
                              icon: ImGlyph.info,
                              label: strings('viewer.info'),
                              active: expanded,
                              onTap: onToggleExpand,
                            ),
                          ),
                          if (!readOnly)
                            Expanded(
                              child: _ViewerAction(
                                icon: ImGlyph.trash,
                                label: strings('viewer.delete'),
                                danger: true,
                                onTap: onDelete,
                              ),
                            ),
                        ],
                      ),
                      if (expanded) ...[
                        const SizedBox(height: ImSpace.lg),
                        Divider(color: colors.line),
                        const SizedBox(height: ImSpace.md),
                        _DetailRow(
                          icon: ImGlyph.calendar,
                          label: strings('viewer.taken'),
                          value: imDateLine(context, photo.createdAt),
                        ),
                        _DetailRow(icon: ImGlyph.pin, label: strings('viewer.place'), value: '—'),
                        _DetailRow(
                          icon: ImGlyph.photo,
                          label: strings('viewer.camera'),
                          value: photo.isVideo ? strings('viewer.video') : '—',
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 底部纸卡的目标高度，同时保证在小屏 / 横屏 / 大字号下不会顶到状态栏。
double _viewerSheetHeight(BuildContext context, bool expanded) {
  final media = MediaQuery.of(context);
  final maxHeight = media.size.height - media.padding.top - 96;
  final target = expanded ? 334.0 : 214.0;
  return target < maxHeight ? target : maxHeight;
}

double _expandedHeight(BuildContext context) => _viewerSheetHeight(context, true);
double _sheetHeight(BuildContext context) => _viewerSheetHeight(context, false);

class _ViewerAction extends StatelessWidget {
  const _ViewerAction({required this.icon, required this.label, this.onTap, this.active = false, this.danger = false});

  final ImGlyph icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final color = danger
        ? colors.terracottaDeep
        : active
        ? colors.terracottaDeep
        : colors.inkSoft;
    return ImPress(
      onTap: onTap,
      borderRadius: ImRadius.brMd,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: active ? colors.terracottaWash : colors.surface.withValues(alpha: 0.85),
                shape: BoxShape.circle,
                border: Border.all(color: active ? Colors.transparent : colors.line.withValues(alpha: 0.8), width: 0.7),
              ),
              alignment: Alignment.center,
              child: ImIcon(icon, size: 17, color: color),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ImType.caption.copyWith(color: color, fontSize: 9.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.icon, required this.label, required this.value});

  final ImGlyph icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Padding(
      padding: const EdgeInsets.only(bottom: ImSpace.md),
      child: Row(
        children: [
          ImIcon(icon, size: 16, color: colors.inkFaint),
          const SizedBox(width: ImSpace.md),
          Text(label, style: ImType.caption.copyWith(color: colors.inkFaint)),
          const Spacer(),
          Text(value, style: ImType.bodySmall.copyWith(color: colors.inkSoft)),
        ],
      ),
    );
  }
}
