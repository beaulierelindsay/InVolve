import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import '../app_theme.dart';
import '../models/events.dart';
import '../services/location_service.dart';
import '../services/my_rsvps_store.dart';
import '../services/preferences_store.dart';
import '../services/saved_events_store.dart';
import '../utils/coordinates.dart';
import '../utils/map_markers.dart';
import '../utils/nearby_stats.dart';

const _nycCenter = LatLng(40.7128, -74.0060);
const _nycZoom = 9.6;
const _nearUserZoom = 11.0;

/// A small, non-interactive map for the welcome page: the same event dots as
/// the Explore map (same nearby rule and colors), centered on the user when
/// their location is known. Tapping it calls [onTap] (for example to open
/// Explore). [events] is null while events are still loading.
///
/// The parent should rebuild this widget after the user's location changes;
/// the map then re-centers and redraws its dots.
class NearbyMapPreview extends StatefulWidget {
  final List<Event>? events;
  final String locationLabel;
  final VoidCallback onTap;
  final double height;

  const NearbyMapPreview({
    super.key,
    required this.events,
    required this.locationLabel,
    required this.onTap,
    this.height = 240,
  });

  @override
  State<NearbyMapPreview> createState() => _NearbyMapPreviewState();
}

class _NearbyMapPreviewState extends State<NearbyMapPreview> {
  MapLibreMapController? _controller;
  bool _styleLoaded = false;
  bool _syncing = false;
  bool _syncAgain = false;
  // The location the camera is centered on, to notice when it changes.
  (double?, double?) _centeredOn =
      (LocationService.instance.latitude, LocationService.instance.longitude);

  CameraPosition get _camera {
    final lat = LocationService.instance.latitude;
    final lng = LocationService.instance.longitude;
    return hasValidCoordinates(lat, lng)
        ? CameraPosition(target: LatLng(lat!, lng!), zoom: _nearUserZoom)
        : const CameraPosition(target: _nycCenter, zoom: _nycZoom);
  }

  List<Event> get _nearby => nearbyEvents(
        widget.events ?? const [],
        userLat: LocationService.instance.latitude,
        userLng: LocationService.instance.longitude,
      );

  @override
  void initState() {
    super.initState();
    PreferencesStore.instance.addListener(_sync);
    SavedEventsStore.instance.addListener(_sync);
    MyRsvpsStore.instance.addListener(_sync);
  }

  @override
  void dispose() {
    PreferencesStore.instance.removeListener(_sync);
    SavedEventsStore.instance.removeListener(_sync);
    MyRsvpsStore.instance.removeListener(_sync);
    super.dispose();
  }

  @override
  void didUpdateWidget(NearbyMapPreview old) {
    super.didUpdateWidget(old);
    final now =
        (LocationService.instance.latitude, LocationService.instance.longitude);
    if (now != _centeredOn) {
      _centeredOn = now;
      _controller?.animateCamera(CameraUpdate.newCameraPosition(_camera));
      _sync();
    } else if (!identical(old.events, widget.events)) {
      _sync();
    }
  }

  void _onStyleLoaded() {
    _styleLoaded = true;
    _sync();
  }

  /// Redraws every dot. Calls that arrive mid-redraw run once more after it.
  Future<void> _sync() async {
    final controller = _controller;
    if (controller == null || !_styleLoaded || !mounted) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        final events = inDrawingOrder(_nearby);
        await controller.clearCircles();
        if (events.isNotEmpty) {
          await controller.addCircles([
            for (final e in events)
              CircleOptions(
                geometry: LatLng(e.latitude!, e.longitude!),
                circleRadius: 6,
                circleColor: markerColor(markerKindOf(e)),
                circleStrokeColor: '#FFFFFF',
                circleStrokeWidth: 2,
              ),
          ]);
        }
        final lat = LocationService.instance.latitude;
        final lng = LocationService.instance.longitude;
        if (hasValidCoordinates(lat, lng)) {
          await controller.addCircle(CircleOptions(
            geometry: LatLng(lat!, lng!),
            circleRadius: 6,
            circleColor: userDotColor,
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 2.5,
          ));
        }
      } while (_syncAgain && mounted);
    } catch (err) {
      debugPrint('NearbyMapPreview: could not draw dots ($err)');
    } finally {
      _syncing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.events == null ? null : _nearby.length;
    final place = widget.locationLabel.isEmpty
        ? 'Set your neighborhood'
        : widget.locationLabel;
    final countText = count == null
        ? 'Loading events…'
        : '$count ${count == 1 ? 'event' : 'events'} on the map';

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        height: widget.height,
        decoration: BoxDecoration(
          color: AppColors.forestLight,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: MapLibreMap(
                styleString: MapLibreStyles.openfreemapLiberty,
                initialCameraPosition: _camera,
                onMapCreated: (c) => _controller = c,
                onStyleLoadedCallback: _onStyleLoaded,
                // A preview: the page scrolls, and the full map is one tap away.
                scrollGesturesEnabled: false,
                zoomGesturesEnabled: false,
                rotateGesturesEnabled: false,
                tiltGesturesEnabled: false,
                compassEnabled: false,
                attributionEnabled: false,
                logoEnabled: false,
              ),
            ),
            // Catches taps anywhere on the map and opens Explore.
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: widget.onTap),
              ),
            ),
            // Where we're looking and how many events are shown.
            Positioned(
              left: 12,
              top: 12,
              right: 12,
              child: IgnorePointer(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _Chip(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(place,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.outfit(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.forest)),
                        Text(countText,
                            style: GoogleFonts.outfit(
                                fontSize: 11, color: AppColors.inkMid)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 12,
              bottom: 12,
              child: IgnorePointer(
                child: _Chip(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Open map',
                          style: GoogleFonts.outfit(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.forest)),
                      Icon(Icons.chevron_right,
                          size: 16, color: AppColors.forest),
                    ],
                  ),
                ),
              ),
            ),
            // Map data credit, required by OpenStreetMap's license. The built-in
            // attribution button is off because the tap layer would cover it.
            Positioned(
              left: 8,
              bottom: 6,
              child: IgnorePointer(
                child: Text('© OpenFreeMap © OpenStreetMap',
                    style: GoogleFonts.outfit(
                        fontSize: 9, color: AppColors.inkMid)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final Widget child;
  const _Chip({required this.child});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.canvas,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.06), blurRadius: 8)
          ],
        ),
        child: child,
      );
}
