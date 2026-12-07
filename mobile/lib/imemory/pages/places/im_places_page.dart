import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/imemory/data/im_footprint.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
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
import 'package:immich_mobile/widgets/map/map_thumbnail.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// 一个地点：城市名 + 一张代表照片。
@immutable
class ImPlace {
  const ImPlace({required this.name, required this.cover});

  final String name;
  final ImPhotoRef cover;
}

/// 生产环境的地点页：数据来自上游 `placesProvider`，点开进入上游地点详情（已换 iMemory 页头）。
///
/// 地图卡以「我现在在哪儿」为中心：进页面就取当前定位（第一次会弹系统授权），拿到之前
/// 地图卡显示一张等待的纸面，而不是先跳到一个默认地点再挪过来。没有权限、定位关闭或
/// 超时，就退回调用方给的位置。
class ImPlacesPage extends ConsumerStatefulWidget {
  const ImPlacesPage({super.key, this.currentLocation});

  final LatLng? currentLocation;

  @override
  ConsumerState<ImPlacesPage> createState() => _ImPlacesPageState();
}

class _ImPlacesPageState extends ConsumerState<ImPlacesPage> {
  /// 上游没有定位时用的默认中心（与上游地点页一致）。
  static const _fallback = LatLng(21.44950, -157.91959);

  LatLng? _here;
  bool _locating = true;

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
    setState(() {
      _here = position == null ? null : LatLng(position.latitude, position.longitude);
      _locating = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(placesProvider);
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    final places = async.valueOrNull
        ?.map(
          (place) => ImPlace(
            name: place.$1,
            cover: ImPhotoRef(id: place.$2, remoteId: place.$2, createdAt: epoch),
          ),
        )
        .toList(growable: false);
    final here = _here;
    final centre = here ?? widget.currentLocation ?? _fallback;
    final mapLocation = here ?? widget.currentLocation;
    return ImPlacesScreen(
      places: places ?? const [],
      loading: async.isLoading && !async.hasValue,
      failed: async.hasError && !async.hasValue,
      onRetry: () => ref.invalidate(placesProvider),
      onOpenPlace: (place) => unawaited(context.pushRoute(PlaceDetailRoute(place: place.name))),
      onOpenCity: (name) => unawaited(context.pushRoute(PlaceDetailRoute(place: name))),
      onOpenMap: () => unawaited(context.pushRoute(MapRoute(initialLocation: mapLocation))),
      mapLocating: _locating,
      footprint: ref.watch(imFootprintProvider).valueOrNull ?? const [],
      map: _locating
          ? null
          : LayoutBuilder(
              // MapThumbnail 默认只有 100×100，必须把卡片的实际尺寸传进去。
              builder: (context, constraints) => MapThumbnail(
                // 中心变了要重建地图：MapLibre 只在创建时读取初始相机位置。
                key: ValueKey(centre),
                centre: centre,
                zoom: here == null ? 6 : 11,
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                showMarkerPin: here != null,
                showAttribution: false,
                themeMode: context.im.brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
                onTap: (_, _) => context.pushRoute(MapRoute(initialLocation: mapLocation)),
              ),
            ),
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
    this.map,
    this.mapLocating = false,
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
  final Widget? map;

  /// 正在取当前定位：地图卡先显示等待的纸面。
  final bool mapLocating;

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

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final query = _query.trim().toLowerCase();
    final filtered = query.isEmpty
        ? widget.places
        : widget.places.where((place) => place.name.toLowerCase().contains(query)).toList(growable: false);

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
            if (query.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.xxl),
                sliver: SliverToBoxAdapter(
                  child: _MapCard(map: widget.map, locating: widget.mapLocating, onOpen: widget.onOpenMap),
                ),
              ),
            if (query.isEmpty && widget.footprint.length >= 2)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.xxl),
                sliver: SliverToBoxAdapter(
                  child: ImFootprintMap(
                    cities: widget.footprint,
                    onOpenMap: widget.onOpenMap,
                    // 直接按城市名打开：星图是实时的，可能出现地点列表还没刷新到的新城市。
                    onOpenCity: widget.onOpenCity,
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
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, 120),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: ImSpace.md,
                    crossAxisSpacing: ImSpace.md,
                    childAspectRatio: 0.92,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final place = filtered[index];
                    return ImReveal(
                      index: index < 8 ? index : 8,
                      child: _PlaceCard(place: place, onTap: () => widget.onOpenPlace?.call(place)),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MapCard extends StatelessWidget {
  const _MapCard({this.map, this.locating = false, this.onOpen});

  final Widget? map;
  final bool locating;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return ImPaper(
      padding: const EdgeInsets.all(5),
      radius: ImRadius.lg,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(ImRadius.lg - 5),
        child: SizedBox(
          height: 168,
          child: Stack(
            fit: StackFit.expand,
            children: [
              map ?? _Locating(active: locating),
              // 地图本身会吃掉点击；整卡再盖一层，保证点哪里都能打开完整地图。
              Positioned.fill(
                child: ImPress(onTap: onOpen, pressedScale: 0.99, child: const SizedBox.expand()),
              ),
              Positioned(
                left: ImSpace.md,
                bottom: ImSpace.md,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(ImSpace.md, 7, ImSpace.md, 7),
                    decoration: BoxDecoration(
                      color: colors.surface.withValues(alpha: 0.92),
                      borderRadius: ImRadius.brPill,
                      border: Border.all(color: colors.line.withValues(alpha: 0.7), width: 0.8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ImIcon(ImGlyph.globe, size: 14, color: colors.sageDeep),
                        const SizedBox(width: 6),
                        Text(
                          strings(locating ? 'places.locating' : 'places.map'),
                          style: ImType.label.copyWith(color: colors.ink, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 4),
                        ImIcon(ImGlyph.arrowUpRight, size: 13, color: colors.inkSoft),
                      ],
                    ),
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
                      place.name,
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

/// 等待定位时的地图卡：淡色纸面上一圈慢慢扩散的定位环。
class _Locating extends StatelessWidget {
  const _Locating({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return ColoredBox(
      color: colors.surfaceMuted,
      child: Center(
        child: active && !ImMotion.reduced(context)
            ? ImBreath(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: colors.sageWash,
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.sage.withValues(alpha: 0.35), width: 1),
                  ),
                  alignment: Alignment.center,
                  child: ImIcon(ImGlyph.pin, size: 22, color: colors.sageDeep),
                ),
              )
            : ImIcon(ImGlyph.globe, size: 30, color: colors.inkFaint),
      ),
    );
  }
}
