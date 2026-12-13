import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../utils/saudi_phone.dart';
import '../../utils/validator.dart';
import '../../utils/values/strings.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_outlined_button.dart';
import '../../widgets/labeled_field.dart';
import '../../widgets/phone_field.dart';
import '../delivery_point_status.dart';

/// What the customer chose in [RecipientSheet]: [recipient] is null for
/// "Me" — the signed-in customer receives it.
typedef RecipientChoice = ({DeliveryRecipient? recipient});

/// Who receives a delivery: the customer ("Me"), or someone else by name
/// and phone. Pops a [RecipientChoice], or null when dismissed.
///
/// Stateful only to own the form key and the text controllers.
class RecipientSheet extends StatefulWidget {
  final DeliveryRecipient? initial;

  const RecipientSheet({super.key, this.initial});

  static Future<RecipientChoice?> show(
    BuildContext context, {
    DeliveryRecipient? initial,
  }) => showModalBottomSheet<RecipientChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
    ),
    builder: (_) => RecipientSheet(initial: initial),
  );

  @override
  State<RecipientSheet> createState() => _RecipientSheetState();
}

class _RecipientSheetState extends State<RecipientSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?.name,
  );
  late final TextEditingController _phone = TextEditingController(
    text: widget.initial == null
        ? null
        : SaudiPhone.toLocal(widget.initial!.phone),
  );

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop<RecipientChoice>(context, (
      recipient: DeliveryRecipient(
        name: _name.text.trim(),
        phone: SaudiPhone.toE164(_phone.text),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screen.w,
        AppSpacing.lg.h,
        AppSpacing.screen.w,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg.h,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              Strings.deliveryRecipientTitle,
              style: AppTextStyles.title(color: c.textPrimary),
            ),
            SizedBox(height: AppSpacing.md.h),
            AppOutlinedButton(
              text: Strings.deliveryRecipientMe,
              onPressed: () =>
                  Navigator.pop<RecipientChoice>(context, (recipient: null)),
            ),
            SizedBox(height: AppSpacing.lg.h),
            Text(
              Strings.deliveryRecipientSomeoneElse,
              style: AppTextStyles.titleSmall(color: c.textSecondary),
            ),
            SizedBox(height: AppSpacing.sm.h),
            LabeledField(
              label: Strings.authFullNameLabel,
              child: TextFormField(
                controller: _name,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                style: AppTextStyles.bodyLarge(color: c.textPrimary),
                validator: (String? value) =>
                    Validator.call(value: value, type: ValidatorType.standard),
              ),
            ),
            SizedBox(height: AppSpacing.md.h),
            LabeledField(
              label: Strings.authPhoneLabel,
              child: PhoneField(
                controller: _phone,
                textInputAction: TextInputAction.done,
              ),
            ),
            SizedBox(height: AppSpacing.lg.h),
            AppButton(btnText: Strings.save, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
