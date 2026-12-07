import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_photo.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';
import 'package:immich_mobile/imemory/widgets/im_sheet.dart';
import 'package:immich_mobile/models/shared_link/shared_link.model.dart';
import 'package:immich_mobile/providers/server_info.provider.dart';
import 'package:immich_mobile/providers/shared_link.provider.dart';
import 'package:immich_mobile/routing/router.dart';
import 'package:immich_mobile/utils/url_helper.dart';

/// 一条共享链接在新 UI 里的样子。
@immutable
class ImSharedLinkRef {
  const ImSharedLinkRef({
    required this.id,
    required this.title,
    this.description,
    this.cover,
    this.expiresAt,
    this.isAlbum = true,
    this.allowUpload = false,
    this.allowDownload = false,
    this.showMetadata = false,
  });

  final String id;
  final String title;
  final String? description;
  final ImPhotoRef? cover;
  final DateTime? expiresAt;
  final bool isAlbum;
  final bool allowUpload;
  final bool allowDownload;
  final bool showMetadata;

  bool get expired => expiresAt?.isBefore(DateTime.now()) ?? false;
}

/// 生产环境的共享链接页：进入时拉取一次，离开时清掉缓存（与上游一致）。
class ImSharedLinksPage extends ConsumerStatefulWidget {
  const ImSharedLinksPage({super.key});

  @override
  ConsumerState<ImSharedLinksPage> createState() => _ImSharedLinksPageState();
}

class _ImSharedLinksPageState extends ConsumerState<ImSharedLinksPage> {
  @override
  void initState() {
    super.initState();
    // 不缓存 notifier：编辑页保存时会 invalidate 这个 provider，旧实例随之释放。
    unawaited(ref.read(sharedLinksStateProvider.notifier).fetchLinks());
  }

  @override
  void deactivate() {
    // 上游在页面卸载时 invalidate；dispose 里已经不能读 ref，放在 deactivate。
    ref.invalidate(sharedLinksStateProvider);
    super.deactivate();
  }

  List<SharedLink> get _links => ref.read(sharedLinksStateProvider).valueOrNull ?? const [];

  SharedLink? _find(String id) => _links.where((link) => link.id == id).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(sharedLinksStateProvider);
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    final links = (async.valueOrNull ?? const <SharedLink>[])
        .map(
          (link) => ImSharedLinkRef(
            id: link.id,
            // 上游把相册名转成了全大写，中文不受影响，英文读起来像在喊；这里只把首字母留大写。
            title: link.type == SharedLinkSource.album ? _soften(link.title) : '',
            description: link.description,
            cover: link.thumbAssetId == null
                ? null
                : ImPhotoRef(id: link.thumbAssetId!, remoteId: link.thumbAssetId, createdAt: epoch),
            expiresAt: link.expiresAt,
            isAlbum: link.type == SharedLinkSource.album,
            allowUpload: link.allowUpload,
            allowDownload: link.allowDownload,
            showMetadata: link.showMetadata,
          ),
        )
        .toList(growable: false);

    return ImSharedLinksScreen(
      links: links,
      loading: async.isLoading && !async.hasValue,
      onOpen: (item) {
        final link = _find(item.id);
        if (link != null) {
          unawaited(context.pushRoute(SharedLinkEditRoute(existingLink: link)));
        }
      },
      onCopy: (item) => unawaited(_copy(item)),
      onDelete: (item) => unawaited(_delete(item)),
    );
  }

  static String _soften(String title) {
    if (title.length < 2) {
      return title;
    }
    return title[0] + title.substring(1).toLowerCase();
  }

  Future<void> _copy(ImSharedLinkRef item) async {
    final link = _find(item.id);
    if (link == null) {
      return;
    }
    final strings = ImStrings.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final externalDomain = ref.read(serverInfoProvider.select((s) => s.serverConfig.externalDomain));
    final serverUrl = externalDomain.isNotEmpty ? externalDomain : getServerUrl();
    final url = buildSharedLinkUrl(baseUrl: serverUrl, slug: link.slug, key: link.key);
    if (url == null) {
      messenger?.showSnackBar(SnackBar(content: Text(strings('common.failed'))));
      return;
    }
    await Clipboard.setData(ClipboardData(text: url));
    messenger?.showSnackBar(SnackBar(content: Text(strings('links.copied'))));
  }

  Future<void> _delete(ImSharedLinkRef item) async {
    final strings = ImStrings.of(context);
    final ok = await showImConfirm(
      context: context,
      title: strings('links.deleteTitle'),
      body: strings('links.deleteBody'),
      confirmLabel: strings('common.delete'),
      icon: ImGlyph.trash,
      destructive: true,
    );
    // 确认框打开期间页面可能已离开；删除时现取当前 notifier，避免写回已释放的旧实例。
    if (ok && mounted) {
      await ref.read(sharedLinksStateProvider.notifier).deleteLink(item.id);
    }
  }
}

/// 纯 UI：每条链接是一张纸签——封面、标题、有效期、权限；右侧一键复制，更多动作在纸签里。
class ImSharedLinksScreen extends StatelessWidget {
  const ImSharedLinksScreen({
    super.key,
    required this.links,
    this.loading = false,
    this.onOpen,
    this.onCopy,
    this.onDelete,
    this.onBack,
  });

