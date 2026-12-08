import 'dart:async';
import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/imemory/data/im_footprint.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/widgets/im_footprint_map.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_photo.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';
import 'package:immich_mobile/imemory/widgets/im_sheet.dart';
import 'package:immich_mobile/providers/infrastructure/asset.provider.dart';
import 'package:immich_mobile/routing/router.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// 一个地点：城市名 + 一张代表照片。
@immutable
class ImPlace {
  const ImPlace({required this.name, required this.cover, String? label, this.region}) : label = label ?? name;

  /// 照片里记录的城市名（罗马字 / 拼音），打开地点详情、搜索都按它。
  final String name;

  /// 显示名：服务端按界面语言换成中 / 日文；取不到时就是 [name]。
  final String label;
  final ImPhotoRef cover;

  /// 所属区域（日本的都道府县、中国的地级市），地点墙按它分组；离线取不到时为 null。
  final ImPlaceRegion? region;
}

/// 地点墙的一节：[title] 是区域名，[others] 为真时是收尾的「其他地方」，两者都没有时整面墙不分组。
@immutable
class ImPlaceSection {
  const ImPlaceSection({required this.places, this.title, this.others = false});

  final String? title;
  final bool others;
  final List<ImPlace> places;
}

/// 地点墙分组：同一区域（东京都的各个区）的放在一节，节按地点数从多到少排；只有一个地点的区域
/// 都收进最后的「其他地方」，免得满屏都是只有一张卡的小节。没有一个区域凑得出两个地点时（包括离线、
/// 取不到区域时）不分组。节内保持原来的顺序。
List<ImPlaceSection> imGroupPlaces(List<ImPlace> places) {
  final groups = <String, List<ImPlace>>{};
  final names = <String, String>{};
  final rest = <ImPlace>[];
  for (final place in places) {
    final region = place.region;
    if (region == null) {
      rest.add(place);
      continue;
    }
    groups.putIfAbsent(region.key, () => []).add(place);
    names[region.key] = region.name;
  }
  final sections = <ImPlaceSection>[];
  for (final entry in groups.entries) {
    if (entry.value.length < 2) {
      rest.addAll(entry.value);
      continue;
    }
    sections.add(ImPlaceSection(title: names[entry.key], places: entry.value));
  }
  if (sections.isEmpty) {
    return [ImPlaceSection(places: places)];
  }
  sections.sort((a, b) {
    final bySize = b.places.length.compareTo(a.places.length);
    return bySize != 0 ? bySize : a.title!.compareTo(b.title!);
  });
  if (rest.isNotEmpty) {
    // 保持原来的先后：rest 里先是没有区域的、再是单张卡的区域，按原列表重新排一次。
    final order = {for (var i = 0; i < places.length; i++) places[i]: i};
    rest.sort((a, b) => order[a]!.compareTo(order[b]!));
    sections.add(ImPlaceSection(places: rest, others: true));
  }
  return sections;
}

/// 生产环境的地点页：数据来自上游 `placesProvider`，点开进入上游地点详情（已换 iMemory 页头）。
///
/// 地图入口在足迹星图上（「看地图」）：完整地图以「我现在在哪儿」为初始位置。进页面就在后台
/// 取当前定位（第一次会弹系统授权），等用户点进地图时通常已经拿到；没有权限、定位关闭或超时，
/// 就退回调用方给的位置，由上游地图页自己决定初始视野。
class ImPlacesPage extends ConsumerStatefulWidget {
  const ImPlacesPage({super.key, this.currentLocation});

  final LatLng? currentLocation;

  @override
  ConsumerState<ImPlacesPage> createState() => _ImPlacesPageState();
}

class _ImPlacesPageState extends ConsumerState<ImPlacesPage> {
  LatLng? _here;

  @override
  void initState() {
    super.initState();
    unawaited(_locate());
  }

