import 'package:flutter/material.dart';

/// Non-web builds never render the browser Google button.
Widget buildWebGoogleButton({required String locale, String? text}) {
  return const SizedBox.shrink();
}
