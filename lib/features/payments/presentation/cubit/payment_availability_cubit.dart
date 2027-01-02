import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/repos/payments_repository.dart';

/// Whether to offer "Pay online" on a screen. Starts hidden (cash is always
/// there) and is offered once the admin's switch is known to be on — or
/// couldn't be read, since the payment endpoint enforces it anyway.
class PaymentAvailabilityCubit extends Cubit<bool> {
  final PaymentsRepository repository;

  PaymentAvailabilityCubit({required this.repository}) : super(false);

  Future<void> load() async {
    final bool enabled = (await repository.isOnlinePaymentEnabled()).getOrElse(
      () => true,
    );
    if (!isClosed) emit(enabled);
  }
}
