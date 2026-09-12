import 'package:flutter/material.dart';

import '../../../../core/ui/app_tokens.dart';

class OperationalMessageStatusIndicator extends StatelessWidget {
  const OperationalMessageStatusIndicator({
    super.key,
    required this.isOutgoing,
    required this.isRead,
  });

  final bool isOutgoing;
  final bool isRead;

  @override
  Widget build(BuildContext context) {
    if (!isOutgoing && isRead) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final label = isOutgoing ? 'Enviado' : 'No leído';
    final icon = isOutgoing ? Icons.check_rounded : null;

    return Semantics(
      label: label,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Icon(icon, size: 16, color: scheme.primary)
          else
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
              ),
            ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
