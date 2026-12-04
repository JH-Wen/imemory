import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_format.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_photo_mosaic.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';
import 'package:immich_mobile/presentation/widgets/images/remote_image_provider.dart';
import 'package:immich_mobile/utils/image_url_builder.dart';

/// 人物墙：熟悉的人按名字排成一格一格的肖像，没有名字的排在最后。
class ImPeoplePage extends StatefulWidget {
  const ImPeoplePage({super.key, required this.people, this.loading = false, this.onOpenPerson});

  final List<ImPersonRef> people;
  final bool loading;
  final ValueChanged<ImPersonRef>? onOpenPerson;

  @override
  State<ImPeoplePage> createState() => _ImPeoplePageState();
}

class _ImPeoplePageState extends State<ImPeoplePage> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = ImStrings.of(context);
    final filtered = _query.isEmpty
        ? widget.people
        : widget.people
              .where((person) => person.name.toLowerCase().contains(_query.toLowerCase()))
              .toList(growable: false);

    return ImPage(
      title: strings('people.title'),
      eyebrow: 'iMEMORY · PEOPLE',
      subtitle: widget.people.isEmpty ? null : '${widget.people.length}',
      padding: false,
      child: ImScrollFade(
        leading: 8,
        trailing: 0,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.lg),
                child: _PeopleSearch(
                  controller: _controller,
                  hint: strings('people.search'),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
            ),
            if (widget.loading && widget.people.isEmpty)
              const SliverFillRemaining(hasScrollBody: false, child: Center(child: ImSpinner(size: 22)))
            else if (filtered.isEmpty)
              SliverFillRemaining(hasScrollBody: false, child: _PeopleEmpty(searching: _query.isNotEmpty))
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: ImSpace.lg),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: ImSpace.sm,
                    mainAxisSpacing: ImSpace.xl,
                    childAspectRatio: 0.72,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) => ImReveal(
                    index: index,
                    child: _PersonTile(
                      person: filtered[index],
                      onTap: () => widget.onOpenPerson?.call(filtered[index]),
                    ),
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ),
      ),
    );
  }
}

class _PeopleSearch extends StatelessWidget {
  const _PeopleSearch({required this.controller, required this.hint, required this.onChanged});

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: ImSpace.lg),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(ImRadius.pill),
        border: Border.all(color: colors.line.withValues(alpha: 0.8), width: 0.8),
      ),
      child: Row(
        children: [
          ImIcon(ImGlyph.lens, size: 17, color: colors.inkFaint),
          const SizedBox(width: ImSpace.sm),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              decoration: InputDecoration(
                hintText: hint,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: EdgeInsets.zero,
                hintStyle: ImType.bodySmall.copyWith(color: colors.inkFaint),
              ),
              style: ImType.bodySmall.copyWith(color: colors.ink),
            ),
          ),
          if (controller.text.isNotEmpty)
            GestureDetector(
              onTap: () {
                controller.clear();
                onChanged('');
              },
              child: ImIcon(ImGlyph.close, size: 15, color: colors.inkFaint),
            ),
        ],
      ),
    );
  }
}

class _PersonTile extends StatelessWidget {
  const _PersonTile({required this.person, this.onTap});

  final ImPersonRef person;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return ImPress(
      onTap: onTap,
      borderRadius: ImRadius.brLg,
      pressedScale: 0.95,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ImPersonPortrait(person: person, size: 84),
          const SizedBox(height: ImSpace.md),
          Text(
            person.name.isEmpty ? strings('people.unnamed') : person.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: ImType.title.copyWith(color: person.name.isEmpty ? colors.sageDeep : colors.ink, fontSize: 14),
          ),
          if (person.photoCount != null) ...[
            const SizedBox(height: 2),
            Text(
              strings('people.count', args: {'n': person.photoCount!}),
              style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 9),
            ),
          ],
        ],
      ),
    );
  }
}

/// 人物肖像：一圈暖色细环、纸白间隔，失败或没有图时用名字首字。
class ImPersonPortrait extends StatelessWidget {
  const ImPersonPortrait({super.key, required this.person, this.size = 84});

