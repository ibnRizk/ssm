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
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../../../core/widgets/simple_app_bar.dart';
import '../../../../core/widgets/tinted_note.dart';
import '../../domain/entities/store_request.dart';
import '../cubit/store_request_form_cubit.dart';
import '../cubit/store_request_form_state.dart';
import '../utils/store_request_labels.dart';
import '../widgets/store_request_photos_field.dart';

/// The request form for one store: what the customer needs (text, photos
/// or both), where it goes, and who receives it. Expects a
/// [StoreRequestFormCubit] above it (provided at the route).
///
/// Stateful only to own the text controllers.
class StoreRequestFormScreen extends StatefulWidget {
  const StoreRequestFormScreen({super.key});

  @override
  State<StoreRequestFormScreen> createState() => _StoreRequestFormScreenState();
}

class _StoreRequestFormScreenState extends State<StoreRequestFormScreen> {
  late final TextEditingController _textController;
  late final TextEditingController _noteController;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController();
    _noteController = TextEditingController();
  }

  @override
  void dispose() {
    _textController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final String storeName = context
        .read<StoreRequestFormCubit>()
        .state
        .store
        .name;
    return Scaffold(
      backgroundColor: c.background,
      appBar: SimpleAppBar(title: storeName, onBack: () => context.pop()),
      body: _FeedbackListener(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screen.w,
              AppSpacing.md.h,
              AppSpacing.screen.w,
              AppSpacing.xxl.h,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  Strings.storeRequestTitle,
                  style: AppTextStyles.h1(color: c.textPrimary),
                ),
                SizedBox(height: AppSpacing.xxs.h),
                Text(
                  Strings.storeRequestSubtitle,
                  style: AppTextStyles.caption(color: c.textSecondary),
                ),
                SizedBox(height: AppSpacing.lg.h),
                _Label(Strings.storeRequestTextLabel),
                _InputField(
                  controller: _textController,
                  hint: Strings.storeRequestTextHint,
                  minLines: 5,
                  maxLength: StoreRequestDraft.maxTextLength,
                ),
                SizedBox(height: AppSpacing.md.h),
                _Label(Strings.storeRequestPhotosLabel),
                const _Photos(),
                SizedBox(height: AppSpacing.lg.h),
                _Label(Strings.storeRequestDeliveryLabel),
                const _DeliveryLocation(),
                SizedBox(height: AppSpacing.lg.h),
                _Label(Strings.storeRequestNoteLabel),
                _InputField(
                  controller: _noteController,
                  hint: Strings.storeRequestNoteHint,
                  minLines: 2,
                  maxLength: StoreRequestDraft.maxNoteLength,
                ),
                SizedBox(height: AppSpacing.md.h),
                TintedNote(
                  text: Strings.storeRequestWarning,
                  backgroundColor: c.warningLight,
                  textColor: c.warning,
                ),
                SizedBox(height: AppSpacing.xl.h),
                BlocSelector<StoreRequestFormCubit, StoreRequestFormState, bool>(
                  selector: (StoreRequestFormState state) => state.submitting,
                  builder: (BuildContext context, bool submitting) => AppButton(
                    btnText: Strings.storeRequestSubmit,
                    isLoading: submitting,
                    onPressed: () => context
                        .read<StoreRequestFormCubit>()
                        .submit(
                          _textController.text,
                          deliveryNote: _noteController.text,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;

  const _Label(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: AppSpacing.xs.h),
    child: Text(
      text,
      style: AppTextStyles.body(color: context.colors.textSecondary),
    ),
  );
}

/// A multiline text box; the [controller] is owned by the screen.
class _InputField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final int minLines;
  final int maxLength;

  const _InputField({
    required this.controller,
    required this.hint,
    required this.minLines,
    required this.maxLength,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final OutlineInputBorder border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg.r),
      borderSide: BorderSide(color: c.border),
    );
    return TextField(
      controller: controller,
      minLines: minLines,
      maxLines: minLines + 4,
      maxLength: maxLength,
      style: AppTextStyles.body(color: c.textPrimary),
      decoration: InputDecoration(
        filled: true,
        fillColor: c.surface,
        contentPadding: EdgeInsets.all(AppSpacing.md.r),
        hintText: hint,
        hintStyle: AppTextStyles.body(color: c.textHint),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: c.primary, width: 2),
        ),
      ),
    );
  }
}

