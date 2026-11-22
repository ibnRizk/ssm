// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../contact_links.dart';

Future<void> onLaunch({
  required BuildContext context,
  required String url,
  required String platformName,
}) async {
  if (platformName == 'Whatsapp') {
    // The number's own country code — see [ContactLinks.whatsApp]. (This
    // used to force Egypt's +20 onto every number.)
    final Uri? whatsApp = ContactLinks.whatsApp(url);
    if (whatsApp == null ||
        !await launchUrl(whatsApp, mode: LaunchMode.externalApplication)) {
      _showErrorMessage(context, 'Could not launch WhatsApp');
    }
  } else if (platformName == 'Phone Call') {
    await makePhoneCall(phoneNumber: url, context: context);
  } else {
    if (!await launchUrl(Uri.parse(url))) {
      _showErrorMessage(context, 'Could not launch $platformName');
    }
  }
}

void _showErrorMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

//--------------launch phone call
Future<void> makePhoneCall({
  required String phoneNumber,
  required BuildContext context,
}) async {
  final Uri phoneUri =
      ContactLinks.phone(phoneNumber) ?? Uri(scheme: 'tel', path: phoneNumber);
  try {
    // One launch: this used to dial again after a successful first launch.
    if (!await launchUrl(phoneUri)) {
      _showErrorMessage(context, 'Could not launch phone call to $phoneNumber');
    }
  } catch (e) {
    _showErrorMessage(context, 'Could not launch phone call to $phoneNumber');
  }
}
