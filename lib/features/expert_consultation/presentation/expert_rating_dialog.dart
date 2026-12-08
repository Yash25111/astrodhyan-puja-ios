import 'package:flutter/material.dart';

import '../../../app_colors.dart';
import '../../../constants.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/app_rating.dart';
import '../../../widgets/app_text_field.dart';
import '../data/expert_account_repository.dart';
import '../domain/consultation.dart';
import 'expert_account_widgets.dart';
import 'expert_widgets.dart';

class ExpertRatingDialog extends StatefulWidget {
  const ExpertRatingDialog({
    super.key,
    required this.expert,
    required this.repository,
  });

  final PujaExpert expert;
  final ExpertAccountRepository repository;

  static Future<bool?> show(
    BuildContext context, {
    required PujaExpert expert,
    required ExpertAccountRepository repository,
  }) => AppDialog.show<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => ExpertRatingDialog(expert: expert, repository: repository),
  );

  @override
  State<ExpertRatingDialog> createState() => _ExpertRatingDialogState();
}

class _ExpertRatingDialogState extends State<ExpertRatingDialog> {
  static const _ratingLabels = [
    'Tap a star to rate',
    'Very bad',
    'Bad',
    'Average',
    'Good',
    'Excellent',
  ];

  final _review = TextEditingController();
  int _rating = 0;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _review.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || _rating == 0) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.repository.submitExpertReview(
        expertId: widget.expert.id,
        rating: _rating,
        review: _review.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = expertAccountError(
          error,
          'Could not submit your review. Please try again.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_submitting,
    child: AppDialog(
      title: 'Rate your expert',
      icon: Icons.star_outline,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppConstants.gapMedium,
        children: [
          ExpertAvatar(expert: widget.expert),
          Text(widget.expert.name, textAlign: TextAlign.center),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: AppRating(
              rating: _rating.toDouble(),
              allowInteraction: !_submitting,
              onRatingChanged: (rating) =>
                  setState(() => _rating = rating.toInt()),
            ),
          ),
          Text(_ratingLabels[_rating], textAlign: TextAlign.center),
          AppTextField(
            controller: _review,
            labelText: 'Share your experience (optional)',
            enabled: !_submitting,
            maxLines: 3,
            maxLength: 300,
          ),
          if (_error case final error?)
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: const TextStyle(color: AppColors.error),
              ),
            ),
        ],
      ),
      actions: [
        AppDialogAction(
          label: 'Skip',
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).pop(false),
        ),
        AppDialogAction.primary(
          label: 'Submit',
          onPressed: _rating > 0 ? _submit : null,
          loading: _submitting,
        ),
      ],
    ),
  );
}