class _Photos extends StatelessWidget {
  const _Photos();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      StoreRequestFormCubit,
      StoreRequestFormState,
      (List<PickedPhoto>, bool)
    >(
      selector: (StoreRequestFormState state) => (state.photos, state.picking),
      builder: (BuildContext context, (List<PickedPhoto>, bool) slice) {
        final StoreRequestFormCubit cubit = context
            .read<StoreRequestFormCubit>();
        return StoreRequestPhotosField(
          photos: slice.$1,
          picking: slice.$2,
          canAdd: slice.$1.length < StoreRequestDraft.maxPhotos,
          onAdd: () => _chooseSource(context, cubit),
          onRemove: cubit.removePhoto,
        );
      },
    );
  }

  Future<void> _chooseSource(
    BuildContext context,
    StoreRequestFormCubit cubit,
  ) async {
    final PhotoSource? source = await showModalBottomSheet<PhotoSource>(
      context: context,
      builder: (BuildContext context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(Strings.storeRequestTakePhoto),
              onTap: () => Navigator.pop(context, PhotoSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(Strings.storeRequestChoosePhoto),
              onTap: () => Navigator.pop(context, PhotoSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source != null) await cubit.pickPhotos(source);
  }
}

class _DeliveryLocation extends StatelessWidget {
  const _DeliveryLocation();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<StoreRequestFormCubit, StoreRequestFormState>(
      buildWhen: (StoreRequestFormState previous, StoreRequestFormState current) =>
          previous.delivery != current.delivery ||
          previous.recipient != current.recipient,
      builder: (BuildContext context, StoreRequestFormState state) {
        final StoreRequestFormCubit cubit = context
            .read<StoreRequestFormCubit>();
        return DeliveryPointCard(
          status: state.delivery,
          recipient: state.recipient,
          onUseCurrentLocation: cubit.useCurrentLocation,
          onPickOnMap: () =>
              _pickOnMap(context, cubit, state.delivery.point?.location),
          onChangeRecipient: () =>
              _changeRecipient(context, cubit, state.recipient),
        );
      },
    );
  }

  /// Opens on the current spot, so a small correction is a small drag.
  Future<void> _pickOnMap(
    BuildContext context,
    StoreRequestFormCubit cubit,
    GeoPoint? initial,
  ) async {
    final ResolvedPlace? place = await MapPinPickerSheet.show(
      context,
      initial: initial,
    );
    if (place != null) await cubit.usePin(place.point);
  }

  Future<void> _changeRecipient(
    BuildContext context,
    StoreRequestFormCubit cubit,
    DeliveryRecipient? current,
  ) async {
    final RecipientChoice? choice = await RecipientSheet.show(
      context,
      initial: current,
    );
    if (choice != null) cubit.setRecipient(choice.recipient);
  }
}

/// Snack bars for notices, and the confirmation — with the backend's price
/// disclaimer — once the request is sent. Never rebuilds [child].
class _FeedbackListener extends StatelessWidget {
  final Widget child;

  const _FeedbackListener({required this.child});

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<StoreRequestFormCubit, StoreRequestFormState>(
          listenWhen:
              (StoreRequestFormState previous, StoreRequestFormState current) =>
                  current.notice != null && previous.notice != current.notice,
          listener: (BuildContext context, StoreRequestFormState state) =>
              showAppSnackBar(
                context: context,
                message: state.notice!.message,
                type: state.notice is StoreRequestActionFailed
                    ? ToastType.error
                    : ToastType.warning,
              ),
        ),
        BlocListener<StoreRequestFormCubit, StoreRequestFormState>(
          listenWhen:
              (StoreRequestFormState previous, StoreRequestFormState current) =>
                  previous.receipt == null && current.receipt != null,
          listener: (BuildContext context, StoreRequestFormState state) =>
              _confirmSent(context, state.receipt!),
        ),
      ],
      child: child,
    );
  }

  /// Says it was sent, with the backend's price disclaimer, then closes the
  /// form — onto the request's details ("View request") or back. Back from
  /// the details mustn't land on a sent form again.
  static Future<void> _confirmSent(
    BuildContext context,
    StoreRequestReceipt receipt,
  ) async {
    final GoRouter router = GoRouter.of(context);
    final bool? view = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) => AlertDialog(
        title: Text(Strings.storeRequestSentTitle),
        content: Text(receipt.warning ?? Strings.storeRequestWarning),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(Strings.ok),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(Strings.storeRequestSentView),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    router.pop();
    if (view ?? false) router.push(AppRoutes.storeRequestPath(receipt.id));
  }
}
