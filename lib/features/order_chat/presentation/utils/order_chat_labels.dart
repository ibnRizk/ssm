import 'package:intl/intl.dart';

import '../../../../core/media/picked_photo.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/values/strings.dart';
import '../cubit/order_chat_state.dart';

/// "Today", "Yesterday", then a date (with its year once it's not this
/// one). [languageCode] picks the date's language.
String chatDayLabel(
  DateTime day, {
  required DateTime now,
  required String languageCode,
}) {
  // UTC dates, so a daylight-saving change can't shorten a day.
  final int daysAgo = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
  return switch (daysAgo) {
    0 => Strings.orderChatToday,
    1 => Strings.orderChatYesterday,
    _ when day.year == now.year => _format(DateFormat.MMMd(languageCode), day),
    _ => _format(DateFormat.yMMMd(languageCode), day),
  };
}

String chatTimeLabel(DateTime time, {required String languageCode}) =>
    _format(DateFormat.jm(languageCode), time);

/// With the 0-9 digits the rest of the app shows in Arabic too.
String _format(DateFormat format, DateTime time) =>
    (format..useNativeDigits = false).format(time);

extension OrderChatNoticeMessage on OrderChatNotice {
  String get message => switch (this) {
    OrderChatActionFailed(:final failure) => failure.userMessage,
    OrderChatPhotoRejected(:final issue) => switch (issue) {
      PhotoIssue.tooLarge => Strings.orderChatPhotoTooLarge,
      PhotoIssue.unsupportedType => Strings.orderChatPhotoUnsupported,
    },
  };
}
