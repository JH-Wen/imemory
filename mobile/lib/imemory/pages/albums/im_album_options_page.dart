import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/domain/models/album/album.model.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_format.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/providers/im_providers.dart';
import 'package:immich_mobile/imemory/widgets/im_controls.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';
import 'package:immich_mobile/imemory/widgets/im_sheet.dart';
import 'package:immich_mobile/providers/auth.provider.dart';
import 'package:immich_mobile/providers/infrastructure/album.provider.dart';
import 'package:immich_mobile/providers/infrastructure/readonly_mode.provider.dart';
import 'package:immich_mobile/providers/infrastructure/remote_album.provider.dart';
import 'package:immich_mobile/routing/router.dart';

/// 相册选项：名称、描述、共享、动态、删除 / 退出。
///
/// 一屏只放一张相册名片，下面是按用途分组的行。删除是唯一带颜色的动作，
/// 其余动作保持纸面中性色，避免整页全是「危险」。
class ImAlbumOptionsPage extends ConsumerWidget {
  const ImAlbumOptionsPage({super.key, required this.album});

  final RemoteAlbum album;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final userId = ref.watch(authProvider).userId;
    final readOnly = ref.watch(readonlyModeProvider);
    final role = ref.watch(imAlbumRoleProvider((albumId: album.id, userId: userId))).valueOrNull;
    final isOwner = album.ownerId == userId || role == AlbumUserRole.owner;
    // 角色还没读到、或服务端拒绝时按「只能看」处理；不要先给出按钮再被拒绝。
    final canEdit = !readOnly && (isOwner || role == AlbumUserRole.editor);
    final canInvite = !readOnly && isOwner;
    final canLeave = !readOnly && role != null && !isOwner;
    final showActivity = !readOnly && (isOwner || role != null);

