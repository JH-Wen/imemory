import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/domain/models/album/local_album.model.dart';
import 'package:immich_mobile/domain/services/sync_linked_album.service.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_format.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/providers/im_backup_providers.dart';
import 'package:immich_mobile/imemory/widgets/im_controls.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';
import 'package:immich_mobile/imemory/widgets/im_sheet.dart';
import 'package:immich_mobile/infrastructure/repositories/settings.repository.dart';
import 'package:immich_mobile/providers/background_sync.provider.dart';
import 'package:immich_mobile/providers/backup/backup.provider.dart';
import 'package:immich_mobile/providers/backup/backup_album.provider.dart';
import 'package:immich_mobile/providers/infrastructure/platform.provider.dart';
import 'package:immich_mobile/providers/infrastructure/settings.provider.dart';
import 'package:immich_mobile/providers/user.provider.dart';
import 'package:immich_mobile/routing/router.dart';

/// 备份相册选择。
///
/// 设备相册是一张长列表：轻点选择 / 取消，长按排除整个相册；顶部的「已选」纸签
/// 可以逐个移除。离开页面前会重新计算待备份数量并重启一次同步，与上游逻辑一致。
class ImBackupAlbumSelectionPage extends ConsumerStatefulWidget {
  const ImBackupAlbumSelectionPage({super.key});

  @override
  ConsumerState<ImBackupAlbumSelectionPage> createState() => _ImBackupAlbumSelectionPageState();
}

class _ImBackupAlbumSelectionPageState extends ConsumerState<ImBackupAlbumSelectionPage> {
  final _search = TextEditingController();
  String _query = '';
  Set<String> _initialSignature = const {};
  bool _closing = false;
  bool _touched = false;
  Future<void>? _pending;
  Future<void> _bulk = Future<void>.value();
  int _bulkGeneration = 0;
  bool _loading = true;
  late final Future<void> _load;

  @override
  void initState() {
    super.initState();
    // 用选中集合而不是照片总数做基线：缓存列表在 getAll 返回前就可点，
    // 计数在用户改动之后才读到的话会把新选择误记成「进入前」。
    _initialSignature = _selectionSignature();
    _load = _loadAlbums();
  }

  /// provider 是常驻的，只在构造时加载一次；每次进入都重新读，避免同一进程里
  /// 新建的设备相册永远选不到。加载完成前不能把空列表当成「设备上没有相册」。
  Future<void> _loadAlbums() async {
    try {
      await ref.read(backupAlbumProvider.notifier).getAll();
    } catch (_) {
      // 读不到设备相册时仍然结束加载态，用户可以返回重试。
    }
    if (!mounted) {
      return;
    }
    // 冷启动时 provider 还是空列表，基线要等 getAll 返回后再取；用户已经点过则不覆盖。
    if (!_touched) {
      _initialSignature = _selectionSignature();
    }
    setState(() => _loading = false);
  }

  /// 选中与排除都影响备份候选；只比较 selected 会漏掉「把某个相册设为排除」。
  Set<String> _selectionSignature() => ref
      .read(backupAlbumProvider)
      .where((album) => album.backupSelection != BackupSelection.none)
      .map((album) => '${album.id}:${album.backupSelection.name}')
      .toSet();

