import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../core/session/ensure_signed_in.dart';
import '../../../catalog/domain/entities/store.dart';

/// Opens [store] the way its category orders: the request form when it
/// [takesRequests] (a request needs the customer's token, so a guest signs
/// in first), else the store's catalog.
Future<void> openStore(
  BuildContext context,
  Store store, {
  required bool takesRequests,
}) async {
  if (!takesRequests) {
    context.push(AppRoutes.storeDetailsPath(store.id), extra: store);
    return;
  }
  if (await ensureSignedIn(context) && context.mounted) {
    context.push(AppRoutes.newStoreRequest, extra: store);
  }
}
