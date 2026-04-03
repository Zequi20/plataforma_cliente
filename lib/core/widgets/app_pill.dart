import 'package:flutter/material.dart';

import '../ui/app_tokens.dart';

class AppPill extends StatelessWidget {
  const AppPill({
    super.key,
    required this.child,
    this.color = AppColors.pillSurface,
    this.padding = AppInsets.pillCompact,
  });

  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class AppIconLabelPill extends StatelessWidget {
  const AppIconLabelPill({
    super.key,
    required this.icon,
    required this.label,
    this.padding = AppInsets.pillDefault,
    this.iconSize = 14,
    this.gap = 5,
    this.iconColor = AppColors.pillContent,
    this.textStyle = const TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: AppColors.pillContent,
    ),
    this.backgroundColor = AppColors.pillSurface,
  });

  final IconData icon;
  final String label;
  final EdgeInsetsGeometry padding;
  final double iconSize;
  final double gap;
  final Color iconColor;
  final TextStyle textStyle;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return AppPill(
      color: backgroundColor,
      padding: padding,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: iconSize, color: iconColor),
          SizedBox(width: gap),
          Text(label, style: textStyle),
        ],
      ),
    );
  }
}
