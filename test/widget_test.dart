import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puja_experts/app.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Astrodhyaan opens to the sign-in screen', (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const PujaApp());

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).title,
      'Astrodhyaan',
    );
    expect(find.text('Astrodhyaan'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pumpAndSettle();

    expect(find.text('Welcome to Astrodhyaan'), findsOneWidget);
  });
}
