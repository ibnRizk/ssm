import 'package:equatable/equatable.dart';

/// One question the platform answers up front.
class SupportFaq extends Equatable {
  final String question;
  final String answer;

  const SupportFaq({required this.question, required this.answer});

  @override
  List<Object?> get props => [question, answer];
}

/// How to reach SSM support — from the platform settings in the admin
/// panel. Every field is optional: whatever is empty isn't offered.
class SupportInfo extends Equatable {
  final String? businessName;
  final String? phone;
  final String? whatsapp;
  final String? email;
  final String? address;

  /// Free text, one line per entry when the server sent a list or map.
  final String? workingHours;
  final List<SupportFaq> faqs;

  const SupportInfo({
    this.businessName,
    this.phone,
    this.whatsapp,
    this.email,
    this.address,
    this.workingHours,
    this.faqs = const <SupportFaq>[],
  });

  bool get hasContact =>
      phone != null || whatsapp != null || email != null || address != null;

  /// Nothing to show at all — the screen says so instead of a blank page.
  bool get isEmpty => !hasContact && workingHours == null && faqs.isEmpty;

  @override
  List<Object?> get props => [
    businessName,
    phone,
    whatsapp,
    email,
    address,
    workingHours,
    faqs,
  ];
}
