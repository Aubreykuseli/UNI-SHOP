import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/di/service_locator.dart';
import '../../core/services/geo_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/utils/errors.dart';
import '../../core/ui/app_scaffold.dart';

class PickedLocation {
  const PickedLocation(this.point, this.label);
  final LatLng point;
  final String? label;
}

/// Tap the map to drop a pin, or search a place or use your location.
class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({super.key, this.initial});
  final LatLng? initial;

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  final _geo = locator<GeoService>();
  final _map = MapController();
  final _query = TextEditingController();
  LatLng? _pin;
  String? _label;
  List<PlaceResult> _results = const [];
  bool _busy = false;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _pin = widget.initial;
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _setPin(LatLng p, {String? label, bool move = false}) async {
    setState(() {
      _pin = p;
      _label = label;
      _results = const [];
    });
    if (move) _map.move(p, 16);
    if (label == null) {
      try {
        final l = await _geo.reverse(p);
        if (mounted && _pin == p) setState(() => _label = l);
      } catch (_) {/* label is optional */}
    }
  }

  Future<void> _search() async {
    final text = _query.text.trim();
    if (text.length < 2) return;
    FocusScope.of(context).unfocus();
    setState(() => _searching = true);
    try {
      final r = await _geo.search(text);
      if (!mounted) return;
      setState(() => _results = r);
      if (r.isEmpty) showAppSnack(context, 'No places found. Try a different name.', isError: true);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _useMyLocation() async {
    setState(() => _busy = true);
    final me = await _geo.currentPosition();
    if (!mounted) return;
    setState(() => _busy = false);
    if (me == null) {
      showAppSnack(context, 'Location is off or not allowed. Search for a place or tap the map instead.', isError: true);
      return;
    }
    await _setPin(me, move: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppScaffold(
      appBar: AppBar(
        title: Text('Choose meeting spot', style: context.text.titleLarge),
        leading: IconButton(tooltip: 'Back', onPressed: () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(Space.md),
          child: TextField(
            controller: _query,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              hintText: 'Search a place in Malawi',
              prefixIcon: Padding(padding: const EdgeInsets.all(Space.md + 2), child: AppIcon(AppIcons.search, size: 20, color: p.muted)),
              suffixIcon: _searching
                  ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2.4)))
                  : IconButton(tooltip: 'Search', onPressed: _search, icon: AppIcon(AppIcons.arrowRight, size: 20, color: p.muted)),
            ),
          ),
        ),
        if (_results.isNotEmpty)
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: ListView(shrinkWrap: true, children: [
              for (final r in _results)
                ListTile(
                  leading: AppIcon(AppIcons.mapPin, size: 20, color: p.primary),
                  title: Text(r.label, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodyMedium),
                  onTap: () => _setPin(r.point, label: r.label, move: true),
                ),
            ]),
          ),
        Expanded(
          child: Stack(children: [
            FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: _pin ?? GeoService.malawiCenter,
                initialZoom: _pin == null ? 7 : 15,
                minZoom: 3,
                maxZoom: 18,
                onTap: (_, point) => _setPin(point),
              ),
              children: [
                _geo.tileLayer(),
                if (_pin != null)
                  MarkerLayer(markers: [
                    Marker(point: _pin!, width: 44, height: 44, alignment: Alignment.topCenter, child: AppIcon(AppIcons.mapPin, size: 40, color: Brand.orange, filled: true)),
                  ]),
              ],
            ),
            Positioned(
              right: Space.md,
              bottom: Space.md,
              child: FloatingActionButton.small(
                tooltip: 'Use my location',
                elevation: 0,
                backgroundColor: p.surface,
                foregroundColor: p.ink,
                shape: RoundedRectangleBorder(borderRadius: Radii.rMd, side: BorderSide(color: p.border)),
                onPressed: _busy ? null : _useMyLocation,
                child: _busy ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2.4)) : AppIcon(AppIcons.locate, color: p.ink),
              ),
            ),
          ]),
        ),
        Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
          padding: const EdgeInsets.all(Space.lg),
          child: SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (_pin != null) Padding(padding: const EdgeInsets.only(bottom: Space.md), child: Row(children: [AppIcon(AppIcons.mapPin, size: 18, color: p.primary), const SizedBox(width: Space.sm), Expanded(child: Text(_label ?? 'Dropped pin', style: context.text.bodyMedium))])),
              AppButton(label: _pin == null ? 'Tap the map to place a pin' : 'Use this spot', onPressed: _pin == null ? null : () => Navigator.of(context).pop(PickedLocation(_pin!, _label))),
            ]),
          ),
        ),
      ]),
    );
  }
}
