import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/constants/enums.dart';
import 'package:immich_mobile/domain/services/timeline.service.dart';
import 'package:immich_mobile/extensions/datetime_extensions.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_photo.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';
import 'package:immich_mobile/imemory/widgets/im_sheet.dart';
import 'package:immich_mobile/models/folder/recursive_folder.model.dart';
import 'package:immich_mobile/models/folder/root_folder.model.dart';
import 'package:immich_mobile/presentation/widgets/asset_viewer/asset_viewer.page.dart';
import 'package:immich_mobile/providers/folder.provider.dart';
import 'package:immich_mobile/providers/infrastructure/timeline.provider.dart';
import 'package:immich_mobile/routing/router.dart';
import 'package:immich_mobile/utils/bytes_units.dart';
import 'package:intl/intl.dart';

/// 按服务器上的文件夹浏览照片（上游 `FolderPage` 的 iMemory 版本）。
///
/// 数据流与上游一致：根页拉取一次文件夹树，子页从树里找回自己；排序切换会重新拉取。
/// 外观换成：路径纸签 + 子文件夹一组 + 文件一组，文件行带缩略图、大小与日期。
class ImFolderPage extends HookConsumerWidget {
  const ImFolderPage({super.key, this.folder});

  final RecursiveFolder? folder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ImStrings.of(context);
    final folderState = ref.watch(folderStructureProvider);
    final currentFolder = useState<RecursiveFolder?>(folder);
    final sortOrder = useState<SortOrder>(SortOrder.asc);

    useEffect(() {
      if (folder == null) {
        unawaited(ref.read(folderStructureProvider.notifier).fetchFolders(sortOrder.value));
      }
      return null;
    }, []);

    useEffect(() {
      if (folder != null && folderState.hasValue) {
        final updated = _findFolder(folderState.value!, folder!);
        if (updated != null) {
          currentFolder.value = updated;
        }
      }
      return null;
    }, [folderState]);

    void toggleSort() {
      final next = sortOrder.value == SortOrder.asc ? SortOrder.desc : SortOrder.asc;
      unawaited(ref.read(folderStructureProvider.notifier).fetchFolders(next));
      sortOrder.value = next;
    }

    return ImPage(
      title: currentFolder.value?.name ?? strings('folders.title'),
      eyebrow: 'iMemory · Folders',
      actions: [
        ImCircleButton(
          icon: AnimatedRotation(
            turns: sortOrder.value == SortOrder.asc ? 0 : 0.5,
            duration: const Duration(milliseconds: 280),
            child: const ImIcon(ImGlyph.chevronDown, size: 18),
          ),
          onTap: toggleSort,
          semanticLabel: strings('folders.sort'),
        ),
      ],
      child: folderState.when(
        data: (root) => _FolderContent(folder: folder == null ? root : currentFolder.value, sortOrder: sortOrder.value),
        loading: () => const Center(child: ImSpinner()),
        error: (_, _) => ImRetryState(
          onRetry: () => unawaited(ref.read(folderStructureProvider.notifier).fetchFolders(sortOrder.value)),
        ),
      ),
    );
  }

  static RecursiveFolder? _findFolder(RootFolder root, RecursiveFolder target) {
    for (final folder in root.subfolders) {
      if (target.path == '/' && folder.path.isEmpty && folder.name == target.name) {
        return folder;
      }
      if (folder.path == target.path && folder.name == target.name) {
        return folder;
      }
      if (folder.subfolders.isNotEmpty) {
        final found = _findFolder(folder, target);
        if (found != null) {
          return found;
        }
      }
    }
    return null;
  }
}

class _FolderContent extends HookConsumerWidget {
  const _FolderContent({required this.folder, required this.sortOrder});

  final RootFolder? folder;
  final SortOrder sortOrder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ImStrings.of(context);
    final folder = this.folder;
    useEffect(() {
      if (folder != null) {
        unawaited(ref.read(folderRenderListProvider(folder).notifier).fetchAssets(sortOrder));
      }
      return null;
    }, [folder]);

    if (folder == null) {
      return ImEmptyState(icon: ImGlyph.folder, title: strings('folders.notFound'));
    }
    final assets = ref.watch(folderRenderListProvider(folder));