  Future<void> _locate() async {
    final position = await imCurrentPosition();
    if (!mounted) {
      return;
    }
    setState(() => _here = position == null ? null : LatLng(position.latitude, position.longitude));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(placesProvider);
    final footprint = ref.watch(imFootprintProvider(Localizations.localeOf(context).toLanguageTag())).valueOrNull;
    final labels = footprint?.placeNames ?? const <String, String>{};
    final regions = footprint?.placeRegions ?? const <String, ImPlaceRegion>{};
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    final places = async.valueOrNull
        ?.map(
          (place) => ImPlace(
            name: place.$1,
            label: labels[place.$1],
            region: regions[place.$1],
            cover: ImPhotoRef(id: place.$2, remoteId: place.$2, createdAt: epoch),
          ),
        )
        .toList(growable: false);
    final mapLocation = _here ?? widget.currentLocation;
    return ImPlacesScreen(
      places: places ?? const [],
      loading: async.isLoading && !async.hasValue,
      failed: async.hasError && !async.hasValue,
      onRetry: () => ref.invalidate(placesProvider),
      onOpenPlace: (place) => unawaited(context.pushRoute(PlaceDetailRoute(place: place.name))),
      onOpenCity: (name) => unawaited(context.pushRoute(PlaceDetailRoute(place: name))),
      onOpenMap: () => unawaited(context.pushRoute(MapRoute(initialLocation: mapLocation))),
      footprint: footprint?.regions ?? const [],
    );
  }
}

/// 取当前位置，用于给地图一个「从这里看起」的中心。
///
/// 与上游 `MapUtils.checkPermAndGetLocation` 不同：不弹自定义说明框、被永久拒绝时也不跳系统
/// 设置——地点页只是想借个初始位置，拿不到就安静地退回默认中心。上一次的已知位置只在
/// 10 分钟内才直接用（人可能已经换了城市）；否则实时定位，最多等 5 秒，失败再退回旧位置。
Future<Position?> imCurrentPosition() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return null;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      return null;
    }
    Position? last;
    try {
      last = await Geolocator.getLastKnownPosition();
    } catch (_) {
      last = null;
    }
    if (last != null && DateTime.now().difference(last.timestamp) < imFreshLocation) {
      return last;
    }
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 5)),
      );
    } catch (_) {
      return last;
    }
  } catch (_) {
    return null;
  }
}

/// 上一次已知位置在这个时长内才视为「现在的位置」。
const imFreshLocation = Duration(minutes: 10);

/// 纯 UI：搜索框、地图卡、地点墙。截图与测试直接实例化，地图可以换成占位。
class ImPlacesScreen extends StatefulWidget {
  const ImPlacesScreen({
    super.key,
    required this.places,
    this.loading = false,
    this.failed = false,
    this.footprint = const [],
    this.onOpenPlace,
    this.onOpenCity,
    this.onOpenMap,
    this.onRetry,
    this.onBack,
  });

  final List<ImPlace> places;
  final bool loading;
  final bool failed;

  /// 足迹星图的数据（按第一次到访先后）；不到两座城市时星图不显示。
  final List<ImFootprintCity> footprint;
  final ValueChanged<ImPlace>? onOpenPlace;

  /// 按城市名打开地点详情（星图上的邮戳用）。
  final ValueChanged<String>? onOpenCity;
  final VoidCallback? onOpenMap;
  final VoidCallback? onRetry;
  final VoidCallback? onBack;

  @override
  State<ImPlacesScreen> createState() => _ImPlacesScreenState();
}

