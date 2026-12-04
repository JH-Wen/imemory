import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:immich_mobile/imemory/design/im_format.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/pages/home/im_home_page.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_nav.dart';

/// 根导航要做的全部动作。页面本身不 import 路由，方便截图与复用。
@immutable
class ImShellActions {
  const ImShellActions({
    required this.openLibrary,
    required this.openSearch,
    required this.openAlbums,
    required this.openPeople,
    required this.openFavorites,
    required this.openFeatures,
    required this.openSettings,
    required this.openPhoto,
    required this.openMemory,
    required this.setUpBackup,
    this.albumCount,
    this.peopleCount,
  });

  final VoidCallback openLibrary;
  final VoidCallback openSearch;
  final VoidCallback openAlbums;
  final VoidCallback openPeople;
  final VoidCallback openFavorites;
  final VoidCallback openFeatures;
  final VoidCallback openSettings;
  final void Function(List<ImPhotoRef> photos, int index) openPhoto;
  final void Function(ImMemoryRef memory) openMemory;
  final VoidCallback? setUpBackup;
  final int? albumCount;
  final int? peopleCount;
}

/// 首页 + 可展开菜单。没有底部 Tab：整个 App 只有一个常驻入口——右下角的光圈。
class ImShellScreen extends StatefulWidget {
  const ImShellScreen({
    super.key,
    required this.data,
    required this.actions,
    this.loading = false,
    this.initialMenuOpen = false,
    this.readOnly = false,
  });

  final ImHomeData data;
  final ImShellActions actions;
  final bool loading;
  final bool initialMenuOpen;
  final bool readOnly;

  @override
  State<ImShellScreen> createState() => _ImShellScreenState();
}

