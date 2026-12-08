import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../constants.dart';

class AppDialogAction {
  const AppDialogAction({required this.label, required this.onPressed})
    : _fill = null,
      loading = false;

  const AppDialogAction.primary({
    required this.label,
    required this.onPressed,
    this.loading = false,
  }) : _fill = AppColors.primaryDark;

  const AppDialogAction.destructive({
    required this.label,
    required this.onPressed,
  }) : _fill = AppColors.error,
       loading = false;

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final Color? _fill;
}

class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.title,
    this.icon,
    this.content,
    this.actions = const [],
  });

  final String title;
  final IconData? icon;
  final Widget? content;
  final List<AppDialogAction> actions;

  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool barrierDismissible = true,
  }) {
    return showDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: builder,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 440),
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppConstants.paddingMedium,
        vertical: AppConstants.paddingLarge,
      ),
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
      ),
      titleTextStyle: Theme.of(context).textTheme.titleLarge?.copyWith(
        color: AppColors.heading,
        fontSize: AppConstants.headingSmall,
        fontWeight: FontWeight.w700,
      ),
      title: Row(
        spacing: AppConstants.gapMedium,
        children: [
          if (icon case final headerIcon?)
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppConstants.paddingSmall),
                child: Icon(headerIcon, color: AppColors.primaryDark),
              ),
            ),
          Expanded(child: Text(title)),
        ],
      ),
      contentTextStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: AppColors.subheading,
        height: 1.4,
      ),
      contentPadding: const EdgeInsets.fromLTRB(
        AppConstants.paddingLarge,
        AppConstants.paddingMedium,
        AppConstants.paddingLarge,
        AppConstants.paddingLarge,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppConstants.gapXLarge,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?content,
          if (actions.isNotEmpty)
            IntrinsicHeight(
              child: Row(
                spacing: AppConstants.gapMedium,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final action in actions)
                    Expanded(child: _DialogActionButton(action: action)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DialogActionButton extends StatelessWidget {
  const _DialogActionButton({required this.action});

  final AppDialogAction action;

  @override
  Widget build(BuildContext context) {
    final fill = action._fill;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
    );
    const minimumSize = Size(0, AppConstants.buttonHeight);
    const padding = EdgeInsets.symmetric(
      horizontal: AppConstants.paddingSmall,
      vertical: AppConstants.gapMedium,
    );
    final label = Text(action.label, textAlign: TextAlign.center);

    if (fill == null) {
      return OutlinedButton(
        onPressed: action.onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.text,
          disabledForegroundColor: AppColors.grey,
          side: const BorderSide(color: AppColors.border),
          minimumSize: minimumSize,
          padding: padding,
          shape: shape,
        ),
        child: label,
      );
    }

    return FilledButton(
      onPressed: action.loading ? null : action.onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: fill,
        foregroundColor: AppColors.white,
        disabledBackgroundColor: AppColors.lightGrey,
        disabledForegroundColor: AppColors.subheading,
        minimumSize: minimumSize,
        padding: padding,
        shape: shape,
      ),
      child: action.loading
          ? SizedBox.square(
              dimension: AppConstants.iconSmall,
              child: CircularProgressIndicator(
                color: fill,
                strokeWidth: 2,
                semanticsLabel: action.label,
              ),
            )
          : label,
    );
  }
}