class _ImPlacesScreenState extends State<ImPlacesScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// 点足迹上的区域：只有一个地点就直接打开；多个时（东京都的各个区）弹出列表再选。
  void _openRegion(BuildContext context, ImFootprintCity region) {
    final open = widget.onOpenCity;
    if (open == null) {
      return;
    }
    if (region.places.length <= 1) {
      open(region.places.firstOrNull?.city ?? region.name);
      return;
    }
    unawaited(
      showImSheet<void>(
        context: context,
        builder: (sheetContext) => _RegionSheet(
          region: region,
          onOpen: (city) {
            Navigator.of(sheetContext).pop();
            open(city);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final query = _query.trim().toLowerCase();
    final filtered = query.isEmpty
        ? widget.places
        : widget.places
              .where((place) => place.name.toLowerCase().contains(query) || place.label.toLowerCase().contains(query))
              .toList(growable: false);
    // 搜索结果不分组：要找的就是那一个地方。
    final sections = query.isEmpty ? imGroupPlaces(filtered) : [ImPlaceSection(places: filtered)];

    return ImPage(
      title: strings('places.title'),
      eyebrow: 'iMemory · Places',
      subtitle: widget.places.isEmpty ? null : '${widget.places.length}',
      accent: ImWashAccent.terracotta,
      onBack: widget.onBack,
      child: ImScrollFade(
        leading: 12,
        trailing: 0,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.lg),
              sliver: SliverToBoxAdapter(
                child: TextField(
                  controller: _search,
                  onChanged: (value) => setState(() => _query = value),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: strings('places.search'),
                    prefixIcon: Padding(
                      padding: const EdgeInsets.only(left: ImSpace.lg, right: ImSpace.sm),
                      child: ImIcon(ImGlyph.lens, size: 18, color: colors.inkFaint),
                    ),
                    prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                            icon: ImIcon(ImGlyph.close, size: 16, color: colors.inkFaint),
                          ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    border: OutlineInputBorder(
                      borderRadius: ImRadius.brPill,
                      borderSide: BorderSide(color: colors.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: ImRadius.brPill,
                      borderSide: BorderSide(color: colors.line),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: ImRadius.brPill,
                      borderSide: BorderSide(color: colors.sage, width: 1.4),
                    ),
                  ),
                ),
              ),
            ),
            // 地图入口在足迹星图的「看地图」上；城市还不到两座、星图不显示时，留一行入口。
            if (query.isEmpty && widget.footprint.length < 2 && widget.onOpenMap != null)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.xl),
                sliver: SliverToBoxAdapter(child: _MapLink(onOpen: widget.onOpenMap!)),
              ),
            if (query.isEmpty && widget.footprint.length >= 2)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.xxl),
                sliver: SliverToBoxAdapter(
                  child: ImFootprintMap(
                    cities: widget.footprint,
                    onOpenMap: widget.onOpenMap,
                    // 直接按城市名打开：星图是实时的，可能出现地点列表还没刷新到的新城市。
                    onOpenRegion: (region) => _openRegion(context, region),
                  ),
                ),
              ),
            if (widget.loading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(ImSpace.huge),
                  child: Center(child: ImSpinner()),
                ),
              )
            else if (widget.failed)
              SliverToBoxAdapter(child: ImRetryState(onRetry: widget.onRetry ?? () {}))
            else if (filtered.isEmpty)
              SliverToBoxAdapter(
                child: ImEmptyState(
                  icon: ImGlyph.pin,
                  title: strings(widget.places.isEmpty ? 'places.empty' : 'places.noMatch'),
                  body: widget.places.isEmpty ? strings('places.emptyBody') : null,
                  compact: true,
                ),
              )
            else ...[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.md),
                sliver: SliverToBoxAdapter(
                  child: ImSectionLabel(
                    title: strings(query.isEmpty ? 'places.all' : 'places.results'),
                    count: '${filtered.length}',
                  ),
                ),
              ),
              for (final (s, section) in sections.indexed) ...[
                if (section.title != null || section.others)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      ImSpace.page,
                      s == 0 ? ImSpace.xs : ImSpace.xl,
                      ImSpace.page,
                      ImSpace.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _RegionHeader(
                        title: section.title ?? strings('places.others'),
                        count: section.places.length,
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, s == sections.length - 1 ? 120 : 0),
                  sliver: SliverGrid.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: ImSpace.md,
                      crossAxisSpacing: ImSpace.md,
                      childAspectRatio: 0.92,
                    ),
                    itemCount: section.places.length,
                    itemBuilder: (context, index) {
                      final place = section.places[index];
                      return ImReveal(
                        index: math.min(index + s, 8),
                        child: _PlaceCard(place: place, onTap: () => widget.onOpenPlace?.call(place)),
                      );
                    },
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// 地点墙里一节的小标题：区域名 + 地点数，比「去过的地方」那一级轻一档、不带分隔线。
class _RegionHeader extends StatelessWidget {
  const _RegionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Row(
      children: [
        ImIcon(ImGlyph.pin, size: 13, color: colors.terracotta),
        const SizedBox(width: ImSpace.xs),
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ImType.headline.copyWith(color: colors.inkSoft, fontSize: 13.5),
          ),
        ),
        const SizedBox(width: ImSpace.sm),
        Text('$count', style: ImType.caption.copyWith(color: colors.inkFaint)),
      ],
    );
  }
}