  final ImPersonRef person;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final image =
        person.image ??
        (person.id.isEmpty
            ? null
            : RemoteImageProvider(url: getFaceThumbnailUrl(person.id, updatedAt: person.updatedAt)));
    return Container(
      width: size + 8,
      height: size + 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.sage.withValues(alpha: 0.55), colors.gold.withValues(alpha: 0.55)],
        ),
      ),
      padding: const EdgeInsets.all(2.5),
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(shape: BoxShape.circle, color: colors.canvas),
        child: ClipOval(
          child: SizedBox.square(
            dimension: size,
            child: image == null
                ? _Initial(name: person.name)
                : Image(
                    image: image,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (context, error, stack) => _Initial(name: person.name),
                  ),
          ),
        ),
      ),
    );
  }
}

class _Initial extends StatelessWidget {
  const _Initial({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return ColoredBox(
      color: colors.sageWash,
      child: Center(
        child: Text(
          name.isEmpty ? '·' : name.characters.first,
          style: ImType.title.copyWith(color: colors.sageDeep, fontSize: 26),
        ),
      ),
    );
  }
}

class _PeopleEmpty extends StatelessWidget {
  const _PeopleEmpty({this.searching = false});

  final bool searching;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(ImSpace.xxxl, ImSpace.md, ImSpace.xxxl, 100),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: Image.asset(
              'assets/imemory/illustrations/empty_people.webp',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
          ),
          const SizedBox(height: ImSpace.xxl),
          Text(
            searching ? strings('search.emptyTitle') : strings('people.emptyTitle'),
            style: ImType.title.copyWith(color: colors.ink),
          ),
          const SizedBox(height: ImSpace.sm),
          Text(
            searching ? strings('search.emptyBody') : strings('people.emptyBody'),
            textAlign: TextAlign.center,
            style: ImType.bodySmall.copyWith(color: colors.inkFaint),
          ),
        ],
      ),
    );
  }
}

/// 人物详情：一张大肖像作为页首，下面是这个人的全部瞬间。
class ImPersonDetailPage extends StatelessWidget {
  const ImPersonDetailPage({
    super.key,
    required this.person,
    required this.photos,
    this.total,
    this.loading = false,
    this.loadingMore = false,
    this.loadFailed = false,
    this.onLoadMore,
    this.onRetry,
    this.onBack,
    this.onOpenPhotos,
  });

  final ImPersonRef person;
  final List<ImPhotoRef> photos;
  final int? total;
  final bool loading;
  final bool loadingMore;

  /// 首屏读取失败：显示重试，而不是把有照片的人物画成空。
  final bool loadFailed;
  final VoidCallback? onLoadMore;
  final VoidCallback? onRetry;
  final VoidCallback? onBack;
  final void Function(List<ImPhotoRef> photos, int index)? onOpenPhotos;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final count = total ?? photos.length;
    final chunks = imPhotoChunks(photos).toList(growable: false);
    return ImPage(
      title: person.name.isEmpty ? strings('people.unnamed') : person.name,
      eyebrow: 'iMEMORY · PERSON',
      subtitle: count == 0 ? null : '$count',
      onBack: onBack,
      padding: false,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.extentAfter < 600) {
            onLoadMore?.call();
          }
          return false;
        },
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.xl),
                child: Row(
                  children: [
                    ImPersonPortrait(person: person, size: 104),
                    const SizedBox(width: ImSpace.xl),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(strings('people.subtitle'), style: ImType.bodySmall.copyWith(color: colors.inkFaint)),
                          const SizedBox(height: ImSpace.sm),
                          if (person.birthDate != null)
                            Text(
                              imRelativeDay(context, person.birthDate!, includeYear: true),
                              style: ImType.caption.copyWith(color: colors.inkSoft),
                            ),
                          const SizedBox(height: ImSpace.sm),
                          Text(
                            strings('people.count', args: {'n': count}),
                            style: ImType.caption.copyWith(color: colors.inkFaint),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (loading && photos.isEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(ImSpace.huge),
                  child: Center(child: ImSpinner()),
                ),
              )
            else if (photos.isEmpty && loadFailed)
              SliverFillRemaining(hasScrollBody: false, child: ImRetryState(onRetry: onRetry ?? () {}))
            else if (photos.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 80),
                  child: Center(
                    child: Text(strings('common.empty'), style: ImType.bodySmall.copyWith(color: colors.inkFaint)),
                  ),
                ),
              )
            else
              SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final (start, chunk) = chunks[index];
                  return ImPhotoMosaic(photos: chunk, onOpen: (i) => onOpenPhotos?.call(photos, start + i));
                }, childCount: chunks.length),
              ),
            if (loadingMore)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: ImSpace.xl),
                  child: Center(child: ImSpinner(size: 16)),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ),
      ),
    );
  }
}
