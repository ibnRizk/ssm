import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/utils/values/strings.dart';
import 'package:ssm/core/widgets/vertical_timeline.dart';
import 'package:ssm/features/order_tracking/domain/entities/order_status.dart';
import 'package:ssm/features/order_tracking/presentation/utils/order_tracking_labels.dart';

import '../../helpers/test_strings.dart';

void main() {
  setUpAll(installEnglishStrings);
  tearDownAll(removeTestStrings);

  test('a store order keeps its five steps', () {
    expect(OrderStatus.preparing.timeline('Mazaq'), hasLength(5));
  });

  test('a pharmacy order goes from sent straight to the courier', () {
    final List<TimelineStep> steps = OrderStatus.dispatching.timeline(
      'Mazaq',
      courierPurchase: true,
    );

    expect(steps, hasLength(4));
    expect(steps[1].title, Strings.pharmacyTrackingCourierTitle);
    expect(steps[1].state, TimelineStepState.active);
  });

  test('a pharmacy order says it is searching until a courier accepts', () {
    expect(
      OrderStatus.dispatching.headline(courierPurchase: true),
      Strings.pharmacyTrackingSearchingTitle,
    );
    expect(
      OrderStatus.driverAccepted.headline(courierPurchase: true),
      Strings.pharmacyTrackingHeadingTitle,
    );
  });
}
