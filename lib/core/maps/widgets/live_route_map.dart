import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../location/geo_point.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';

/// A delivery on a map: where it starts, where it ends, the courier's live
/// position and the current leg's road route. A new courier position
/// glides from the previous one instead of jumping, and the camera keeps
/// every point in view as points appear. The parent should rebuild it only
/// when [courier], an end or [route] changes.
///
/// Used by the door-to-door parcel and the store order tracking screens;
/// they differ only in their labels.
class LiveRouteMap extends StatefulWidget {
  final GeoPoint? start;
  final GeoPoint? end;

  /// Null while the viewer may not see the courier.
  final GeoPoint? courier;

  /// The current leg's road route; empty draws the markers alone.
  final List<GeoPoint> route;

  /// Marker titles, shown when one is tapped.
  final String startLabel;
  final String endLabel;
  final String courierLabel;

  const LiveRouteMap({
    super.key,
    required this.startLabel,
    required this.endLabel,
    required this.courierLabel,
    this.start,
    this.end,
    this.courier,
    this.route = const <GeoPoint>[],
  });

  @override
  State<LiveRouteMap> createState() => _LiveRouteMapState();
}

class _LiveRouteMapState extends State<LiveRouteMap>
    with SingleTickerProviderStateMixin {
  GoogleMapController? _controller;
  late final AnimationController _glide;

  /// Where the courier marker starts and ends its current glide.
  LatLng? _from;
  LatLng? _to;

  /// Which points the camera last framed — reframed when that set changes.
  String? _framed;

  /// Each marker move crosses the platform channel, so the glide is drawn
  /// in steps of this length (~12 per glide) rather than on every vsync.
  static const Duration _glideStep = Duration(milliseconds: 100);

  /// When, into the current glide, the marker was last moved.
  Duration _lastStep = Duration.zero;

  /// The route's polyline, rebuilt only when the route changes — not on
  /// every glide step.
  Set<Polyline> _polylines = const <Polyline>{};
  List<GeoPoint> _polylineRoute = const <GeoPoint>[];

  /// Panning the map must not scroll the page around it.
  static final Set<Factory<OneSequenceGestureRecognizer>> _gestures =
      <Factory<OneSequenceGestureRecognizer>>{
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      };

  static const LatLng _fallbackCenter = LatLng(21.2146, 41.6330);

  @override
  void initState() {
    super.initState();
    _glide = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..addListener(_onGlideTick);
    final GeoPoint? courier = widget.courier;
    if (courier != null) _from = _to = _latLng(courier);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPolylines();
  }

  void _onGlideTick() {
    final Duration elapsed = _glide.lastElapsedDuration ?? Duration.zero;
    if (!_glide.isCompleted && elapsed - _lastStep < _glideStep) return;
    _lastStep = elapsed;
    setState(() {});
  }

  @override
  void didUpdateWidget(LiveRouteMap old) {
    super.didUpdateWidget(old);
    final GeoPoint? courier = widget.courier;
    if (courier == null) {
      _from = _to = null;
    } else if (courier != old.courier) {
      // Start the next glide from wherever the marker is now.
      _from = _courierPosition ?? _latLng(courier);
      _to = _latLng(courier);
      _lastStep = Duration.zero;
      _glide.forward(from: 0);
    }
    _syncPolylines();
    _frameIfNeeded();
  }

  @override
  void dispose() {
    _glide.dispose();
    _controller?.dispose();
    super.dispose();
  }

  static LatLng _latLng(GeoPoint p) => LatLng(p.latitude, p.longitude);

  void _syncPolylines() {
    final List<GeoPoint> route = widget.route;
    if (listEquals(route, _polylineRoute)) return;
    _polylineRoute = route;
    _polylines = route.length < 2
        ? const <Polyline>{}
        : <Polyline>{
            Polyline(
              polylineId: const PolylineId('route'),
              points: route.map(_latLng).toList(growable: false),
              color: context.colors.secondary,
              width: 5,
              startCap: Cap.roundCap,
              endCap: Cap.roundCap,
              jointType: JointType.round,
            ),
          };
  }

  LatLng? get _courierPosition {
    final LatLng? from = _from;
    final LatLng? to = _to;
    if (from == null || to == null) return to;
    final double t = Curves.easeInOut.transform(_glide.value);
    return LatLng(
      from.latitude + (to.latitude - from.latitude) * t,
      from.longitude + (to.longitude - from.longitude) * t,
    );
  }

  List<LatLng> get _points => <LatLng>[
    if (widget.start case final GeoPoint p) _latLng(p),
    if (widget.end case final GeoPoint p) _latLng(p),
    if (widget.courier case final GeoPoint p) _latLng(p),
  ];

  void _frameIfNeeded() {
    final GoogleMapController? controller = _controller;
    final List<LatLng> points = <LatLng>[
      ..._points,
      // A road route may bend outside the markers' box.
      ...widget.route.map(_latLng),
    ];
    if (controller == null || points.isEmpty) return;
    final String key = <bool>[
      widget.start != null,
      widget.end != null,
      widget.courier != null,
      widget.route.isNotEmpty,
    ].join();
    if (key == _framed) return;
    _framed = key;
    if (points.length == 1) {
      controller.animateCamera(CameraUpdate.newLatLngZoom(points.first, 15));
      return;
    }
    double south = points.first.latitude, north = south;
    double west = points.first.longitude, east = west;
    for (final LatLng p in points.skip(1)) {
      if (p.latitude < south) south = p.latitude;
      if (p.latitude > north) north = p.latitude;
      if (p.longitude < west) west = p.longitude;
      if (p.longitude > east) east = p.longitude;
    }
    controller.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(south, west),
          northeast: LatLng(north, east),
        ),
        48,
      ),
    );
  }

  Set<Marker> _markers() {
    final LatLng? courier = _courierPosition;
    return <Marker>{
      if (widget.start case final GeoPoint p)
        Marker(
          markerId: const MarkerId('start'),
          position: _latLng(p),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueGreen,
          ),
          infoWindow: InfoWindow(title: widget.startLabel),
        ),
      if (widget.end case final GeoPoint p)
        Marker(
          markerId: const MarkerId('end'),
          position: _latLng(p),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueOrange,
          ),
          infoWindow: InfoWindow(title: widget.endLabel),
        ),
      if (courier != null)
        Marker(
          markerId: const MarkerId('courier'),
          position: courier,
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueAzure,
          ),
          zIndexInt: 1,
          infoWindow: InfoWindow(title: widget.courierLabel),
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final List<LatLng> points = _points;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.lg.r),
      child: SizedBox(
        height: 220.h,
        // Each glide step ([_onGlideTick]) hands the map an updated marker
        // set; the plugin only moves the marker that changed.
        child: GoogleMap(
          initialCameraPosition: CameraPosition(
            target: points.isEmpty ? _fallbackCenter : points.first,
            zoom: 13,
          ),
          onMapCreated: (GoogleMapController controller) {
            _controller = controller;
            _frameIfNeeded();
          },
          markers: _markers(),
          polylines: _polylines,
          gestureRecognizers: _gestures,
          myLocationEnabled: false,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
          compassEnabled: false,
        ),
      ),
    );
  }
}
