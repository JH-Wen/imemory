import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:immich_mobile/imemory/pages/places/im_places_page.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// iMemory 的地点页：地图卡 + 地点墙。路由名与参数保持不变。
@RoutePage()
class PlacePage extends StatelessWidget {
  const PlacePage({super.key, this.currentLocation});

  final LatLng? currentLocation;

  @override
  Widget build(BuildContext context) => ImPlacesPage(currentLocation: currentLocation);
}
