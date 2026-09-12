import 'package:flutter/material.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../domain/entities/operational_message.dart';

class OperationalMessageSelector extends StatelessWidget {
  const OperationalMessageSelector({
    super.key,
    required this.selectedType,
    required this.onChanged,
    this.enabled = true,
    this.options = OperationalMessageType.values,
  });

  final OperationalMessageType? selectedType;
  final ValueChanged<OperationalMessageType> onChanged;
  final bool enabled;
  final List<OperationalMessageType> options;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Mensaje rápido', style: theme.textTheme.titleSmall),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final type in options)
              ChoiceChip(
                key: ValueKey<String>(
                  'operational_message_type_${type.apiValue}',
                ),
                label: Text(type.label),
                selected: selectedType == type,
                onSelected: enabled ? (_) => onChanged(type) : null,
                tooltip: type.label,
              ),
          ],
        ),
      ],
    );
  }
}
