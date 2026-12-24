import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app_colors.dart';
import '../../../widgets/home_section_header.dart';
import '../domain/consultation.dart';
import 'expert_widgets.dart';

class HomeExpertSection extends StatelessWidget {
  const HomeExpertSection({
    super.key,
    required this.experts,
    required this.onViewAll,
    required this.onConnect,
  });

  final List<PujaExpert> experts;
  final VoidCallback onViewAll;
  final ValueChanged<PujaExpert> onConnect;

  @override
  Widget build(BuildContext context) {
    // Leave part of the next card visible on phones and allow larger text
    // to increase the card width and the natural height of the row.
    final width = math.max(
      (MediaQuery.sizeOf(context).width * .28).clamp(112.0, 136.0),
      MediaQuery.textScalerOf(context).scale(13) * 7,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HomeSectionHeader(title: 'Talk with Experts', onViewAll: onViewAll),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 14),
          child: Row(
            spacing: 8,
            children: [
              // Home experts · Step 9. Show the photo and name from the
              // dashboard. Connect passes the selected expert to the profile,
              // where the user can see live chat and call availability.
              for (final expert in experts)
                SizedBox(
                  width: width,
                  child: _ExpertCard(
                    expert: expert,
                    onTap: () => onConnect(expert),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ExpertCard extends StatelessWidget {
  const _ExpertCard({required this.expert, required this.onTap});

  final PujaExpert expert;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.background,
      elevation: 1,
      shadowColor: AppColors.paleOrange,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFFAD9C3)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 11),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: ExpertAvatar(expert: expert, radius: 34)),
                const SizedBox(height: 8),
                Text(
                  expert.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.heading,
                    fontWeight: FontWeight.normal,
                    fontSize: 13,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 9),
                // The whole card stays tappable, including the outlined label.
                const DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: StadiumBorder(
                      side: BorderSide(color: AppColors.primary, width: 1.2),
                    ),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 7),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Connect',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.primaryDark,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
