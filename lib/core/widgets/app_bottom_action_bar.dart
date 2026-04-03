import 'package:flutter/material.dart';

import '../ui/app_tokens.dart';

class AppBottomActionBar extends StatelessWidget {
  const AppBottomActionBar({
    super.key,
    required this.leading,
    required this.trailing,
  });

  final Widget leading;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: AppInsets.bottomBarSafeArea,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.bottomBarBackground,
          borderRadius: BorderRadius.circular(AppRadii.bottomBar),
          boxShadow: const [
            BoxShadow(
              color: AppColors.bottomBarShadow,
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Padding(
          padding: AppInsets.bottomBarContent,
          child: Row(
            children: [
              Expanded(child: leading),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}
