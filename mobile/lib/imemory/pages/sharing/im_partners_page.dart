import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/domain/models/user.model.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_sheet.dart';
import 'package:immich_mobile/presentation/actions/partner.action.dart';
import 'package:immich_mobile/presentation/widgets/people/partner_user_avatar.widget.dart';

/// 一位伙伴（我把照片共享给了谁）。
@immutable
class ImPartnerRef {
  const ImPartnerRef({required this.id, required this.name, required this.email});

  final String id;
  final String name;
  final String email;
}

/// 生产环境的伙伴页。添加 / 移除复用上游的动作（选择用户弹窗、确认弹窗、调用接口）。
class ImPartnersPage extends ConsumerWidget {
  const ImPartnersPage({super.key, required this.partners, this.onRetry});

  /// 由上游页面传入，保证数据流与上游一致。
  final AsyncValue<Iterable<Partner>> partners;

  /// 列表加载失败后重新查询（刷新上游的 provider）。
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = partners.valueOrNull
        ?.map((partner) => ImPartnerRef(id: partner.id, name: partner.name, email: partner.email))
        .toList(growable: false);
    return ImPartnersScreen(
      partners: list ?? const [],
      loading: partners.isLoading && !partners.hasValue,
      failed: partners.hasError && !partners.hasValue,
      onRetry: onRetry,
      avatarBuilder: (partner) => PartnerUserAvatar(userId: partner.id, name: partner.name),
      onAdd: () => const PartnerAddAction().create(context, ref).onAction(),
      onRemove: (partner) =>
          PartnerRemoveAction(sharedWithId: partner.id, partnerName: partner.name).create(context, ref).onAction(),
    );
  }
}

/// 纯 UI：一张说明纸签 + 伙伴名单，右上角一枚「添加」。
class ImPartnersScreen extends StatelessWidget {
  const ImPartnersScreen({
    super.key,
    required this.partners,
    this.loading = false,
    this.failed = false,
    this.avatarBuilder,
    this.onAdd,
    this.onRemove,
    this.onRetry,
    this.onBack,
  });

  final List<ImPartnerRef> partners;
  final bool loading;
  final bool failed;
  final Widget Function(ImPartnerRef partner)? avatarBuilder;
  final VoidCallback? onAdd;
  final ValueChanged<ImPartnerRef>? onRemove;
  final VoidCallback? onRetry;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final strings = ImStrings.of(context);
    final Widget body;
    if (loading) {
      body = const Center(child: ImSpinner());
    } else if (failed) {
      body = ImRetryState(onRetry: onRetry ?? () {});
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(ImSpace.page, ImSpace.xs, ImSpace.page, 120),
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        children: [
          const _Intro(),
          const SizedBox(height: ImSpace.xl),
          if (partners.isEmpty)
            ImEmptyState(
              icon: ImGlyph.users,
              title: strings('partners.empty'),
              body: strings('partners.emptyBody'),
              actionLabel: strings('partners.add'),
              onAction: onAdd,
              compact: true,
            )
          else ...[
            ImSectionLabel(title: strings('partners.sharedWith'), count: '${partners.length}'),
            const SizedBox(height: ImSpace.md),
            ImPaper(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < partners.length; i++) ...[
                    if (i > 0) const Padding(padding: EdgeInsets.only(left: 76), child: Divider(height: 1)),
                    _PartnerRow(
                      partner: partners[i],
                      index: i,
                      avatar: avatarBuilder?.call(partners[i]),
                      onRemove: onRemove == null ? null : () => onRemove!(partners[i]),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    }
    return ImPage(
      title: strings('partners.title'),
      eyebrow: 'iMemory · Sharing',
      accent: ImWashAccent.terracotta,
      onBack: onBack,
      actions: [
        if (onAdd != null)
          ImCircleButton(
            icon: const ImIcon(ImGlyph.plus, size: 19),
            onTap: onAdd,
            semanticLabel: strings('partners.add'),
          ),
      ],
      child: body,
    );
  }
}

/// 两枚相互靠近的圆 + 一句说明：伙伴能看到什么。
class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return Container(
      padding: const EdgeInsets.all(ImSpace.lg),
      decoration: BoxDecoration(
        color: colors.terracottaWash.withValues(alpha: colors.brightness == Brightness.dark ? 0.55 : 0.6),
        borderRadius: BorderRadius.circular(ImRadius.lg),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 70,
            height: 40,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  child: _Dot(color: colors.sage, glyph: ImGlyph.users),
                ),
                Positioned(
                  right: 0,
                  child: _Dot(color: colors.terracotta, glyph: ImGlyph.heart),
                ),
              ],
            ),
          ),
          const SizedBox(width: ImSpace.md),
          Expanded(
            child: Text(strings('partners.caption'), style: ImType.bodySmall.copyWith(color: colors.ink, height: 1.5)),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color, required this.glyph});

  final Color color;
  final ImGlyph glyph;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: colors.surface, width: 2),
      ),
      alignment: Alignment.center,
      child: ImIcon(glyph, size: 17, color: colors.onSage),
    );
  }
}

class _PartnerRow extends StatelessWidget {
  const _PartnerRow({required this.partner, required this.index, this.avatar, this.onRemove});

  final ImPartnerRef partner;
  final int index;
  final Widget? avatar;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final tint = index.isEven ? colors.sage : colors.terracotta;
    return Padding(
      padding: const EdgeInsets.fromLTRB(ImSpace.lg, ImSpace.md, ImSpace.sm, ImSpace.md),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 44,
            child:
                avatar ??
                Container(
                  decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: Text(
                    partner.name.isEmpty ? '?' : partner.name.characters.first,
                    style: ImType.title.copyWith(color: colors.onSage, fontSize: 18),
                  ),
                ),
          ),
          const SizedBox(width: ImSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  partner.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ImType.headline.copyWith(color: colors.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  partner.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ImType.caption.copyWith(color: colors.inkFaint),
                ),
              ],
            ),
          ),
          ImPress(
            onTap: onRemove,
            borderRadius: ImRadius.brPill,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: ImSpace.md, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: ImRadius.brPill,
                border: Border.all(color: colors.terracotta.withValues(alpha: 0.35), width: 0.8),
              ),
              child: Text(
                strings('partners.stop'),
                style: ImType.caption.copyWith(color: colors.terracottaDeep, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(width: ImSpace.sm),
        ],
      ),
    );
  }
}
