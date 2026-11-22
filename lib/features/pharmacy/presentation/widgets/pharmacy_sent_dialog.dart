import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../core/utils/values/strings.dart';
import '../../domain/entities/pharmacy_request.dart';

/// After a request is sent: says so with the backend's price disclaimer,
/// then closes the form — onto the new request's detail screen ("View
/// request", the primary choice) or back where the customer came from
/// ("OK"). The form is closed either way: it was sent, and Back from the
/// detail shouldn't land on it again.
Future<void> confirmPharmacyRequestSent(
  BuildContext context,
  PharmacyRequestReceipt receipt,
) async {
  final GoRouter router = GoRouter.of(context);
  final bool? viewRequest = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext context) => AlertDialog(
      title: Text(Strings.pharmacySentTitle),
      content: Text(receipt.warning ?? Strings.pharmacyWarningNote),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(Strings.ok),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(Strings.pharmacySentViewRequest),
        ),
      ],
    ),
  );
  if (!context.mounted) return;
  router.pop();
  if (viewRequest ?? false) {
    router.push(AppRoutes.pharmacyRequestPath(receipt.id));
  }
}
