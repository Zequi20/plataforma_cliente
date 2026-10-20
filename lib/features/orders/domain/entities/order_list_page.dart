import 'package:flutter/foundation.dart';

import 'order_summary.dart';

/// `scope` of `GET /orders` (H11).
enum OrderListScope {
  /// Not DELIVERED/CANCELED. Loaded completely so no active order is hidden.
  active('active'),

  /// DELIVERED/CANCELED, paginated on demand.
  history('history'),
  all('all');

  const OrderListScope(this.apiValue);

  final String apiValue;
}

/// One keyset page. [nextCursor] is opaque and stable under inserts and
/// status changes; it is null on the last page.
@immutable
class OrderListPage {
  const OrderListPage({
    required this.orders,
    this.nextCursor,
    this.hasMore = false,
  });

  final List<OrderSummary> orders;
  final String? nextCursor;
  final bool hasMore;
}
