import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

class RouteResult {
  const RouteResult({required this.distanceM, required this.timeS, required this.points});
  final double distanceM;
  final double timeS;
  final List<LatLng> points;
}

class PlaceResult {
  const PlaceResult(this.label, this.point);
  final String label;
  final LatLng point;
}

enum TravelMode {
  drive('drive', 'Drive'),
  walk('walk', 'Walk'),
  bicycle('bicycle', 'Cycle');

  const TravelMode(this.wire, this.label);
  final String wire;
  final String label;
}

/// Maps, routes and geocoding all go through the geoapify-proxy edge function,
/// so the Geoapify key never reaches the phone.
class GeoService {
  GeoService(this._client);
  final SupabaseClient _client;

  static final LatLng malawiCenter = LatLng(-13.9626, 33.7741);

  String get tileTemplate => '${AppConfig.functionsUrl}/geoapify-proxy?t=tile&z={z}&x={x}&y={y}';

  Map<String, String> get tileHeaders => {
        'apikey': AppConfig.supabaseAnonKey,
        'Authorization': 'Bearer ${_client.auth.currentSession?.accessToken ?? AppConfig.supabaseAnonKey}',
      };

  TileLayer tileLayer() => TileLayer(
        urlTemplate: tileTemplate,
        userAgentPackageName: 'com.mtechsystems.unishop',
        maxNativeZoom: 18,
        tileProvider: NetworkTileProvider(headers: tileHeaders),
      );

  Future<RouteResult?> route(LatLng from, LatLng to, TravelMode mode) async {
    final res = await _client.functions.invoke(
      'geoapify-proxy',
      method: HttpMethod.get,
      queryParameters: {
        't': 'route',
        'from': '${from.latitude},${from.longitude}',
        'to': '${to.latitude},${to.longitude}',
        'mode': mode.wire,
      },
    );
    final d = res.data;
    if (d is! Map || d['points'] is! List) return null;
    return RouteResult(
      distanceM: (d['distance_m'] as num?)?.toDouble() ?? 0,
      timeS: (d['time_s'] as num?)?.toDouble() ?? 0,
      points: (d['points'] as List).map((p) => LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble())).toList(),
    );
  }

  Future<List<PlaceResult>> search(String text) async {
    final res = await _client.functions.invoke(
      'geoapify-proxy',
      method: HttpMethod.get,
      queryParameters: {'t': 'geocode', 'text': text},
    );
    final d = res.data;
    if (d is! Map || d['results'] is! List) return const [];
    return (d['results'] as List)
        .map((r) => PlaceResult(r['label'] as String? ?? 'Place', LatLng((r['lat'] as num).toDouble(), (r['lon'] as num).toDouble())))
        .toList();
  }

  Future<String?> reverse(LatLng p) async {
    final res = await _client.functions.invoke(
      'geoapify-proxy',
      method: HttpMethod.get,
      queryParameters: {'t': 'reverse', 'lat': '${p.latitude}', 'lon': '${p.longitude}'},
    );
    final d = res.data;
    return d is Map ? d['label'] as String? : null;
  }

  /// Returns null when location is off or permission is denied, so callers can fall back.
  Future<LatLng?> currentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 10)),
      );
      return LatLng(pos.latitude, pos.longitude);
    } catch (_) {
      return null;
    }
  }
}
