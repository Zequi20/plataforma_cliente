import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/config/app_env.dart';
import '../../../../core/widgets/app_toast.dart';

bool get isPrivacyPolicyConfigured => AppEnv.privacyPolicyUrl.trim().isNotEmpty;

Future<void> openPrivacyPolicy(BuildContext context) async {
  final uri = Uri.tryParse(AppEnv.privacyPolicyUrl.trim());
  var opened = false;
  if (uri != null && uri.hasScheme) {
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
  }
  if (opened || !context.mounted) return;
  AppToast.show(
    context,
    message: 'No pudimos abrir la política de privacidad.',
    type: AppToastType.error,
  );
}
