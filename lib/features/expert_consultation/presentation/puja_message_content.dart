import 'package:flutter/material.dart';

import '../../../data/models/puja.dart';
import '../../../presentation/router/app_router.dart';
import '../../../presentation/screens/puja/widgets/puja_list_card.dart';
import '../../../services/time_format_service.dart';

/// Rich content for the shared message bubble. Both live chat and saved
/// transcripts reuse the catalog card and open the existing Puja details flow.
class PujaMessageContent extends StatelessWidget {
  const PujaMessageContent({
    super.key,
    required this.puja,
    required this.foregroundColor,
  });

  final Puja puja;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    void openPuja() =>
        Navigator.of(context).pushNamed(AppRouter.detail, arguments: puja.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                'Puja recommendation',
                style: TextStyle(color: foregroundColor, fontSize: 12),
              ),
              if (puja.isPopular)
                Text(
                  'Popular',
                  style: TextStyle(
                    color: foregroundColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
        PujaListCard(puja: puja, onTap: openPuja),
        if (puja.pujaDate.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              TimeFormatService.formatDate(puja.pujaDate),
              style: TextStyle(color: foregroundColor, fontSize: 12),
            ),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: openPuja,
            style: TextButton.styleFrom(foregroundColor: foregroundColor),
            label: const Text('View Puja'),
            icon: const Icon(Icons.chevron_right, size: 18),
            iconAlignment: IconAlignment.end,
          ),
        ),
      ],
    );
  }
}