  final List<ImSharedLinkRef> links;
  final bool loading;
  final ValueChanged<ImSharedLinkRef>? onOpen;
  final ValueChanged<ImSharedLinkRef>? onCopy;
  final ValueChanged<ImSharedLinkRef>? onDelete;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final strings = ImStrings.of(context);
    final Widget body;
    if (loading) {
      body = const Center(child: ImSpinner());
    } else if (links.isEmpty) {
      body = ImEmptyState(icon: ImGlyph.link, title: strings('links.empty'), body: strings('links.emptyBody'));
    } else {
      body = ImScrollFade(
        leading: 12,
        trailing: 0,
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(ImSpace.page, ImSpace.xs, ImSpace.page, 120),
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          itemCount: links.length + 1,
          separatorBuilder: (_, _) => const SizedBox(height: ImSpace.md),
          itemBuilder: (context, index) {
            if (index == 0) {
              return _Hint(text: strings('links.hint'));
            }
            final link = links[index - 1];
            return ImReveal(
              index: index < 8 ? index : 8,
              child: _LinkCard(
                link: link,
                onTap: onOpen == null ? null : () => onOpen!(link),
                onCopy: onCopy == null ? null : () => onCopy!(link),
                onDelete: onDelete == null ? null : () => onDelete!(link),
              ),
            );
          },
        ),
      );
    }
    return ImPage(
      title: strings('links.title'),
      eyebrow: 'iMemory · Sharing',
      subtitle: links.isEmpty ? null : '${links.length}',
      accent: ImWashAccent.gold,
      onBack: onBack,
      child: body,
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Padding(
      padding: const EdgeInsets.only(left: ImSpace.xs, bottom: ImSpace.xs),
      child: Text(text, style: ImType.caption.copyWith(color: colors.inkFaint)),
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({required this.link, this.onTap, this.onCopy, this.onDelete});

  final ImSharedLinkRef link;
  final VoidCallback? onTap;
  final VoidCallback? onCopy;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final title = link.title.isNotEmpty ? link.title : strings('links.individual');
    return ImPress(
      onTap: onTap,
      onLongPress: onCopy,
      borderRadius: BorderRadius.circular(ImRadius.lg),
      pressedScale: 0.985,
      child: ImPaper(
        padding: const EdgeInsets.all(ImSpace.md),
        child: Row(
          children: [
            SizedBox(
              width: 64,
              height: 76,
              child: link.cover == null
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.goldWash,
                        borderRadius: BorderRadius.circular(ImRadius.sm),
                      ),
                      child: Center(child: ImIcon(ImGlyph.link, size: 24, color: colors.gold)),
                    )
                  : ImPhoto(photo: link.cover!, radius: ImRadius.sm, hero: false),
            ),
            const SizedBox(width: ImSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ImIcon(link.isAlbum ? ImGlyph.albums : ImGlyph.photo, size: 13, color: colors.inkFaint),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ImType.headline.copyWith(color: colors.ink, fontSize: 15),
                        ),
                      ),
                    ],
                  ),
                  if (link.description?.isNotEmpty ?? false) ...[
                    const SizedBox(height: 2),
                    Text(
                      link.description!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ImType.caption.copyWith(color: colors.inkSoft),
                    ),
                  ],
                  const SizedBox(height: ImSpace.sm),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      _ExpiryTag(link: link),
                      if (link.allowUpload) _Tag(text: strings('links.upload')),
                      if (link.allowDownload) _Tag(text: strings('links.download')),
                      if (link.showMetadata) _Tag(text: strings('links.metadata')),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: ImSpace.sm),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ImCircleButton(
                  icon: const ImIcon(ImGlyph.copy, size: 17),
                  size: 36,
                  onTap: onCopy,
                  semanticLabel: strings('links.copy'),
                ),
                Semantics(
                  button: true,
                  label: strings('common.delete'),
                  child: ImPress(
                    onTap: onDelete,
                    borderRadius: ImRadius.brPill,
                    child: SizedBox.square(
                      dimension: 44,
                      child: Center(child: ImIcon(ImGlyph.trash, size: 16, color: colors.terracottaDeep)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpiryTag extends StatelessWidget {
  const _ExpiryTag({required this.link});

  final ImSharedLinkRef link;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final expiresAt = link.expiresAt;
    final String text;
    if (expiresAt == null) {
      text = strings('links.never');
    } else if (link.expired) {
      text = strings('links.expired');
    } else {
      final left = expiresAt.difference(DateTime.now());
      text = left.inDays > 0
          ? strings('links.days', args: {'n': left.inDays + (left.inHours % 24 > 12 ? 1 : 0)})
          : left.inHours > 0
          ? strings('links.hours', args: {'n': left.inHours})
          : strings('links.minutes', args: {'n': left.inMinutes < 1 ? 1 : left.inMinutes});
    }
    final tint = link.expired ? colors.terracottaDeep : colors.sageDeep;
    final wash = link.expired ? colors.terracottaWash : colors.sageWash;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: wash, borderRadius: ImRadius.brPill),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ImIcon(ImGlyph.clock, size: 11, color: tint, strokeWidth: 1.8),
          const SizedBox(width: 3),
          Text(
            text,
            style: ImType.caption.copyWith(color: tint, fontWeight: FontWeight.w600, fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: ImRadius.brPill,
        border: Border.all(color: colors.line, width: 0.8),
      ),
      child: Text(text, style: ImType.caption.copyWith(color: colors.inkSoft, fontSize: 10.5)),
    );
  }
}
