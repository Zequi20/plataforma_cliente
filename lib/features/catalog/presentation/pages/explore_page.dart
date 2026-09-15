import 'package:flutter/material.dart';

import 'home_search_page.dart';

/// Dedicated root section for discovering products, services and commerces.
///
/// Search, category filters and result rendering remain implemented by
/// [HomeSearchPage] so contextual search actions from Home share exactly the
/// same behavior as the Explore tab.
class ExplorePage extends StatelessWidget {
  const ExplorePage({
    super.key,
    String initialQuery = '',
    String? initialCategoryId,
    bool servicesOnly = false,
    bool autoFocus = false,
  }) : _initialQuery = initialQuery,
       _initialCategoryId = initialCategoryId,
       _servicesOnly = servicesOnly,
       _autoFocus = autoFocus;

  final String _initialQuery;
  final String? _initialCategoryId;
  final bool _servicesOnly;
  final bool _autoFocus;

  @override
  Widget build(BuildContext context) {
    return HomeSearchPage(
      initialQuery: _initialQuery,
      initialCategoryId: _initialCategoryId,
      servicesOnly: _servicesOnly,
      appBarTitle: 'Explorar',
      autoFocus: _autoFocus,
    );
  }
}