    return assets.when(
      loading: () => const Center(child: ImSpinner()),
      error: (_, _) => ImRetryState(
        onRetry: () => unawaited(ref.read(folderRenderListProvider(folder).notifier).fetchAssets(sortOrder)),
      ),
      data: (files) {
        if (folder.subfolders.isEmpty && files.isEmpty) {
          return ImEmptyState(icon: ImGlyph.folder, title: strings('folders.empty'));
        }
        final locale = resolvedDateTimeLocale();
        // 用 sliver 按需构建：目录里可能有几千个文件，屏幕外的缩略图不能一次全挂上。
        return ImScrollFade(
          leading: 12,
          trailing: 0,
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              if (folder.path.isNotEmpty && folder.path != '/')
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.lg),
                  sliver: SliverToBoxAdapter(child: _PathTag(path: folder.path)),
                ),
              if (folder.subfolders.isNotEmpty) ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.md),
                  sliver: SliverToBoxAdapter(
                    child: ImSectionLabel(title: strings('folders.subfolders'), count: '${folder.subfolders.length}'),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.xl),
                  sliver: SliverList.builder(
                    itemCount: folder.subfolders.length,
                    itemBuilder: (context, i) => _GroupTile(
                      index: i,
                      count: folder.subfolders.length,
                      dividerIndent: 68,
                      child: _FolderRow(
                        name: folder.subfolders[i].name,
                        count: folder.subfolders[i].subfolders.length,
                        onTap: () => context.pushRoute(FolderRoute(folder: folder.subfolders[i])),
                      ),
                    ),
                  ),
                ),
              ],
              if (files.isNotEmpty) ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.md),
                  sliver: SliverToBoxAdapter(
                    child: ImSectionLabel(title: strings('folders.files'), count: '${files.length}'),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, 120),
                  sliver: SliverList.builder(
                    itemCount: files.length,
                    itemBuilder: (context, i) => _GroupTile(
                      index: i,
                      count: files.length,
                      dividerIndent: 80,
                      child: _FileRow(
                        photo: ImPhotoRef.fromAsset(files[i]),
                        name: files[i].name,
                        meta: [
                          if (files[i].exifInfo.fileSize != null) formatBytes(files[i].exifInfo.fileSize!),
                          DateFormat.yMMMd(locale).format(files[i].createdAt.toLocal()),
                        ].join(' · '),
                        onTap: () {
                          AssetViewer.setAsset(ref, files[i]);
                          unawaited(
                            context.pushRoute(
                              AssetViewerRoute(
                                initialIndex: i,
                                timelineService: ref
                                    .read(timelineFactoryProvider)
                                    .fromAssets(files, TimelineOrigin.folder),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// 分组列表里的一行：同一组的行拼成一张纸——首行上圆角、末行下圆角、中间用细线隔开。
/// 每行各自绘制，所以可以放进按需构建的 sliver 列表。
class _GroupTile extends StatelessWidget {
  const _GroupTile({required this.index, required this.count, required this.dividerIndent, required this.child});

  final int index;
  final int count;
  final double dividerIndent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final first = index == 0;
    final last = index == count - 1;
    const radius = Radius.circular(ImRadius.lg);
    // 不画逐边描边：Flutter 不允许圆角配不一致的边框；同组靠纸色与圆角拼成一张。
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.vertical(top: first ? radius : Radius.zero, bottom: last ? radius : Radius.zero),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!first)
            Padding(
              padding: EdgeInsets.only(left: dividerIndent),
              child: const Divider(height: 1),
            ),
          child,
        ],
      ),
    );
  }
}

class _PathTag extends StatelessWidget {
  const _PathTag({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: ImSpace.md, vertical: 6),
        decoration: BoxDecoration(color: colors.canvasDeep, borderRadius: ImRadius.brPill),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ImIcon(ImGlyph.folder, size: 13, color: colors.inkFaint),
            const SizedBox(width: 6),
            Text(
              path,
              style: ImType.caption.copyWith(color: colors.inkSoft, fontFamily: 'GoogleSansCode'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FolderRow extends StatelessWidget {
  const _FolderRow({required this.name, required this.count, this.onTap});

  final String name;
  final int count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return ImPress(
      onTap: onTap,
      pressedScale: 0.99,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(ImSpace.lg, ImSpace.md, ImSpace.md, ImSpace.md),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: colors.goldWash, borderRadius: BorderRadius.circular(ImRadius.sm)),
              alignment: Alignment.center,
              child: ImIcon(ImGlyph.folder, size: 19, color: colors.gold),
            ),
            const SizedBox(width: ImSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ImType.headline.copyWith(color: colors.ink, fontSize: 15),
                  ),
                  if (count > 0)
                    Text(
                      strings('folders.count', args: {'n': count}),
                      style: ImType.caption.copyWith(color: colors.inkFaint),
                    ),
                ],
              ),
            ),
            ImIcon(ImGlyph.chevronRight, size: 16, color: colors.inkFaint),
          ],
        ),
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.photo, required this.name, required this.meta, this.onTap});

  final ImPhotoRef photo;
  final String name;
  final String meta;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return ImPress(
      onTap: onTap,
      pressedScale: 0.99,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(ImSpace.md, ImSpace.sm, ImSpace.md, ImSpace.sm),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 54,
              child: ImPhoto(photo: photo, radius: ImRadius.sm, hero: false),
            ),
            const SizedBox(width: ImSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ImType.bodySmall.copyWith(color: colors.ink, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(meta, style: ImType.caption.copyWith(color: colors.inkFaint)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
