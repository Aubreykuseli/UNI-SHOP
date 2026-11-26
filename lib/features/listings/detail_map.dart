import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/di/service_locator.dart';
import '../../core/services/analytics_service.dart';
import '../../core/services/geo_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/utils/formatters.dart';

/// Seller pin always; buyer pin, route line, distance and ETA once the buyer
/// allows location. If location is denied, the map still works with the seller pin.
class DetailMapSection extends StatefulWidget {
  const DetailMapSection({super.key, required this.listingId, required this.seller, this.label});
  final String listingId;
  final LatLng seller;
  final String? label;

  @override
  State<DetailMapSection> createState() => _DetailMapSectionState();
}

class _DetailMapSectionState extends State<DetailMapSection> {
  final _geo = locator<GeoService>();
  final _map = MapController();
  LatLng? _me;
  RouteResult? _route;
  TravelMode _mode = TravelMode.walk;
  bool _busy = false;
  String? _note;
  bool _opened = false;

  Future<void> _showRoute() async {
    if (!_opened) {
      _opened = true;
      locator<AnalyticsService>().track(widget.listingId, 'map_open');
    }
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      _me ??= await _geo.currentPosition();
      if (_me == null) {
        setState(() => _note = 'Location is off or not allowed, so we cannot draw a route. You can still see where the seller is.');
        return;
      }
      final r = await _geo.route(_me!, widget.seller, _mode);
      if (!mounted) return;
      if (r == null) {
        setState(() => _note = 'No route found for this travel mode.');
        return;
      }
      setState(() => _route = r);
      _map.fitCamera(CameraFit.coordinates(coordinates: [..._route!.points, _me!, widget.seller], padding: const EdgeInsets.all(48), maxZoom: 17));
    } catch (_) {
      if (mounted) setState(() => _note = 'We could not load the route. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setMode(TravelMode m) async {
    if (m == _mode) return;
    Haptic.toggle();
    setState(() => _mode = m);
    if (_me != null) await _showRoute();
  }

  void _zoom(double delta) {
    final cam = _map.camera;
    _map.move(cam.center, (cam.zoom + delta).clamp(3, 18));
  }

  Marker _pin(LatLng at, Color color, String icon) => Marker(
        point: at,
        width: 44,
        height: 44,
        alignment: Alignment.topCenter,
        child: AppIcon(icon, size: 40, color: color, filled: icon == AppIcons.mapPin),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Where to meet', style: context.text.titleLarge),
        if (widget.label != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(widget.label!, style: context.text.bodyMedium?.copyWith(color: p.muted))),
        const SizedBox(height: Space.md),
        ClipRRect(
          borderRadius: Radii.rMd,
          child: SizedBox(
            height: 260,
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _map,
                  options: MapOptions(initialCenter: widget.seller, initialZoom: 15, minZoom: 3, maxZoom: 18),
                  children: [
                    _geo.tileLayer(),
                    if (_route != null) PolylineLayer(polylines: [Polyline(points: _route!.points, strokeWidth: 5, color: Brand.orange)]),
                    MarkerLayer(markers: [
                      _pin(widget.seller, Brand.orange, AppIcons.mapPin),
                      if (_me != null) _pin(_me!, Brand.navy, AppIcons.mapPin),
                    ]),
                  ],
                ),
                Positioned(
                  right: Space.sm,
                  top: Space.sm,
                  child: Column(children: [
                    _MapButton(icon: AppIcons.plus, label: 'Zoom in', onTap: () => _zoom(1)),
                    const SizedBox(height: Space.xs),
                    _MapButton(icon: AppIcons.minus, label: 'Zoom out', onTap: () => _zoom(-1)),
                  ]),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.md),
        if (_route != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: Row(children: [
              AppIcon(AppIcons.clock, size: 18, color: p.primary),
              const SizedBox(width: Space.sm),
              Text('${formatDuration(_route!.timeS)} (${_mode.label.toLowerCase()})', style: context.text.titleMedium),
              const SizedBox(width: Space.lg),
              AppIcon(AppIcons.mapPin, size: 18, color: p.primary),
              const SizedBox(width: Space.sm),
              Text(formatDistance(_route!.distanceM), style: context.text.titleMedium),
            ]),
          ),
        Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
          for (final m in TravelMode.values)
            ChoiceChip(
              label: Text(m.label),
              selected: _mode == m,
              onSelected: _busy ? null : (_) => _setMode(m),
              selectedColor: p.primary,
              labelStyle: context.text.labelMedium?.copyWith(color: _mode == m ? p.onPrimary : p.ink),
              showCheckmark: false,
              side: BorderSide(color: _mode == m ? p.primary : p.border),
              shape: RoundedRectangleBorder(borderRadius: Radii.rSm),
            ),
        ]),
        const SizedBox(height: Space.md),
        AppButton(
          label: _route == null ? 'Show route and travel time' : 'Update route',
          variant: AppButtonVariant.outlined,
          loading: _busy,
          leading: AppIcon(AppIcons.locate, size: 18, color: p.ink),
          onPressed: _showRoute,
        ),
        if (_note != null) ...[const SizedBox(height: Space.md), Text(_note!, style: context.text.bodySmall?.copyWith(color: p.muted))],
      ],
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({required this.icon, required this.label, required this.onTap});
  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(borderRadius: Radii.rSm, side: BorderSide(color: p.border)),
        child: InkWell(
          borderRadius: Radii.rSm,
          onTap: () {
            Haptic.tap();
            onTap();
          },
          child: SizedBox(height: 44, width: 44, child: Center(child: AppIcon(icon, size: 22, color: p.ink))),
        ),
      ),
    );
  }
}