class _ImShellScreenState extends State<ImShellScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _menu;

  /// 菜单面板的跟手拖动：记录按下时的进度与起点，松手按速度 / 位置决定开或关。
  double _dragStartValue = 0;
  double _dragDistance = 0;

  /// 从右边缘向左拖的暗路：只有从右边缘 30px 内开始才计数，避免和照片的倾斜手势打架。
  double? _edgeDownX;

  @override
  void initState() {
    super.initState();
    _menu = AnimationController(vsync: this, duration: const Duration(milliseconds: 420))
      ..addStatusListener((status) {
        if (status == AnimationStatus.dismissed) {
          setState(() {});
        }
      });
    if (widget.initialMenuOpen) {
      _menu.value = 1;
    }
  }

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  void _openMenu() {
    unawaited(HapticFeedback.mediumImpact());
    unawaited(_menu.forward());
    setState(() {});
  }

  void _closeMenu() {
    // 菜单里的焦点节点即将被卸载；先释放焦点，避免它留在已消失的控件上。
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(_menu.reverse());
    setState(() {});
  }

  void _select(VoidCallback action) {
    _closeMenu();
    WidgetsBinding.instance.addPostFrameCallback((_) => action());
  }

  void _onEdgeDown(PointerDownEvent event) {
    final width = MediaQuery.sizeOf(context).width;
    _edgeDownX = event.position.dx > width - 30 ? event.position.dx : null;
  }

  void _onEdgeMove(PointerMoveEvent event) {
    final start = _edgeDownX;
    if (start == null || _menu.value > 0.001) {
      return;
    }
    if (start - event.position.dx > 18) {
      _edgeDownX = null;
      _openMenu();
    }
  }

  void _onEdgeUp(PointerEvent event) {
    _edgeDownX = null;
  }

  void _onPanelDragStart(DragStartDetails details) {
    _menu.stop();
    _dragStartValue = _menu.value;
    _dragDistance = 0;
  }

  void _onPanelDragUpdate(DragUpdateDetails details) {
    final width = MediaQuery.sizeOf(context).width * 0.88;
    _dragDistance += details.primaryDelta ?? 0;
    _menu.value = (_dragStartValue - _dragDistance / width).clamp(0.0, 1.0);
  }

  void _onPanelDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    // 向右甩（关闭方向）或者已经被拖过半，就收起；否则弹回打开。
    if (velocity > 240 || (velocity > -180 && _menu.value < 0.62)) {
      _closeMenu();
    } else {
      _openMenu();
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ImStrings.of(context);

    final entries = <ImMenuEntry>[
      ImMenuEntry(
        icon: ImGlyph.albums,
        label: strings('menu.albums'),
        caption: strings('albums.subtitle'),
        count: widget.actions.albumCount,
        onTap: () => _select(widget.actions.openAlbums),
      ),
      if (!widget.readOnly)
        ImMenuEntry(
          icon: ImGlyph.photo,
          label: strings('menu.library'),
          caption: strings('menu.libraryCaption'),
          onTap: () => _select(widget.actions.openLibrary),
        ),
      ImMenuEntry(
        icon: ImGlyph.faces,
        label: strings('menu.people'),
        caption: strings('people.subtitle'),
        count: widget.actions.peopleCount,
        onTap: () => _select(widget.actions.openPeople),
      ),
      ImMenuEntry(
        icon: ImGlyph.lens,
        label: strings('menu.search'),
        caption: strings('search.hint'),
        onTap: () => _select(widget.actions.openSearch),
      ),
      ImMenuEntry(
        icon: ImGlyph.bookmark,
        label: strings('menu.favorites'),
        caption: strings('menu.favoritesCaption'),
        onTap: () => _select(widget.actions.openFavorites),
      ),
      ImMenuEntry(
        icon: ImGlyph.grid,
        label: strings('menu.more'),
        caption: strings('menu.moreCaption'),
        onTap: () => _select(widget.actions.openFeatures),
      ),
      ImMenuEntry(
        icon: ImGlyph.leaf,
        label: strings('menu.settings'),
        caption: strings('settings.account'),
        onTap: () => _select(widget.actions.openSettings),
      ),
    ];

    return AnimatedBuilder(
      animation: _menu,
      // 只让 PopScope 跟着动画重建；首页内容保持同一棵子树，避免每帧重建整页。
      child: Shortcuts(
        shortcuts: const {SingleActivator(LogicalKeyboardKey.escape): DismissIntent()},
        child: Actions(
          actions: {
            DismissIntent: CallbackAction<DismissIntent>(
              onInvoke: (_) {
                _closeMenu();
                return null;
              },
            ),
          },
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            body: Stack(
              fit: StackFit.expand,
              children: [
                ImBackdropFocus(
                  progress: _menu,
                  child: AnimatedBuilder(
                    animation: _menu,
                    // 从右边缘向左拖也能打开；Listener 不抢手势，照片的倾斜仍归照片。
                    child: Listener(
                      behavior: HitTestBehavior.translucent,
                      onPointerDown: _onEdgeDown,
                      onPointerMove: _onEdgeMove,
                      onPointerUp: _onEdgeUp,
                      onPointerCancel: _onEdgeUp,
                      child: ImHomePage(
                        data: widget.data,
                        loading: widget.loading,
                        onOpenMenu: _openMenu,
                        onOpenSettings: () => _select(widget.actions.openSettings),
                        onOpenLibrary: () => _select(widget.actions.openLibrary),
                        onOpenSearch: () => _select(widget.actions.openSearch),
                        onOpenPhoto: widget.actions.openPhoto,
                        onOpenMemory: widget.actions.openMemory,
                        onSetUpBackup: widget.actions.setUpBackup == null
                            ? null
                            : () => _select(widget.actions.setUpBackup!),
                        onOpenBackup: widget.actions.setUpBackup == null
                            ? null
                            : () => _select(widget.actions.setUpBackup!),
                      ),
                    ),
                    builder: (context, child) => ExcludeFocus(excluding: _menu.value > 0, child: child!),
                  ),
                ),
                // 面板从第一帧起就随动画挂载，否则「点一下只看到背景模糊、菜单没出现」。
                AnimatedBuilder(
                  animation: _menu,
                  builder: (context, _) {
                    if (_menu.value <= 0.001) {
                      return const SizedBox.shrink();
                    }
                    return GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onHorizontalDragStart: _onPanelDragStart,
                      onHorizontalDragUpdate: _onPanelDragUpdate,
                      onHorizontalDragEnd: _onPanelDragEnd,
                      child: ImMenuPanel(
                        progress: _menu,
                        entries: entries,
                        onClose: _closeMenu,
                        title: strings('menu.title'),
                        subtitle: strings('menu.subtitle'),
                        footer: widget.data.recent.isEmpty
                            ? null
                            : ImMenuFooterPhoto(
                                photo: widget.data.recent.first,
                                label: strings('home.recent'),
                                caption: imDateLine(context, widget.data.recent.first.createdAt),
                              ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      builder: (context, child) {
        return PopScope(
          canPop: _menu.value == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _menu.value > 0) {
              _closeMenu();
            }
          },
          child: child!,
        );
      },
    );
  }
}