  Future<void> _enqueue(Future<void> Function() write) {
    if (_closing) {
      return Future<void>.value();
    }
    _touched = true;
    final next = _bulk.catchError((Object _) {}).then((_) => write());
    _bulk = next;
    return next;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (_closing) {
      return;
    }
    setState(() => _closing = true);
    try {
      // 全选 / 全不选是逐项写库；返回期间还可能再点一次，必须等链尾真正稳定。
      while (true) {
        final pending = _bulk;
        await pending.catchError((Object _) {});
        if (identical(pending, _bulk)) {
          break;
        }
      }
      // 列表 / 总数还没读完就返回时，等它读完再比较，避免把加载过程当成选择变化。
      await _load.catchError((Object _) {});
      if (!mounted) {
        return;
      }
      final container = ProviderScope.containerOf(context, listen: false);
      final user = ref.read(currentUserProvider);
      if (user != null) {
        final syncAlbums = ref.read(appConfigProvider).backup.syncAlbums;
        final selected = ref
            .read(backupAlbumProvider)
            .where((album) => album.backupSelection == BackupSelection.selected)
            .toList();
        if (syncAlbums && selected.isNotEmpty) {
          final future = ref.read(syncLinkedAlbumServiceProvider).manageLinkedAlbums(selected, user.id);
          setState(() => _pending = future);
          await future;
        }
      }
      if (!mounted) {
        return;
      }
      final backupNotifier = container.read(backupProvider.notifier);
      final selectedNow = _selectionSignature();
      if (user != null && !setEquals(_initialSignature, selectedNow)) {
        // 「更多」和备份页共用这个入口，重启必须留在这里；暂停会 bump 同一个信号，
        // 让同步完成后排队的重启失效。
        final signal = container.read(imBackupStopSignalProvider.notifier).bump();
        backupNotifier.stopForegroundBackup(reason: 'backup albums updated');
        final backgroundSync = container.read(backgroundSyncProvider);
        final native = container.read(nativeSyncApiProvider);
        unawaited(native.cancelHashing().whenComplete(() => backgroundSync.hashAssets()));
        if (SettingsRepository.instance.appConfig.backup.enabled) {
          // 按钮读的是 backupProvider.isSyncing；这条同步不经过备份页，必须自己标记。
          backupNotifier.updateSyncing(true);
          unawaited(
            backgroundSync
                .syncRemote()
                .then((success) {
                  if (!success ||
                      container.read(imBackupStopSignalProvider) != signal ||
                      !SettingsRepository.instance.appConfig.backup.enabled) {
                    return;
                  }
                  unawaited(backupNotifier.startForegroundBackup(user.id));
                })
                .whenComplete(() => backupNotifier.updateSyncing(false)),
          );
        }
      }
    } catch (_) {
      // 联动 / 重算失败不阻塞返回；最坏情况是这次没有重启，用户仍可手动开始。
    } finally {
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    }
  }

  /// 全选 / 全不选串行执行：后一次操作会让前一次在下一项前停下，最终备份范围
  /// 等于用户最后一次点击，而不是两个循环交错的结果。
  Future<void> _applyAll(List<LocalAlbum> albums, {required bool select}) {
    if (_closing) {
      return Future<void>.value();
    }
    _touched = true;
    final generation = ++_bulkGeneration;
    final next = _bulk.catchError((Object _) {}).then((_) async {
      final notifier = ref.read(backupAlbumProvider.notifier);
      for (final album in albums) {
        if (!mounted || generation != _bulkGeneration) {
          return;
        }
        // 列表快照可能是在上一笔写入返回前取的；每一项都读当前状态，
        // 否则「全选后立刻取消」会漏掉正在写入的那个相册。
        final current = ref.read(backupAlbumProvider).firstWhere((item) => item.id == album.id, orElse: () => album);
        if (select && current.backupSelection != BackupSelection.selected) {
          await notifier.selectAlbum(current);
        } else if (!select && current.backupSelection == BackupSelection.selected) {
          await notifier.deselectAlbum(current);
        }
      }
    });
    _bulk = next;
    return next;
  }

  Future<void> _selectAll(List<LocalAlbum> albums) => _applyAll(albums, select: true);

  Future<void> _deselectAll(List<LocalAlbum> albums) => _applyAll(albums, select: false);

  /// 包含全部照片的相册不能排除：排除它会连新照片一起挡在备份之外。
  bool _canExclude(LocalAlbum album) => album.id != 'isAll' && album.name != 'Recents';

