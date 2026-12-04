import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/domain/models/asset/base_asset.model.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/providers/im_providers.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';
import 'package:immich_mobile/presentation/widgets/images/thumbnail.widget.dart';
import 'package:immich_mobile/providers/infrastructure/album.provider.dart';
import 'package:immich_mobile/routing/router.dart';

/// 新建相册：先起名字，再决定要不要马上挑照片。
///
/// 名字是唯一必填项；描述与照片都可以留到以后。底部只有一枚主按钮，
/// 名字为空时安静地禁用，不弹「必填」错误打断输入。
class ImCreateAlbumPage extends ConsumerStatefulWidget {
  const ImCreateAlbumPage({super.key});

  @override
  ConsumerState<ImCreateAlbumPage> createState() => _ImCreateAlbumPageState();
}

class _ImCreateAlbumPageState extends ConsumerState<ImCreateAlbumPage> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _nameFocus = FocusNode();
  Set<BaseAsset> _assets = {};
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(_onNameChanged);
  }

  @override
  void dispose() {
    _name.removeListener(_onNameChanged);
    _name.dispose();
    _description.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  void _onNameChanged() => setState(() {});

  bool get _canCreate => _name.text.trim().isNotEmpty && !_creating;

  Future<void> _pickPhotos() async {
    // 创建过程中不能再压入选择器：创建完成时的 pop(true) 会弹错页面。
    if (_creating) {
      return;
    }
    final picked = await context.pushRoute<Set<BaseAsset>>(AssetSelectionTimelineRoute(lockedSelectionAssets: _assets));
    if (picked == null || picked.isEmpty || !mounted) {
      return;
    }
    setState(() => _assets = {..._assets, ...picked});
  }

  Future<void> _create() async {
    if (!_canCreate) {
      return;
    }
    setState(() => _creating = true);
    try {
      final album = await ref
          .read(remoteAlbumProvider.notifier)
          .createAlbumWithAssets(title: _name.text.trim(), description: _description.text.trim(), assets: _assets);
      if (!mounted) {
        return;
      }
      ref.invalidate(imAlbumsProvider);
      if (album != null) {
        if (ModalRoute.of(context)?.isCurrent ?? true) {
          Navigator.of(context).pop(true);
        }
      } else {
        setState(() => _creating = false);
      }
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() => _creating = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ImStrings.of(context)('common.failed'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return ImPage(
      title: strings('albums.createTitle'),
      eyebrow: 'iMEMORY · ALBUM',
      onBack: () => Navigator.of(context).maybePop(),
      padding: false,
      bottomBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(ImSpace.page, ImSpace.sm, ImSpace.page, ImSpace.lg),
          child: SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: _canCreate ? () => unawaited(_create()) : null,
              child: _creating
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(strings('albums.create')),
            ),
          ),
        ),
      ),
      child: ImScrollFade(
        leading: 10,
        trailing: 0,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.xxl),
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          children: [
            ImPaper(
              padding: const EdgeInsets.fromLTRB(ImSpace.xl, ImSpace.lg, ImSpace.xl, ImSpace.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    strings('albums.nameLabel').toUpperCase(),
                    style: ImType.eyebrow.copyWith(color: colors.inkFaint, fontSize: 9),
                  ),
                  TextField(
                    controller: _name,
                    focusNode: _nameFocus,
                    autofocus: false,
                    textInputAction: TextInputAction.next,
                    maxLength: 80,
                    style: ImType.display.copyWith(color: colors.ink, fontSize: 25),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: strings('albums.nameHint'),
                      hintStyle: ImType.display.copyWith(color: colors.inkFaint.withValues(alpha: 0.55), fontSize: 25),
                      filled: false,
                      contentPadding: const EdgeInsets.symmetric(vertical: ImSpace.sm),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                  Divider(color: colors.line.withValues(alpha: 0.7), height: 0.8),
                  const SizedBox(height: ImSpace.md),
                  Text(
                    strings('albums.descriptionLabel').toUpperCase(),
                    style: ImType.eyebrow.copyWith(color: colors.inkFaint, fontSize: 9),
                  ),
                  TextField(
                    controller: _description,
                    maxLines: 3,
                    minLines: 2,
                    maxLength: 300,
                    style: ImType.body.copyWith(color: colors.inkSoft),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: strings('albums.descriptionHint'),
                      hintStyle: ImType.body.copyWith(color: colors.inkFaint),
                      filled: false,
                      contentPadding: const EdgeInsets.symmetric(vertical: ImSpace.sm),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: ImSpace.xl),
            Row(
              children: [
                Text(
                  strings('albums.pickPhotos').toUpperCase(),
                  style: ImType.eyebrow.copyWith(color: colors.inkFaint, fontSize: 9.5),
                ),
                const SizedBox(width: ImSpace.sm),
                if (_assets.isNotEmpty)
                  Text(
                    strings('albums.selectedCount', args: {'n': _assets.length}),
                    style: ImType.caption.copyWith(color: colors.sageDeep),
                  ),
                const Spacer(),
                ImPress(
                  onTap: _creating ? null : () => unawaited(_pickPhotos()),
                  borderRadius: ImRadius.brPill,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: ImSpace.sm, vertical: ImSpace.xs),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ImIcon(ImGlyph.plus, size: 13, color: colors.sageDeep),
                        const SizedBox(width: 4),
                        Text(
                          _assets.isEmpty ? strings('common.select') : strings('common.seeAll'),
                          style: ImType.caption.copyWith(color: colors.sageDeep),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: ImSpace.sm),
            if (_assets.isEmpty)
              ImPress(
                onTap: _creating ? null : () => unawaited(_pickPhotos()),
                borderRadius: BorderRadius.circular(ImRadius.lg),
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 96),
                  decoration: BoxDecoration(
                    color: colors.surface.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(ImRadius.lg),
                    border: Border.all(color: colors.line.withValues(alpha: 0.8), width: 0.8),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(color: colors.sageWash, shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: ImIcon(ImGlyph.plus, size: 18, color: colors.sageDeep),
                      ),
                      const SizedBox(height: ImSpace.sm),
                      Text(strings('albums.pickPhotosHint'), style: ImType.caption.copyWith(color: colors.inkFaint)),
                    ],
                  ),
                ),
              )
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(ImRadius.lg),
                child: GridView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 3,
                    crossAxisSpacing: 3,
                  ),
                  itemCount: _assets.length,
                  itemBuilder: (context, index) {
                    final asset = _assets.elementAt(index);
                    return GestureDetector(
                      onTap: () {
                        setState(() => _assets = {..._assets}..remove(asset));
                      },
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Thumbnail.fromAsset(asset: asset),
                          Positioned(
                            right: 4,
                            top: 4,
                            child: Container(
                              width: 20,
                              height: 20,
                              decoration: const BoxDecoration(color: Color(0x9916120C), shape: BoxShape.circle),
                              alignment: Alignment.center,
                              child: const ImIcon(ImGlyph.close, size: 10, color: Color(0xFFFFF9EE)),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
