import 'package:flutter/material.dart';
import 'package:google_sign_in_web/web_only.dart' as web;

/// Google requires its own rendered button on the web. Browsers block
/// account pickers that are not opened by that button.
Widget buildWebGoogleButton({required String locale, String? text}) {
  return web.renderButton(
    configuration: web.GSIButtonConfiguration(
      type: web.GSIButtonType.standard,
      theme: web.GSIButtonTheme.outline,
      size: web.GSIButtonSize.large,
      text: text == 'signup' ? web.GSIButtonText.signupWith : web.GSIButtonText.continueWith,
      shape: web.GSIButtonShape.rectangular,
      logoAlignment: web.GSIButtonLogoAlignment.center,
      minimumWidth: 240,
      locale: locale,
    ),
  );
}
