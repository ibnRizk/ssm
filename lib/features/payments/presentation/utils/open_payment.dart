import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/routes/app_routes.dart';
import '../../domain/entities/online_payment.dart';

/// Opens the payment screen for [request] and waits for how it ended.
/// Dismissed without an answer, the payment counts as unconfirmed — the
/// caller re-reads the thing itself.
Future<PaymentResult> openPayment(
  BuildContext context,
  PaymentRequest request,
) async =>
    await context.push<PaymentResult>(AppRoutes.payment, extra: request) ??
    const PaymentResult(PaymentOutcome.unconfirmed);
