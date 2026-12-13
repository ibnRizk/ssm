import 'package:flutter/material.dart';

import '../../error/failures.dart';
import '../../utils/failure_message.dart';
import '../../utils/values/strings.dart';
import '../../widgets/error_text.dart';
import 'delivery_location_selector.dart';

/// Why a catalog can't load, with the action that fixes it: turn location
/// on, pick a spot on the map, or plain [onRetry]. With location off the
/// map is offered too — the customer may not want GPS at all.
class LocationErrorView extends StatelessWidget {
  final Failure failure;
  final VoidCallback onRetry;

  const LocationErrorView({
    super.key,
    required this.failure,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final fix = locationFixFor(failure);
    final bool offerMap =
        failure is LocationFailure && fix?.label != Strings.deliveryPickOnMap;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ErrorText(
          message: failure.userMessage,
          retryLabel: fix?.label,
          onRetry: fix == null ? onRetry : () => fix.run(context),
        ),
        if (offerMap)
          TextButton.icon(
            onPressed: () => pickBrowsingPin(context),
            icon: const Icon(Icons.map_outlined),
            label: Text(Strings.deliveryPickOnMap),
          ),
      ],
    );
  }
}
