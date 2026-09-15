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
    final colorScheme = Theme.of(context).colorScheme;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: SafeArea(
        top: false,
        minimum: AppInsets.bottomBarSafeArea,
        child: Material(
          color: colorScheme.surface,
          elevation: AppElevations.bottomBar,
          shadowColor: colorScheme.shadow.withValues(alpha: 0.12),
          surfaceTintColor: colorScheme.surfaceTint,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.bottomBar),
            side: BorderSide(color: colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: AppInsets.bottomBarContent,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final textScale = MediaQuery.textScalerOf(context).scale(1);
                final useVerticalLayout =
                    constraints.maxWidth < 360 || textScale > 1.25;

                if (useVerticalLayout) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [leading, const SizedBox(height: 8), trailing],
                  );
                }

                return Row(
                  children: [
                    Expanded(child: leading),
                    const SizedBox(width: 12),
                    Flexible(child: trailing),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
