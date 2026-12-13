import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../core/session/ensure_signed_in.dart';
import '../../../catalog/domain/entities/store.dart';

/// Opens [store] the way it's ordered from — the one entry point for every
/// store tap (home, promotions, search, a category's list):
/// - a store that [Store.takesRequests] opens a request (a request needs
///   the customer's token, so a guest signs in first): the prescription
///   request for a pharmacy, the general store request otherwise;
/// - any other store opens its catalog.
///
/// [categoryTakesRequests] is the listing category's mode, used only when
/// the store payload has no `ordering_mode` of its own.
Future<void> openStore(
  BuildContext context,
  Store store, {
  bool categoryTakesRequests = false,
}) async {
  if (!store.takesRequests(categoryTakesRequests: categoryTakesRequests)) {
    context.push(AppRoutes.storeDetailsPath(store.id), extra: store);
    return;
  }
  if (!await ensureSignedIn(context) || !context.mounted) return;
  context.push(
    store.isPharmacy ? AppRoutes.pharmacyOrder : AppRoutes.newStoreRequest,
    extra: store,
  );
}
