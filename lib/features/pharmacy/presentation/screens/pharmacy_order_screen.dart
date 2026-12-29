import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../core/delivery/delivery_point_status.dart';
import '../../../../core/delivery/widgets/delivery_point_card.dart';
import '../../../../core/delivery/widgets/recipient_sheet.dart';
import '../../../../core/location/geo_point.dart';
import '../../../../core/maps/map_place.dart';
import '../../../../core/maps/widgets/map_pin_picker_sheet.dart';
import '../../../../core/media/picked_photo.dart';
import '../../../../core/media/widgets/photo_source_sheet.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../../../core/widgets/courier_purchase_card.dart';
import '../../../../core/widgets/option_picker_sheet.dart';
import '../../../catalog/domain/entities/store.dart';
import '../../domain/entities/prescription_image.dart';
import '../../domain/entities/pharmacy_request.dart';
import '../cubit/pharmacy_order_cubit.dart';
import '../cubit/pharmacy_order_state.dart';
import '../utils/pharmacy_messages.dart';
import '../widgets/pharmacy_attachment_box.dart';
import '../widgets/pharmacy_header.dart';
import '../widgets/pharmacy_name_picker.dart';
import '../widgets/pharmacy_request_field.dart';
import '../widgets/pharmacy_section.dart';
import '../widgets/pharmacy_steps_strip.dart';

/// Pharmacy order tab body. The bottom navigation bar and its Scaffold live
/// in [MainScaffold] — this widget is only the scrollable content for that
/// tab. Expects a [PharmacyOrderCubit] above it (provided at the route).
///
/// Stateful only to own the text controllers.
class PharmacyOrderScreen extends StatefulWidget {
  const PharmacyOrderScreen({super.key});

  @override
  State<PharmacyOrderScreen> createState() => _PharmacyOrderScreenState();
}

class _PharmacyOrderScreenState extends State<PharmacyOrderScreen> {
  late final TextEditingController _requestController;
  late final TextEditingController _pharmacyController;

  @override
  void initState() {
    super.initState();
    _requestController = TextEditingController();
    _pharmacyController = TextEditingController();
  }

