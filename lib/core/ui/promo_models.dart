enum PromoType { campaign, discount, benefit, announcement }

enum PromoActionType { commerce, category, service, url, screen, none }

class PromoAction {
  const PromoAction({required this.type, this.value});
  final PromoActionType type;
  final String? value;
}

class PromoData {
  const PromoData({
    required this.id,
    this.title,
    this.description,
    this.imageUrl,
    this.ctaLabel,
    this.type = PromoType.campaign,
    this.action = const PromoAction(type: PromoActionType.none),
    this.enabled = true,
  });

  final String id;
  final String? title;
  final String? description;
  final String? imageUrl;
  final String? ctaLabel;
  final PromoType type;
  final PromoAction action;
  final bool enabled;

  /// Returns false for disabled or empty campaigns so their placement can
  /// collapse without reserving an empty gap in a scroll view.
  bool get hasContent {
    if (!enabled) return false;
    return (title?.trim().isNotEmpty ?? false) ||
        (description?.trim().isNotEmpty ?? false) ||
        (imageUrl?.trim().isNotEmpty ?? false) ||
        action.type != PromoActionType.none;
  }
}
