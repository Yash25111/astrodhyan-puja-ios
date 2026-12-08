import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puja_experts/widgets/app_dialog.dart';

void main() {
  testWidgets('Keeps dialog actions in a row at large text sizes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    bool? confirmed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                confirmed = await AppDialog.show<bool>(
                  context: context,
                  builder: (dialogContext) => AppDialog(
                    title: 'Delete account?',
                    icon: Icons.delete_outline,
                    content: const SizedBox(
                      height: 400,
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: Text('End of details'),
                      ),
                    ),
                    actions: [
                      AppDialogAction(
                        label: 'Cancel',
                        onPressed: () => Navigator.pop(dialogContext, false),
                      ),
                      AppDialogAction.destructive(
                        label: 'Delete account',
                        onPressed: () => Navigator.pop(dialogContext, true),
                      ),
                    ],
                  ),
                );
              },
              child: const Text('Open dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open dialog'));
    await tester.pumpAndSettle();

    final detailsEnd = find.text('End of details');
    final scrollViewport = tester.getRect(find.byType(SingleChildScrollView));
    expect(scrollViewport.contains(tester.getCenter(detailsEnd)), isFalse);
    await tester.ensureVisible(detailsEnd);
    await tester.pumpAndSettle();
    expect(scrollViewport.contains(tester.getCenter(detailsEnd)), isTrue);

    final cancel = find.widgetWithText(OutlinedButton, 'Cancel');
    final submit = find.widgetWithText(FilledButton, 'Delete account');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();

    final cancelBounds = tester.getRect(cancel);
    final submitBounds = tester.getRect(submit);
    expect(cancelBounds.right, lessThan(submitBounds.left));
    expect(cancelBounds.top, submitBounds.top);
    expect(cancelBounds.height, submitBounds.height);
    expect(scrollViewport.contains(submitBounds.center), isTrue);
    expect(tester.takeException(), isNull);

    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(confirmed, isTrue);
  });
}
