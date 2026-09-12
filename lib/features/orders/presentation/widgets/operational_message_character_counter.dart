import 'package:flutter/material.dart';

class OperationalMessageCharacterCounter extends StatelessWidget {
  const OperationalMessageCharacterCounter({
    super.key,
    required this.text,
    this.maxLength = 300,
  });

  final String text;
  final int maxLength;

  int get characterCount => text.runes.length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isOverLimit = characterCount > maxLength;
    final isNearLimit = characterCount >= (maxLength * .9).ceil();
    final color = isOverLimit
        ? scheme.error
        : isNearLimit
        ? scheme.tertiary
        : scheme.onSurfaceVariant;

    return Semantics(
      label: '$characterCount de $maxLength caracteres',
      value: isOverLimit ? 'Límite superado' : null,
      child: Align(
        alignment: Alignment.centerRight,
        child: Text(
          '$characterCount/$maxLength',
          style: theme.textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: isNearLimit ? FontWeight.w600 : null,
          ),
        ),
      ),
    );
  }
}
