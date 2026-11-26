import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/location/delivery_location.dart';
import '../../../../core/session/ensure_signed_in.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../../../core/widgets/option_picker_sheet.dart';
import '../../domain/entities/address.dart';
import '../cubit/delivery_location_cubit.dart';
import '../cubit/delivery_location_state.dart';
import '../utils/address_messages.dart';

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
        final bool fallback = state.active is FallbackAddressLocation;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: state.switching
              ? null
              : () => showDeliveryLocationSheet(context),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xxs.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      fallback ? Icons.location_off_outlined : Icons.place,
                      size: 16.r,
                      color: c.primary,
                    ),
                    SizedBox(width: AppSpacing.xxs.w),
                    Flexible(
                      child: Text(
                        '${Strings.deliveryLocationDeliverTo}: '
                        '${_label(state)}',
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
                          child: const CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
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
                if (state.active case FallbackAddressLocation(
                  :final LocationFailureReason reason,
                ))
                  _FallbackNote(
                    serviceOff: reason == LocationFailureReason.serviceDisabled,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  static String _label(DeliveryLocationState state) {
    final Address? address = state.activeAddress;
    return switch (state.active) {
      LiveDeliveryLocation() || null => Strings.deliveryLocationCurrent,
      ChosenAddressLocation() || FallbackAddressLocation() =>
        address == null ? '…' : _addressTitle(address),
    };
  }
}

/// Why a saved address stands in for the live location — with a way to
/// turn location on when that's the reason.
class _FallbackNote extends StatelessWidget {
  final bool serviceOff;

  const _FallbackNote({required this.serviceOff});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final Text note = Text(
      serviceOff
          ? Strings.deliveryLocationFallbackServiceOff
          : Strings.deliveryLocationFallback,
      style: AppTextStyles.caption(color: c.textSecondary),
      maxLines: 2,
    );
    if (!serviceOff) return note;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.xxs.w,
      children: <Widget>[
        note,
        GestureDetector(
          onTap: () => context.read<DeliveryLocationCubit>().turnOnLocation(),
          child: Text(
            Strings.deliveryLocationTurnOn,
            style: AppTextStyles.caption(color: c.primary),
          ),
        ),
      ],
    );
  }
}

String _addressTitle(Address address) => address.address.isEmpty
    ? address.type.label
    : '${address.type.label} · ${address.address}';

/// Ids of the sheet's fixed rows; saved addresses use their own (positive)
/// ids.
const int _useCurrentId = -1;
const int _addAddressId = -2;

/// Lets the customer browse from their live location or one of their saved
/// addresses, or add one. Only opened on demand — never forced at launch.
Future<void> showDeliveryLocationSheet(BuildContext context) async {
  final DeliveryLocationCubit cubit = context.read<DeliveryLocationCubit>();
  await cubit.loadAddresses();
  if (!context.mounted) return;
  final DeliveryLocationState state = cubit.state;
  final int? picked = await OptionPickerSheet.show(
    context,
    title: Strings.deliveryLocationSheetTitle,
    selectedId: switch (state.active) {
      ChosenAddressLocation(:final int addressId) => addressId,
      LiveDeliveryLocation() ||
      FallbackAddressLocation() ||
      null => _useCurrentId,
    },
    emptyText: '',
    options: <PickerOption>[
      PickerOption(
        id: _useCurrentId,
        title: Strings.deliveryLocationUseCurrent,
      ),
      for (final Address a in state.addresses)
        PickerOption(id: a.id, title: a.type.label, subtitle: a.address),
      PickerOption(
        id: _addAddressId,
        title: Strings.deliveryLocationAddAddress,
      ),
    ],
  );
  if (picked == null || !context.mounted) return;
  switch (picked) {
    case _useCurrentId:
      await cubit.useCurrentLocation();
    case _addAddressId:
      if (!await ensureSignedIn(context) || !context.mounted) return;
      final bool? added = await context.push<bool>(AppRoutes.addAddress);
      if (added == true) await cubit.loadAddresses();
    default:
      await cubit.useAddress(picked);
  }
}

/// The fix to offer when Home or the store list can't load for [failure]
/// (no saved address stood in): turn location on when it's off; pick or add
/// an address when access is denied or the location is outside coverage.
/// Null when plain retrying is the fix.
({String label, Future<void> Function(BuildContext) run})? locationFixFor(
  Failure failure,
) => switch (failure) {
  LocationFailure(reason: LocationFailureReason.serviceDisabled) => (
    label: Strings.deliveryLocationTurnOn,
    run: (BuildContext context) =>
        context.read<DeliveryLocationCubit>().turnOnLocation(),
  ),
  LocationFailure(
    reason: LocationFailureReason.permissionDenied ||
        LocationFailureReason.deniedForever,
  ) ||
  ZoneUnavailableFailure() => (
    label: Strings.deliveryLocationChooseAddress,
    run: showDeliveryLocationSheet,
  ),
  _ => null,
};
