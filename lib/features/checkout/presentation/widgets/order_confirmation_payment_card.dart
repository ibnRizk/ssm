import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_decorations.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/radio_option_tile.dart';
import '../../domain/entities/order_request.dart';

/// Cash on delivery, or online when it's [onlineOffered].
class OrderConfirmationPaymentCard extends StatelessWidget {
  final bool onlineOffered;
  final bool online;
  final ValueChanged<OrderPaymentMethod> onChanged;

  const OrderConfirmationPaymentCard({
    super.key,
    required this.onlineOffered,
    required this.online,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: AppDecorations.card(context.colors),
      padding: EdgeInsets.all(AppSpacing.md.r),
      child: Column(
        children: <Widget>[
          RadioOptionTile(
            title: Strings.orderConfirmationPaymentTitle,
            subtitle: Strings.orderConfirmationPaymentDescription,
            icon: Icons.payments_outlined,
            selected: !online,
            onTap: () => onChanged(OrderPaymentMethod.cashOnDelivery),
          ),
          if (onlineOffered) ...<Widget>[
            SizedBox(height: AppSpacing.xs.h),
            RadioOptionTile(
              title: Strings.paymentMethodOnline,
              subtitle: Strings.paymentMethodOnlineDescription,
              icon: Icons.credit_card_rounded,
              selected: online,
              onTap: () => onChanged(OrderPaymentMethod.online),
            ),
          ],
        ],
      ),
    );
  }
}
