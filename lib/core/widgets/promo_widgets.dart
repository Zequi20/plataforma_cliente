import 'package:flutter/material.dart';

import '../ui/app_tokens.dart';
import '../ui/promo_models.dart';
import 'app_shimmer_placeholder.dart';

enum PromoBannerVariant { light, primary, image }

class PromoBanner extends StatelessWidget {
  const PromoBanner({
    super.key,
    required this.promo,
    this.onTap,
    this.variant = PromoBannerVariant.light,
    this.compact = false,
  });
  final PromoData promo;
  final VoidCallback? onTap;
  final PromoBannerVariant variant;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (!promo.hasContent) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final foreground = variant == PromoBannerVariant.primary
        ? scheme.onPrimary
        : scheme.onSurface;
    final background = variant == PromoBannerVariant.primary
        ? scheme.primary
        : variant == PromoBannerVariant.image
        ? scheme.surfaceContainerHighest
        : scheme.surface;
    return Material(
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.large),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: [
            if (promo.imageUrl != null && promo.imageUrl!.trim().isNotEmpty)
              _PromoImage(
                url: promo.imageUrl!,
                width: compact ? 80 : 104,
                height: compact ? 72 : 92,
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (promo.title?.trim().isNotEmpty ?? false)
                      Text(
                        promo.title!.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(
                          context,
                        ).textTheme.titleSmall?.copyWith(color: foreground),
                      ),
                    if (promo.description?.trim().isNotEmpty ?? false) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        promo.description!.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: foreground.withValues(alpha: .82),
                        ),
                      ),
                    ],
                    if (promo.action.type != PromoActionType.none) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        promo.ctaLabel ?? 'Ver más',
                        style: Theme.of(
                          context,
                        ).textTheme.labelLarge?.copyWith(color: foreground),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (onTap != null)
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.lg),
                child: Icon(Icons.arrow_forward_rounded, color: foreground),
              ),
          ],
        ),
      ),
    );
  }
}

class PromoHeroCard extends StatelessWidget {
  const PromoHeroCard({super.key, required this.promo, this.icon, this.onTap});
  final PromoData promo;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (!promo.hasContent) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primary,
      borderRadius: BorderRadius.circular(AppRadii.large),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.large),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Row(
            children: [
              Icon(
                icon ?? Icons.local_offer_rounded,
                color: scheme.onPrimary,
                size: 34,
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (promo.title?.trim().isNotEmpty ?? false)
                      Text(
                        promo.title!.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: scheme.onPrimary,
                        ),
                      ),
                    if (promo.description?.trim().isNotEmpty ?? false) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        promo.description!.trim(),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.onPrimary.withValues(alpha: .86),
                        ),
                      ),
                    ],
                    if (promo.action.type != PromoActionType.none) ...[
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        promo.ctaLabel ?? 'Explorar',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: scheme.onPrimary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PromoCompactCard extends StatelessWidget {
  const PromoCompactCard({super.key, required this.promo, this.onTap});
  final PromoData promo;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => PromoBanner(
    promo: promo,
    onTap: onTap,
    variant: PromoBannerVariant.light,
    compact: true,
  );
}

class AnnouncementBanner extends StatelessWidget {
  const AnnouncementBanner({super.key, required this.promo, this.onTap});
  final PromoData promo;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => PromoBanner(
    promo: promo,
    onTap: onTap,
    variant: PromoBannerVariant.primary,
  );
}

class _PromoImage extends StatelessWidget {
  const _PromoImage({
    required this.url,
    required this.width,
    required this.height,
  });
  final String url;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => Image.network(
    url,
    width: width,
    height: height,
    fit: BoxFit.cover,
    loadingBuilder: (context, child, progress) => progress == null
        ? child
        : AppShimmerPlaceholder(
            width: width,
            height: height,
            borderRadius: BorderRadius.zero,
          ),
    errorBuilder: (_, _, _) => Container(
      width: width,
      height: height,
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Icon(
        Icons.local_offer_outlined,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}
