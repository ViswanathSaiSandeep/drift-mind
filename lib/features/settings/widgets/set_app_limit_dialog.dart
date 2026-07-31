import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../models/app_limit.dart';
import '../provider/app_limit_provider.dart';

class SetAppLimitDialog extends ConsumerStatefulWidget {
  final String packageName;
  final String appName;
  final AppLimit? existingLimit;

  const SetAppLimitDialog({
    super.key,
    required this.packageName,
    required this.appName,
    this.existingLimit,
  });

  @override
  ConsumerState<SetAppLimitDialog> createState() => _SetAppLimitDialogState();
}

class _SetAppLimitDialogState extends ConsumerState<SetAppLimitDialog> {
  late int _selectedMinutes;
  late bool _isEnabled;

  final List<int> _presetMinutes = [15, 30, 45, 60, 90, 120, 180];

  @override
  void initState() {
    super.initState();
    _selectedMinutes = widget.existingLimit?.limitMinutes ?? 30;
    _isEnabled = widget.existingLimit?.isEnabled ?? true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.timer_outlined, color: theme.colorScheme.primary),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.appName,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        widget.packageName,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              'Daily Time Limit',
              style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            // Preset Chips
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _presetMinutes.map((mins) {
                final isSelected = _selectedMinutes == mins;
                final label = mins < 60 ? '${mins}m' : '${mins ~/ 60}h${mins % 60 != 0 ? ' ${mins % 60}m' : ''}';
                return ChoiceChip(
                  label: Text(label),
                  selected: isSelected,
                  onSelected: (selected) {
                    if (selected) {
                      setState(() {
                        _selectedMinutes = mins;
                      });
                    }
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            // Custom Slider
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Duration:', style: TextStyle(fontWeight: FontWeight.w500)),
                Text(
                  _selectedMinutes < 60
                      ? '$_selectedMinutes mins'
                      : '${_selectedMinutes ~/ 60}h ${_selectedMinutes % 60}m',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
            Slider(
              value: _selectedMinutes.toDouble(),
              min: 5,
              max: 300,
              divisions: 59, // 5 minute steps
              label: '$_selectedMinutes min',
              onChanged: (val) {
                setState(() {
                  _selectedMinutes = val.toInt();
                });
              },
            ),
            const SizedBox(height: 12),

            // Enable Toggle
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Limit Active'),
              subtitle: const Text('Enforce screen lock when limit is reached'),
              value: _isEnabled,
              onChanged: (val) {
                setState(() {
                  _isEnabled = val;
                });
              },
            ),
            const SizedBox(height: 24),

            // Dialog Actions
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (widget.existingLimit != null)
                  TextButton.icon(
                    onPressed: () async {
                      await ref
                          .read(appLimitsNotifierProvider.notifier)
                          .removeLimit(widget.packageName);
                      if (context.mounted) Navigator.pop(context);
                    },
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    label: const Text('Remove', style: TextStyle(color: Colors.red)),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () async {
                    final newLimit = AppLimit(
                      packageName: widget.packageName,
                      appName: widget.appName,
                      limitMinutes: _selectedMinutes,
                      isEnabled: _isEnabled,
                    );
                    await ref.read(appLimitsNotifierProvider.notifier).setLimit(newLimit);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Save Limit'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
