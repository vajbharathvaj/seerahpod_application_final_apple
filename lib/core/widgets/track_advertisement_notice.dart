import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

class TrackAdvertisementNotice extends StatelessWidget {
  final bool visible;
  final double topSpacing;

  const TrackAdvertisementNotice({
    super.key,
    required this.visible,
    this.topSpacing = 6,
  });

  @override
  Widget build(BuildContext context) {
    if (!visible) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: EdgeInsets.only(top: topSpacing),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: AppColors.primaryGreen.withOpacity(0.12),
          border: Border.all(
            color: AppColors.primaryGreen.withOpacity(0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.campaign_rounded,
              size: 12,
              color: AppColors.primaryGreen,
            ),
            const SizedBox(width: 5),
            Text(
              'Advertisement',
              style: AppTextStyles.subtitle.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryGreen,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
