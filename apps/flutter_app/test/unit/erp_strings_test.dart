import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/l10n/erp_strings.dart';

Widget _app(String code, void Function(ErpStrings) capture) => MaterialApp(
      locale: Locale(code),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en'), Locale('ar')],
      home: Builder(
        builder: (context) {
          capture(ErpStrings.of(context));
          return const SizedBox.shrink();
        },
      ),
    );

void main() {
  testWidgets('currencyLabel shows Yemeni Rial in Arabic', (tester) async {
    late ErpStrings strings;
    await tester.pumpWidget(_app('ar', (s) => strings = s));
    expect(strings.currencyLabel('YER'), 'ر.ي');
    expect(strings.currencyLabel('USD'), r'$');
  });

  testWidgets('currencyLabel keeps ISO code in English', (tester) async {
    late ErpStrings strings;
    await tester.pumpWidget(_app('en', (s) => strings = s));
    expect(strings.currencyLabel('YER'), 'YER');
    expect(strings.currencyLabel('USD'), 'USD');
  });
}