    return ImPage(
      title: strings('albums.options'),
      eyebrow: 'iMEMORY · ALBUM',
      padding: false,
      child: ImScrollFade(
        leading: 10,
        trailing: 0,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, 120),
          children: [
            ImPaper(
              padding: const EdgeInsets.all(ImSpace.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: colors.sageWash,
                          borderRadius: BorderRadius.circular(ImRadius.md),
                        ),
                        alignment: Alignment.center,
                        child: ImIcon(ImGlyph.albums, size: 22, color: colors.sageDeep, strokeWidth: 1.5),
                      ),
                      const SizedBox(width: ImSpace.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              album.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: ImType.title.copyWith(color: colors.ink, fontSize: 21, height: 1.2),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              strings('albums.photoCount', args: {'n': imCount(album.assetCount)}),
                              style: ImType.caption.copyWith(color: colors.inkFaint),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (album.description.isNotEmpty) ...[
                    const SizedBox(height: ImSpace.md),
                    Text(album.description, style: ImType.bodySmall.copyWith(color: colors.inkSoft, height: 1.5)),
                  ],
                  const SizedBox(height: ImSpace.md),
                  Row(
                    children: [
                      ImStatusPill(
                        icon: ImGlyph.faces,
                        label: album.isShared ? strings('albums.shared') : strings('albums.owner'),
                        color: colors.sageDeep,
                        background: colors.sageWash,
                      ),
                      const SizedBox(width: ImSpace.sm),
                      Flexible(
                        child: Text(
                          album.ownerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ImType.caption.copyWith(color: colors.inkFaint),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: ImSpace.xl),
            ImPaper(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  if (canEdit) ...[
                    ImActionRow(
                      icon: ImGlyph.edit,
                      title: strings('albums.rename'),
                      onTap: () => unawaited(_edit(context, ref, name: album.name, rename: true)),
                    ),
                    const ImRowDivider(),
                    ImActionRow(
                      icon: ImGlyph.info,
                      title: strings('albums.editDescription'),
                      subtitle: album.description.isEmpty ? null : album.description,
                      onTap: () => unawaited(_edit(context, ref, name: album.description)),
                    ),
                  ],
                  if (canEdit && canInvite) const ImRowDivider(),
                  if (canInvite)
                    ImActionRow(
                      icon: ImGlyph.users,
                      title: strings('albums.shareWith'),
                      onTap: () => unawaited(_share(context, ref)),
                    ),
                  if ((canEdit || canInvite) && showActivity) const ImRowDivider(),
                  if (showActivity)
                    ImActionRow(
                      icon: ImGlyph.bookmark,
                      title: strings('albums.activity'),
                      onTap: () => unawaited(context.pushRoute(ActivitiesRoute(album: album))),
                    ),
                ],
              ),
            ),
            if (!readOnly && (isOwner || canLeave)) ...[
              const SizedBox(height: ImSpace.xl),
              ImPaper(
                padding: EdgeInsets.zero,
                child: ImActionRow(
                  icon: isOwner ? ImGlyph.trash : ImGlyph.close,
                  title: isOwner ? strings('albums.delete') : strings('albums.leave'),
                  subtitle: isOwner ? strings('albums.deleteBody') : null,
                  tint: colors.terracottaDeep,
                  onTap: () => unawaited(_remove(context, ref, isOwner: isOwner, userId: userId)),
                ),
              ),
            ],
            const SizedBox(height: ImSpace.xl),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: ImSpace.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ImIcon(ImGlyph.info, size: 13, color: colors.inkFaint),
                  const SizedBox(width: ImSpace.sm),
                  Expanded(
                    child: Text(
                      strings('albums.deleteBody'),
                      style: ImType.caption.copyWith(color: colors.inkFaint, height: 1.5),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, {required String name, bool rename = false}) async {
    final strings = ImStrings.of(context);
    final controller = TextEditingController(text: name);
    final saved = await showImSheet<String>(
      context: context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ImSheetHeader(
            title: rename ? strings('albums.rename') : strings('albums.editDescription'),
            subtitle: album.name,
          ),
          TextField(
            controller: controller,
            autofocus: true,
            maxLines: rename ? 1 : 4,
            minLines: 1,
            style: ImType.body.copyWith(color: sheetContext.im.ink),
            decoration: InputDecoration(
              hintText: rename ? strings('albums.nameHint') : strings('albums.descriptionHint'),
            ),
          ),
          const SizedBox(height: ImSpace.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: () => Navigator.of(sheetContext).pop(), child: Text(strings('common.cancel'))),
              const SizedBox(width: ImSpace.sm),
              FilledButton(
                onPressed: () => Navigator.of(sheetContext).pop(controller.text.trim()),
                child: Text(strings('common.save')),
              ),
            ],
          ),
        ],
      ),
    );
    controller.dispose();
    if (saved == null || !context.mounted) {
      return;
    }
    try {
      await ref
          .read(remoteAlbumProvider.notifier)
          .updateAlbum(album.id, name: rename ? saved : null, description: rename ? null : saved);
      if (context.mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        Navigator.of(context).maybePop();
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(strings('common.failed'))));
      }
    }
  }

  Future<void> _share(BuildContext context, WidgetRef ref) async {
    final strings = ImStrings.of(context);
    // 页面可能在邀请请求返回前销毁；先拿应用级容器，缓存失效不依赖页面的 ref。
    final container = ProviderScope.containerOf(context, listen: false);
    final albumNotifier = ref.read(remoteAlbumProvider.notifier);
    final users = await context.pushRoute<List<String>>(UserSelectionRoute(album: album));
    if (users == null || users.isEmpty || !context.mounted) {
      return;
    }
    try {
      await albumNotifier.addUsers(album.id, users);
      // 用户选择器按 remoteAlbumSharedUsersProvider 排除已有成员，且这个 provider keepAlive；
      // 不清掉的话再次邀请还能选中刚加入的人。
      container.invalidate(remoteAlbumSharedUsersProvider(album.id));
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(strings('common.failed'))));
      }
    }
  }

  Future<void> _remove(BuildContext context, WidgetRef ref, {required bool isOwner, required String? userId}) async {
    // 只读模式来自服务端配置；即使用户在别处切了开关，也不能凭 UI 状态删别人的相册。
    if (ref.read(readonlyModeProvider)) {
      return;
    }
    final strings = ImStrings.of(context);
    // 请求可能在页面销毁后才返回；容器、notifier 都先拿好，不再依赖页面的 ref。
    final container = ProviderScope.containerOf(context, listen: false);
    final albumNotifier = ref.read(remoteAlbumProvider.notifier);
    final hidden = container.read(imHiddenAlbumsProvider.notifier);
    final deleted = container.read(imDeletedAlbumsProvider.notifier);
    final confirmed = await showImConfirm(
      context: context,
      title: isOwner ? strings('albums.delete') : strings('albums.leave'),
      body: isOwner ? strings('albums.deleteBody') : null,
      confirmLabel: isOwner ? strings('common.delete') : strings('albums.leave'),
      icon: isOwner ? ImGlyph.trash : ImGlyph.close,
      destructive: true,
    );
    if (!confirmed || !context.mounted) {
      return;
    }
    // 确认框可能停留很久；这期间用户在别处打开只读模式，就不能再发写请求。
    if (ref.read(readonlyModeProvider)) {
      return;
    }
    try {
      if (isOwner) {
        await albumNotifier.deleteAlbum(album.id);
        deleted.mark(userId ?? '', album.id);
      } else if (userId != null) {
        await albumNotifier.leaveAlbum(album.id, userId: userId);
        // 本地成员关系要等下一次同步才清；先按住这个 id，全量刷新不会把它放回架子。
        hidden.hide(userId, album.id);
        deleted.mark(userId, album.id);
        if (context.mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
          Navigator.of(context).pop(true);
        }
        return;
      }
      if (context.mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        // 返回 `true` 让相册详情一起退出；否则会停在一个已删除相册的详情页。
        Navigator.of(context).pop(true);
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(strings('common.failed'))));
      }
    }
  }
}