  Future<void> _showAlbumActions(LocalAlbum album) async {
    if (_closing) {
      return;
    }
    final strings = ImStrings.of(context);
    final notifier = ref.read(backupAlbumProvider.notifier);
    final excluded = album.backupSelection == BackupSelection.excluded;
    await showImSheet<void>(
      context: context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ImSheetHeader(title: album.name, subtitle: strings('backup.albums')),
          ImPaper(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ImActionRow(
                  icon: ImGlyph.photo,
                  title: strings('backup.openAlbum'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(context.pushRoute(LocalTimelineRoute(album: album)));
                  },
                ),
                if (_canExclude(album)) ...[
                  const ImRowDivider(),
                  ImActionRow(
                    icon: excluded ? ImGlyph.check : ImGlyph.close,
                    title: excluded ? strings('backup.include') : strings('backup.exclude'),
                    tint: excluded ? null : context.im.terracottaDeep,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      unawaited(
                        _enqueue(() => excluded ? notifier.deselectAlbum(album) : notifier.excludeAlbum(album)),
                      );
                    },
                  ),
                ] else ...[
                  const ImRowDivider(),
                  ImActionRow(
                    icon: ImGlyph.lock,
                    title: strings('backup.allAlbumLocked'),
                    showChevron: false,
                    onTap: null,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final albums = ref.watch(backupAlbumProvider);
    final loading = _loading && albums.isEmpty;
    final query = _query.trim().toLowerCase();
    final filtered = query.isEmpty
        ? albums
        : albums.where((album) => album.name.toLowerCase().contains(query)).toList(growable: false);
    final selected = albums.where((album) => album.backupSelection == BackupSelection.selected).toList();
    final excluded = albums.where((album) => album.backupSelection == BackupSelection.excluded).toList();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_close());
        }
      },
      child: Stack(
        children: [
          ImPage(
            title: strings('backup.albums'),
            eyebrow: 'iMEMORY · BACKUP',
            subtitle: albums.isEmpty ? null : '${albums.length}',
            onBack: () => unawaited(_close()),
            padding: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.md),
                  child: TextField(
                    controller: _search,
                    onChanged: (value) => setState(() => _query = value),
                    style: ImType.body.copyWith(color: colors.ink),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: strings('language.search'),
                      prefixIcon: Center(widthFactor: 1, child: ImIcon(ImGlyph.lens, size: 18, color: colors.inkFaint)),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () {
                                _search.clear();
                                setState(() => _query = '');
                              },
                              icon: ImIcon(ImGlyph.close, size: 15, color: colors.inkFaint),
                            ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.sm),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          strings('backup.selectHint'),
                          style: ImType.caption.copyWith(color: colors.inkFaint, height: 1.45),
                        ),
                      ),
                      TextButton(
                        onPressed: filtered.isEmpty || _closing ? null : () => unawaited(_selectAll(filtered)),
                        child: Text(strings('backup.selectAll')),
                      ),
                      TextButton(
                        onPressed: selected.isEmpty || _closing ? null : () => unawaited(_deselectAll(filtered)),
                        child: Text(strings('backup.deselectAll')),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ImScrollFade(
                    leading: 8,
                    trailing: 24,
                    child: loading
                        ? const Center(child: ImSpinner(size: 22))
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, 120),
                            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                            children: [
                              if (selected.isNotEmpty) ...[
                                Wrap(
                                  spacing: ImSpace.sm,
                                  runSpacing: ImSpace.xs,
                                  children: [
                                    for (final album in selected)
                                      ImStatusPill(
                                        icon: ImGlyph.check,
                                        label: album.name,
                                        color: colors.sageDeep,
                                        background: colors.sageWash,
                                        onTap: () {
                                          unawaited(
                                            _enqueue(() => ref.read(backupAlbumProvider.notifier).deselectAlbum(album)),
                                          );
                                        },
                                        trailing: ImIcon(ImGlyph.close, size: 10, color: colors.sageDeep),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: ImSpace.sm),
                              ],
                              ImPaper(
                                padding: EdgeInsets.zero,
                                child: Column(
                                  children: [
                                    for (var i = 0; i < filtered.length; i++) ...[
                                      if (i > 0)
                                        Divider(
                                          height: 0.8,
                                          thickness: 0.8,
                                          color: colors.line.withValues(alpha: 0.6),
                                          indent: ImSpace.lg + 40 + ImSpace.md,
                                          endIndent: ImSpace.lg,
                                        ),
                                      _AlbumRow(
                                        album: filtered[i],
                                        onTap: () {
                                          final notifier = ref.read(backupAlbumProvider.notifier);
                                          unawaited(
                                            _enqueue(
                                              () => filtered[i].backupSelection == BackupSelection.selected
                                                  ? notifier.deselectAlbum(filtered[i])
                                                  : notifier.selectAlbum(filtered[i]),
                                            ),
                                          );
                                        },
                                        onLongPress: () => unawaited(_showAlbumActions(filtered[i])),
                                        onMore: () => unawaited(_showAlbumActions(filtered[i])),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              if (!loading && filtered.isEmpty) ...[
                                const SizedBox(height: ImSpace.huge),
                                ImEmptyState(
                                  icon: ImGlyph.photo,
                                  title: query.isNotEmpty
                                      ? strings('language.noResults')
                                      : strings('albums.emptyTitle'),
                                  body: query.isNotEmpty
                                      ? strings('backup.deviceAlbums')
                                      : strings('backup.noSelection'),
                                ),
                              ],
                              if (excluded.isNotEmpty) ...[
                                const SizedBox(height: ImSpace.xl),
                                Text(
                                  strings('backup.excluded').toUpperCase(),
                                  style: ImType.eyebrow.copyWith(color: colors.inkFaint, fontSize: 9.5),
                                ),
                                const SizedBox(height: ImSpace.sm),
                                ImPaper(
                                  padding: EdgeInsets.zero,
                                  child: Column(
                                    children: [
                                      for (var i = 0; i < excluded.length; i++) ...[
                                        if (i > 0)
                                          Divider(
                                            height: 0.8,
                                            thickness: 0.8,
                                            color: colors.line.withValues(alpha: 0.6),
                                            indent: ImSpace.lg + 40 + ImSpace.md,
                                            endIndent: ImSpace.lg,
                                          ),
                                        _AlbumRow(
                                          album: excluded[i],
                                          excluded: true,
                                          onTap: () {
                                            unawaited(
                                              _enqueue(
                                                () => ref.read(backupAlbumProvider.notifier).deselectAlbum(excluded[i]),
                                              ),
                                            );
                                          },
                                          onLongPress: () => unawaited(_showAlbumActions(excluded[i])),
                                          onMore: () => unawaited(_showAlbumActions(excluded[i])),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
          if (_pending != null)
            Positioned.fill(
              child: ColoredBox(
                color: colors.canvas.withValues(alpha: 0.82),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const ImSpinner(size: 24),
                      const SizedBox(height: ImSpace.md),
                      Text(strings('backup.linking'), style: ImType.bodySmall.copyWith(color: colors.inkSoft)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AlbumRow extends StatelessWidget {
  const _AlbumRow({
    required this.album,
    required this.onTap,
    required this.onLongPress,
    required this.onMore,
    this.excluded = false,
  });

  final LocalAlbum album;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onMore;
  final bool excluded;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final selected = album.backupSelection == BackupSelection.selected;
    final foreground = excluded ? colors.terracottaDeep : colors.sageDeep;
    return ImPress(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(ImRadius.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(ImSpace.lg, ImSpace.sm, ImSpace.sm, ImSpace.sm),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color:
                      (excluded
                              ? colors.terracotta
                              : selected
                              ? colors.sage
                              : colors.inkFaint)
                          .withValues(alpha: selected || excluded ? 1 : 0.12),
                  borderRadius: BorderRadius.circular(ImRadius.sm),
                ),
                alignment: Alignment.center,
                child: ImIcon(
                  excluded
                      ? ImGlyph.close
                      : selected
                      ? ImGlyph.check
                      : ImGlyph.photo,
                  size: 18,
                  color: selected || excluded ? colors.onSage : colors.inkSoft,
                  strokeWidth: 1.8,
                ),
              ),
              const SizedBox(width: ImSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      album.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ImType.body.copyWith(color: colors.ink, fontSize: 14.5, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      album.isIosSharedAlbum ? '${imCount(album.assetCount)} · iCloud' : imCount(album.assetCount),
                      style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 10),
                    ),
                  ],
                ),
              ),
              if (excluded)
                Padding(
                  padding: const EdgeInsets.only(right: ImSpace.xs),
                  child: Text(strings('backup.excluded'), style: ImType.caption.copyWith(color: foreground)),
                ),
              IconButton(
                onPressed: onMore,
                icon: ImIcon(ImGlyph.more, size: 17, color: colors.inkFaint),
                tooltip: strings('backup.albums'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
