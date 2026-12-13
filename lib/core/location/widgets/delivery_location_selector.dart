import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../error/failures.dart';
import '../../maps/map_place.dart';
import '../../maps/widgets/map_pin_picker_sheet.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../utils/failure_message.dart';
import '../../utils/values/strings.dart';
import '../../widgets/app_snack_bar.dart';
import '../../widgets/option_picker_sheet.dart';
import '../delivery_location.dart';
import '../delivery_location_cubit.dart';
import '../delivery_location_state.dart';

/// "Deliver to: Current location ▾" — what the catalog below is browsed
/// from. Tapping it opens [showDeliveryLocationSheet]. Expects the app-wide
/// [DeliveryLocationCubit] above it.
class DeliveryLocationChip extends StatelessWidget {
  const DeliveryLocationChip({super.key});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return BlocConsumer<DeliveryLocationCubit, DeliveryLocationState>(
      listenWhen:
          (DeliveryLocationState previous, DeliveryLocationState current) =>
              current.failure != null && previous.failure != current.failure,
      listener: (BuildContext context, DeliveryLocationState state) =>
          showAppSnackBar(
            context: context,
            message: state.failure!.userMessage,
            type: ToastType.error,
          ),
      builder: (BuildContext context, DeliveryLocationState state) {
        final bool pinned = state.active is PinnedDeliveryLocation;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: state.switching
              ? null
              : () => showDeliveryLocationSheet(context),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xxs.h),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  pinned ? Icons.push_pin_outlined : Icons.place,
                  size: 16.r,
                  color: c.primary,
                ),
                SizedBox(width: AppSpacing.xxs.w),
                Flexible(
                  child: Text(
                    '${Strings.deliveryLocationDeliverTo}: '
                    '${_label(state.active)}',
                    style: AppTextStyles.label(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (state.switching)
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: AppSpacing.xxs.w,
                    ),
                    child: SizedBox.square(
                      dimension: 12.r,
                      child: const CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else
                  Icon(
                    Icons.keyboard_arrow_down,
                    size: 18.r,
                    color: c.textSecondary,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  static String _label(ActiveDeliveryLocation? active) => switch (active) {
    LiveDeliveryLocation() || null => Strings.deliveryLocationCurrent,
    PinnedDeliveryLocation(:final String? label) =>
      label ?? Strings.deliveryMapPin,
  };
}

const int _useCurrentId = 1;
const int _pickOnMapId = 2;

/// Lets the customer browse from their live location, or a spot on the map
/// — the way in when location is off or denied, for guests too. Only
/// opened on demand — never forced at launch.
Future<void> showDeliveryLocationSheet(BuildContext context) async {
  final DeliveryLocationCubit cubit = context.read<DeliveryLocationCubit>();
  final int? picked = await OptionPickerSheet.show(
    context,
    title: Strings.deliveryLocationSheetTitle,
    selectedId: switch (cubit.state.active) {
      PinnedDeliveryLocation() => _pickOnMapId,
      LiveDeliveryLocation() || null => _useCurrentId,
    },
    emptyText: '',
    options: <PickerOption>[
      PickerOption(id: _useCurrentId, title: Strings.deliveryLocationUseCurrent),
      PickerOption(id: _pickOnMapId, title: Strings.deliveryPickOnMap),
    ],
  );
  if (picked == null || !context.mounted) return;
  switch (picked) {
    case _useCurrentId:
      await cubit.useCurrentLocation();
    case _pickOnMapId:
      await pickBrowsingPin(context);
  }
}

/// Opens the map on the current pin (if any) and browses from the spot
/// picked.
Future<void> pickBrowsingPin(BuildContext context) async {
  final DeliveryLocationCubit cubit = context.read<DeliveryLocationCubit>();
  final ResolvedPlace? place = await MapPinPickerSheet.show(
    context,
    initial: switch (cubit.state.active) {
      PinnedDeliveryLocation(:final point) => point,
      _ => null,
    },
  );
  if (place != null) await cubit.usePin(place.point, label: place.address);
}

/// The fix to offer when Home or the store list can't load for [failure]:
/// turn location on when it's off; pick a spot on the map when access is
/// denied, no fix came, or the location is outside coverage. Null when
/// plain retrying is the fix.
({String label, Future<void> Function(BuildContext) run})? locationFixFor(
  Failure failure,
) => switch (failure) {
  LocationFailure(reason: LocationFailureReason.serviceDisabled) => (
    label: Strings.deliveryLocationTurnOn,
    run: (BuildContext context) =>
        context.read<DeliveryLocationCubit>().turnOnLocation(),
  ),
  LocationFailure() || ZoneUnavailableFailure() => (
    label: Strings.deliveryPickOnMap,
    run: pickBrowsingPin,
  ),
  _ => null,
};