  @override
  void dispose() {
    _requestController.dispose();
    _pharmacyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final SizedBox gap = SizedBox(height: AppSpacing.xl.h);
    return _PharmacyFeedbackListener(
      child: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(
            AppSpacing.screen.w,
            AppSpacing.lg.h,
            AppSpacing.screen.w,
            AppSpacing.xxl.h,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PharmacyHeader(onBack: () => context.pop()),
              SizedBox(height: AppSpacing.lg.h),
              const PharmacyStepsStrip(),
              gap,
              PharmacySection(
                icon: Icons.medication_rounded,
                title: Strings.pharmacyRequestLabel,
                child: Column(
                  children: <Widget>[
                    PharmacyRequestField(controller: _requestController),
                    SizedBox(height: AppSpacing.sm.h),
                    const _Attachment(),
                  ],
                ),
              ),
              gap,
              PharmacySection(
                icon: Icons.local_pharmacy_rounded,
                title: Strings.pharmacyNameLabel,
                optional: true,
                child: _PreferredPharmacy(controller: _pharmacyController),
              ),
              gap,
              PharmacySection(
                icon: Icons.location_on_rounded,
                title: Strings.pharmacyAddressLabel,
                child: const _DeliveryLocation(),
              ),
              gap,
              const CourierPurchaseCard(),
              gap,
              BlocSelector<PharmacyOrderCubit, PharmacyOrderState, bool>(
                selector: (PharmacyOrderState state) => state.submitting,
                builder: (BuildContext context, bool submitting) => AppButton(
                  btnText: Strings.pharmacySubmitButton,
                  isLoading: submitting,
                  onPressed: () => context.read<PharmacyOrderCubit>().submit(
                    _requestController.text,
                    pharmacyName: _pharmacyController.text,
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

/// The pharmacy's name, or one from the list. Only the list's button depends
/// on the list loading: without one, the name can still be typed.
class _PreferredPharmacy extends StatelessWidget {
  final TextEditingController controller;

  const _PreferredPharmacy({required this.controller});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PharmacyOrderCubit, PharmacyOrderState>(
      buildWhen: (PharmacyOrderState previous, PharmacyOrderState current) =>
          previous.options != current.options ||
          previous.pharmacy != current.pharmacy,
      builder: (BuildContext context, PharmacyOrderState state) {
        final List<Store> pharmacies = switch (state.options) {
          PharmacyOptionsLoaded(:final pharmacies) => pharmacies,
          PharmacyOptionsLoading() || PharmacyOptionsError() => const <Store>[],
        };
        return PharmacyNamePicker(
          controller: controller,
          selected: state.pharmacy,
          onBrowse: pharmacies.isEmpty
              ? null
              : () => _browse(context, pharmacies),
          onClear: () =>
              context.read<PharmacyOrderCubit>().selectPharmacy(null),
        );
      },
    );
  }

  Future<void> _browse(BuildContext context, List<Store> pharmacies) async {
    final PharmacyOrderCubit cubit = context.read<PharmacyOrderCubit>();
    final int? picked = await OptionPickerSheet.show(
      context,
      title: Strings.pharmacySelectTitle,
      emptyText: Strings.pharmacyNoPharmacies,
      selectedId: null,
      options: <PickerOption>[
        for (final Store store in pharmacies)
          PickerOption(
            id: store.id,
            title: store.name,
            subtitle: store.address,
          ),
      ],
    );
    if (picked == null) return;
    cubit.selectPharmacy(pharmacies.firstWhere((Store s) => s.id == picked));
  }
}

class _DeliveryLocation extends StatelessWidget {
  const _DeliveryLocation();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PharmacyOrderCubit, PharmacyOrderState>(
      buildWhen: (PharmacyOrderState previous, PharmacyOrderState current) =>
          previous.delivery != current.delivery ||
          previous.recipient != current.recipient,
      builder: (BuildContext context, PharmacyOrderState state) {
        final PharmacyOrderCubit cubit = context.read<PharmacyOrderCubit>();
        return DeliveryPointCard(
          status: state.delivery,
          recipient: state.recipient,
          onUseCurrentLocation: cubit.useCurrentLocation,
          onPickOnMap: () =>
              _pickOnMap(context, state.delivery.spot?.location),
          onChangeRecipient: () => _changeRecipient(context, state.recipient),
        );
      },
    );
  }

  /// Opens on the current spot, so a small correction is a small drag.
  Future<void> _pickOnMap(BuildContext context, GeoPoint? initial) async {
    final PharmacyOrderCubit cubit = context.read<PharmacyOrderCubit>();
    final ResolvedPlace? place = await MapPinPickerSheet.show(
      context,
      initial: initial,
    );
    if (place != null) await cubit.usePin(place);
  }

  Future<void> _changeRecipient(
    BuildContext context,
    DeliveryRecipient? current,
  ) async {
    final PharmacyOrderCubit cubit = context.read<PharmacyOrderCubit>();
    final RecipientChoice? choice = await RecipientSheet.show(
      context,
      initial: current,
    );
    if (choice != null) cubit.setRecipient(choice.recipient);
  }
}

class _Attachment extends StatelessWidget {
  const _Attachment();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      PharmacyOrderCubit,
      PharmacyOrderState,
      (PrescriptionImage?, bool)
    >(
      selector: (PharmacyOrderState state) =>
          (state.prescription, state.picking),
      builder: (BuildContext context, (PrescriptionImage?, bool) slice) =>
          PharmacyAttachmentBox(
            image: slice.$1,
            picking: slice.$2,
            onPick: () => _chooseSource(context),
            onRemove: () =>
                context.read<PharmacyOrderCubit>().removePrescription(),
          ),
    );
  }

  Future<void> _chooseSource(BuildContext context) async {
    final PharmacyOrderCubit cubit = context.read<PharmacyOrderCubit>();
    final PhotoSource? source = await showPhotoSourceSheet(context);
    if (source != null) await cubit.pickPrescription(source);
  }
}

/// Snackbars for notices, and on to the order once the request is sent.
/// Never rebuilds [child].
class _PharmacyFeedbackListener extends StatelessWidget {
  final Widget child;

  const _PharmacyFeedbackListener({required this.child});

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<PharmacyOrderCubit, PharmacyOrderState>(
          listenWhen:
              (PharmacyOrderState previous, PharmacyOrderState current) =>
                  current.notice != null && previous.notice != current.notice,
          listener: (BuildContext context, PharmacyOrderState state) =>
              showAppSnackBar(
                context: context,
                message: state.notice!.message,
                type: state.notice is PharmacyActionFailed
                    ? ToastType.error
                    : ToastType.warning,
              ),
        ),
        BlocListener<PharmacyOrderCubit, PharmacyOrderState>(
          listenWhen:
              (PharmacyOrderState previous, PharmacyOrderState current) =>
                  previous.receipt == null && current.receipt != null,
          listener: (BuildContext context, PharmacyOrderState state) =>
              _openSent(context, state.receipt!),
        ),
      ],
      child: child,
    );
  }

  /// The form gives way to the order's tracking — Back shouldn't land on it
  /// again. Without an order yet, the request itself is shown.
  void _openSent(BuildContext context, PharmacyRequestReceipt receipt) {
    final GoRouter router = GoRouter.of(context);
    showAppSnackBar(
      context: context,
      message: Strings.pharmacySentToast,
      type: ToastType.success,
    );
    router.pop();
    router.push(switch (receipt.orderId) {
      final int orderId => AppRoutes.orderTrackingPath(orderId),
      null => AppRoutes.pharmacyRequestPath(receipt.id),
    });
  }
}
