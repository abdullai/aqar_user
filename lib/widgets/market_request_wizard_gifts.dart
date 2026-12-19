import 'package:flutter/material.dart';

import 'app_shimmer.dart';

/// خيط الكثيب: خط رملي يطول مع الخطوة، يميّز معالج الطلب عن النماذج العامة.
class DuneStepThread extends StatelessWidget {
  const DuneStepThread({
    super.key,
    required this.step,
    required this.total,
  });

  final int step;
  final int total;

  @override
  Widget build(BuildContext context) {
    final span = total <= 0 ? 1.0 : (step.clamp(1, total) / total);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
        width: 28 + (84 * span),
        height: 3,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          gradient: const LinearGradient(
            colors: [Color(0xFFC4A35A), Color(0xFF0F766E)],
          ),
        ),
      ),
    );
  }
}

/// ختم السعف: علامة الطلب الفوري، أخضر نخيل وحافة ذهبية.
class PalmCreditSeal extends StatelessWidget {
  const PalmCreditSeal({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0F766E).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFC4A35A), width: 1.2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: cs.surface,
              border: Border.all(color: const Color(0xFF0F766E), width: 1.4),
            ),
            child: const Icon(
              Icons.spa_outlined,
              size: 18,
              color: Color(0xFF0F766E),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// عظام تحميل لحقول المعالج قبل وصول القوائم.
class WizardBoneStack extends StatelessWidget {
  const WizardBoneStack({super.key, this.count = 3});

  final int count;

  @override
  Widget build(BuildContext context) {
    final bone = Theme.of(context)
        .colorScheme
        .surfaceContainerHigh
        .withValues(alpha: 0.95);
    return AqarShimmer.wrap(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < count; i++) ...[
            Container(
              height: i == 0 ? 18 : 52,
              width: i == 0 ? 160 : double.infinity,
              decoration: BoxDecoration(
                color: bone,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            if (i < count - 1) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

/// شريط علوي أثناء النشر. يبقى فوق النموذج والأزرار مقفلة تحته.
class PublishingTopBanner extends StatelessWidget {
  const PublishingTopBanner({super.key, required this.isAr});

  final bool isAr;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      elevation: 6,
      color: const Color(0xFF0F766E),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Row(
            children: [
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isAr ? 'جاري النشر' : 'Publishing',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
              ),
              Icon(Icons.lock_outline, color: cs.surface.withValues(alpha: 0.9), size: 18),
            ],
          ),
        ),
      ),
    );
  }
}