/// 没有足迹星图时的地图入口：一行纸签。
class _MapLink extends StatelessWidget {
  const _MapLink({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return ImPress(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(ImRadius.lg),
      child: ImPaper(
        padding: const EdgeInsets.fromLTRB(ImSpace.lg, ImSpace.md, ImSpace.md, ImSpace.md),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: colors.sageWash, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: ImIcon(ImGlyph.globe, size: 18, color: colors.sageDeep),
            ),
            const SizedBox(width: ImSpace.md),
            Expanded(
              child: Text(strings('places.map'), style: ImType.headline.copyWith(color: colors.ink, fontSize: 15)),
            ),
            ImIcon(ImGlyph.arrowUpRight, size: 16, color: colors.inkSoft),
          ],
        ),
      ),
    );
  }
}

class _PlaceCard extends StatelessWidget {
  const _PlaceCard({required this.place, this.onTap});

  final ImPlace place;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return ImPress(
      onTap: onTap,
      borderRadius: BorderRadius.circular(ImRadius.md),
      child: Container(
        padding: const EdgeInsets.fromLTRB(5, 5, 5, 0),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(ImRadius.md),
          border: Border.all(color: colors.line.withValues(alpha: 0.75), width: 0.8),
          boxShadow: ImShadow.warm(colors.shadow),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ImPhoto(photo: place.cover, radius: ImRadius.md - 5, hero: false),
            ),
            SizedBox(
              height: 40,
              child: Row(
                children: [
                  const SizedBox(width: 6),
                  ImIcon(ImGlyph.pin, size: 13, color: colors.terracotta),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      place.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ImType.headline.copyWith(color: colors.ink, fontSize: 14.5),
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
}

/// 一个足迹区域里的地点列表：名字、张数，照片多的在前。
class _RegionSheet extends StatelessWidget {
  const _RegionSheet({required this.region, required this.onOpen});

  final ImFootprintCity region;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ImSheetHeader(
          title: region.name,
          subtitle: strings('footprint.regionCaption', args: {'places': region.places.length, 'photos': region.count}),
        ),
        Flexible(
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: region.places.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final place = region.places[index];
              return ImPress(
                onTap: () => onOpen(place.city),
                pressedScale: 0.99,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: ImSpace.md),
                  child: Row(
                    children: [
                      ImIcon(ImGlyph.pin, size: 16, color: colors.terracotta),
                      const SizedBox(width: ImSpace.sm),
                      Expanded(
                        child: Text(
                          place.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ImType.body.copyWith(color: colors.ink),
                        ),
                      ),
                      Text(
                        strings('common.photos', args: {'n': place.count}),
                        style: ImType.caption.copyWith(color: colors.inkFaint),
                      ),
                      const SizedBox(width: ImSpace.xs),
                      ImIcon(ImGlyph.chevronRight, size: 14, color: colors.inkFaint),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
