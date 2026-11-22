import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/location/geo_point.dart';
import '../../../../core/maps/map_place.dart';
import '../../../../core/maps/place_search_cubit.dart';
import '../../../../core/maps/place_search_state.dart';
import '../../../../core/maps/widgets/place_search_field.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../injection_container.dart';

/// A full-height sheet with a fixed pin at the map's centre: the customer
/// searches for a place or drags the map until the pin sits on the spot,
/// then confirms. Pops the picked [ResolvedPlace] — with its address when
/// the server could name it — or null when dismissed.
///
/// Search and the address line come from a [PlaceSearchCubit] and vanish
/// silently while the server can't provide them; the pin works regardless.
class MapPinPickerSheet extends StatefulWidget {
  final GeoPoint? initial;

  const MapPinPickerSheet({super.key, this.initial});

  /// Shown when there's no start point — Turbah, the first delivery area.
  static const LatLng _fallbackCenter = LatLng(21.2146, 41.6330);
  static const double _overviewZoom = 13;
  static const double _streetZoom = 17;

  static Future<ResolvedPlace?> show(
    BuildContext context, {
    GeoPoint? initial,
  }) => showModalBottomSheet<ResolvedPlace>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Dragging must pan the map, not close the sheet.
    enableDrag: false,
    builder: (_) => BlocProvider<PlaceSearchCubit>(
      create: (_) {
        final PlaceSearchCubit cubit =
            ServiceLocator.instance<PlaceSearchCubit>();
        // Name the spot the sheet opens on.
        if (initial != null) cubit.pinMoved(initial);
        return cubit;
      },
      child: MapPinPickerSheet(initial: initial),
    ),
  );

  @override
  State<MapPinPickerSheet> createState() => _MapPinPickerSheetState();
}

class _MapPinPickerSheetState extends State<MapPinPickerSheet> {
  GoogleMapController? _controller;

  /// The camera centre, tracked without rebuilding while the map moves.
  late LatLng _center;

  /// True between a finger touching the map and the camera settling — so
  /// flying to a search result never counts as the customer moving the pin
  /// (which would replace the result's address with a geocoded one).
  bool _userMoving = false;

  @override
  void initState() {
    super.initState();
    final GeoPoint? initial = widget.initial;
    _center = initial == null
        ? MapPinPickerSheet._fallbackCenter
        : LatLng(initial.latitude, initial.longitude);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  GeoPoint get _pin =>
      GeoPoint(latitude: _center.latitude, longitude: _center.longitude);

  void _onPointerDown(PointerDownEvent _) {
    _userMoving = true;
    // Touching the map puts the search away.
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _onCameraIdle() {
    if (!_userMoving) return;
    _userMoving = false;
    context.read<PlaceSearchCubit>().pinMoved(_pin);
  }

  void _flyTo(ResolvedPlace place) {
    _userMoving = false;
    final LatLng target = LatLng(place.point.latitude, place.point.longitude);
    _center = target;
    _controller?.animateCamera(
      CameraUpdate.newLatLngZoom(target, MapPinPickerSheet._streetZoom),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return BlocListener<PlaceSearchCubit, PlaceSearchState>(
      listenWhen: (PlaceSearchState previous, PlaceSearchState current) =>
          current.selection != null && current.selection != previous.selection,
      listener: (_, PlaceSearchState state) => _flyTo(state.selection!.place),
      child: Column(
        children: <Widget>[
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.sm.w,
              vertical: AppSpacing.xs.h,
            ),
            child: Row(
              children: <Widget>[
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close_rounded, color: c.textPrimary),
                ),
                Expanded(
                  child: Text(
                    Strings.sendParcelMapTitle,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.title(color: c.textPrimary),
                  ),
                ),
                // Balances the close button so the title stays centred.
                SizedBox(width: 48.r),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: <Widget>[
                Listener(
                  onPointerDown: _onPointerDown,
                  child: GoogleMap(
                    initialCameraPosition: CameraPosition(
                      target: _center,
                      zoom: widget.initial == null
                          ? MapPinPickerSheet._overviewZoom
                          : MapPinPickerSheet._streetZoom,
                    ),
                    onMapCreated: (GoogleMapController controller) =>
                        _controller = controller,
                    onCameraMove: (CameraPosition position) =>
                        _center = position.target,
                    onCameraIdle: _onCameraIdle,
                    myLocationEnabled: false,
                    myLocationButtonEnabled: false,
                    zoomControlsEnabled: false,
                    mapToolbarEnabled: false,
                    compassEnabled: false,
                  ),
                ),
                const _CenterPin(),
                PositionedDirectional(
                  top: AppSpacing.sm.h,
                  start: AppSpacing.screen.w,
                  end: AppSpacing.screen.w,
                  child: const PlaceSearchField(),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screen.w,
              AppSpacing.md.h,
              AppSpacing.screen.w,
              AppSpacing.lg.h,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const _PinAddress(),
                SizedBox(height: AppSpacing.md.h),
                AppButton(
                  btnText: Strings.sendParcelMapConfirm,
                  onPressed: () => Navigator.pop(
                    context,
                    ResolvedPlace(
                      point: _pin,
                      address: context.read<PlaceSearchCubit>().state.address,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The address under the pin when the server named it, else the hint.
class _PinAddress extends StatelessWidget {
  const _PinAddress();

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return BlocSelector<PlaceSearchCubit, PlaceSearchState, String?>(
      selector: (PlaceSearchState state) => state.address,
      builder: (BuildContext context, String? address) {
        if (address == null) {
          return Text(
            Strings.sendParcelMapHint,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption(color: c.textSecondary),
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.place_outlined, size: 18.r, color: c.secondary),
            SizedBox(width: AppSpacing.xs.w),
            Expanded(
              child: Text(
                address,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.body(color: c.textPrimary),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The pin's tip marks the map centre, so the icon is lifted by its
/// height.
class _CenterPin extends StatelessWidget {
  const _CenterPin();

  @override
  Widget build(BuildContext context) {
    final double size = 44.r;
    return IgnorePointer(
      child: Center(
        child: Padding(
          padding: EdgeInsets.only(bottom: size),
          child: Icon(
            Icons.location_on,
            size: size,
            color: context.colors.secondary,
            shadows: const <Shadow>[
              Shadow(color: Colors.black26, blurRadius: 6),
            ],
          ),
        ),
      ),
    );
  }
}
