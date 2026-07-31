import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../provider/app_limit_provider.dart';
import '../../analytics/provider/usage_provider.dart' show qwenModelServiceProvider;
import 'app_limit_list_screen.dart';
import '../../../services/ai/qwen_model_service.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(usageAccessPermissionProvider);
      ref.invalidate(overlayPermissionProvider);
      ref.invalidate(isLockServiceRunningProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appLimitsAsync = ref.watch(appLimitsNotifierProvider);
    final isServiceRunningAsync = ref.watch(isLockServiceRunningProvider);
    final hasUsageAccessAsync = ref.watch(usageAccessPermissionProvider);
    final hasOverlayAccessAsync = ref.watch(overlayPermissionProvider);

    final activeLimitsCount = appLimitsAsync.when(
      data: (limits) => limits.where((l) => l.isEnabled).length,
      loading: () => 0,
      error: (_, __) => 0,
    );

    final isServiceRunning = isServiceRunningAsync.value ?? false;
    final hasUsageAccess = hasUsageAccessAsync.value ?? false;
    final hasOverlayAccess = hasOverlayAccessAsync.value ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings & App Limits'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status Header
            _buildStatusCard(context, ref, isServiceRunning, activeLimitsCount),
            const SizedBox(height: 24),

            // Option 1: App Limits & Restriction Rules
            Text(
              'App Limit Rules',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 12),
            Card(
              elevation: 0,
              color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                leading: CircleAvatar(
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Icon(Icons.timer, color: theme.colorScheme.primary),
                ),
                title: const Text(
                  'Set Screen Limit Time for Individual Apps',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  activeLimitsCount == 0
                      ? 'No active app limits set. Tap to configure limits.'
                      : '$activeLimitsCount individual app ${activeLimitsCount == 1 ? 'limit' : 'limits'} configured.',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const AppLimitListScreen(),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),

            // Option 2: Protection Service & Permissions
            Text(
              'App Lock & Protection Settings',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 12),

            Card(
              elevation: 0,
              color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              child: Column(
                children: [
                  // Master Service Toggle
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    title: const Text(
                      'App Lock Protection Service',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text('Background service that locks apps exceeding time limits'),
                    value: isServiceRunning,
                    onChanged: (val) async {
                      final service = ref.read(appLimitServiceProvider);
                      if (val) {
                        await service.startLockService();
                      } else {
                        await service.stopLockService();
                      }
                      ref.invalidate(isLockServiceRunningProvider);
                    },
                  ),
                  const Divider(height: 1),

                  // Permission Status 1: Usage Access
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                    leading: Icon(
                      hasUsageAccess ? Icons.check_circle : Icons.warning_amber_rounded,
                      color: hasUsageAccess ? Colors.green : Colors.orange,
                    ),
                    title: const Text('Usage Access Permission'),
                    subtitle: Text(hasUsageAccess ? 'Granted' : 'Required to track app time'),
                    trailing: !hasUsageAccess
                        ? TextButton(
                            onPressed: () async {
                              await ref.read(usageServiceProvider).openSettings();
                              ref.invalidate(usageAccessPermissionProvider);
                            },
                            child: const Text('Grant'),
                          )
                        : null,
                  ),
                  const Divider(height: 1),

                  // Permission Status 2: Overlay Permission
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                    leading: Icon(
                      hasOverlayAccess ? Icons.check_circle : Icons.warning_amber_rounded,
                      color: hasOverlayAccess ? Colors.green : Colors.orange,
                    ),
                    title: const Text('Display Over Other Apps (Overlay)'),
                    subtitle: Text(hasOverlayAccess ? 'Granted' : 'Required to show lock screen'),
                    trailing: !hasOverlayAccess
                        ? TextButton(
                            onPressed: () async {
                              await ref.read(appLimitServiceProvider).openOverlaySettings();
                              ref.invalidate(overlayPermissionProvider);
                            },
                            child: const Text('Grant'),
                          )
                        : null,
                  ),
                  const Divider(height: 1),

                  // Permission Status 3: Xiaomi / OEM Background Popup Permission
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                    leading: const Icon(
                      Icons.settings_system_daydream,
                      color: Colors.blueAccent,
                    ),
                    title: const Text('Xiaomi / HyperOS Background Popups'),
                    subtitle: const Text('Required on Xiaomi/Samsung for background lock popups'),
                    trailing: TextButton(
                      onPressed: () async {
                        await ref.read(appLimitServiceProvider).openOemPermissions();
                      },
                      child: const Text('Configure'),
                    ),
                  ),
                  const Divider(height: 1),

                  // Security PIN Setup
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    leading: const Icon(Icons.lock_outline),
                    title: const Text('Set Unlock Security PIN'),
                    subtitle: const Text('4-digit PIN required for 15-min limit extensions'),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: () {
                      _showSetPinDialog(context, ref);
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Option 3: On-Device Qwen SLM Model Manager
            Text(
              'On-Device AI Model (Qwen SLM)',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 12),
            _buildQwenModelCard(context, ref),
          ],
        ),
      ),
    );
  }

  Widget _buildQwenModelCard(BuildContext context, WidgetRef ref) {
    final qwenService = ref.watch(qwenModelServiceProvider);

    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  backgroundColor: Colors.purple,
                  child: Icon(Icons.psychology, color: Colors.white),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        QwenModelService.modelName,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Hugging Face: Qwen/Qwen2.5-0.5B-Instruct-GGUF',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              '100% On-Device AI Execution • Zero API Keys • 100% Private',
              style: TextStyle(fontSize: 13, color: Colors.cyan, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            StreamBuilder<QwenModelProgress>(
              stream: qwenService.progressStream,
              builder: (context, snapshot) {
                if (snapshot.hasData) {
                  final data = snapshot.data!;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LinearProgressIndicator(value: data.progress),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              data.statusMessage,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                            ),
                          ),
                          Text(
                            data.formattedProgress,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ],
                  );
                }

                return FutureBuilder<bool>(
                  future: qwenService.isModelDownloaded(),
                  builder: (context, asyncSnapshot) {
                    final isDownloaded = asyncSnapshot.data ?? false;

                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              isDownloaded ? Icons.check_circle : Icons.cloud_download_outlined,
                              color: isDownloaded ? Colors.green : Colors.orange,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              isDownloaded ? 'Model Downloaded' : 'Not Downloaded',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        ElevatedButton.icon(
                          icon: Icon(isDownloaded ? Icons.refresh : Icons.download),
                          label: Text(isDownloaded ? 'Re-Download' : 'Download'),
                          onPressed: () {
                            qwenService.downloadQwenModel();
                          },
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard(
    BuildContext context,
    WidgetRef ref,
    bool isServiceRunning,
    int activeLimitsCount,
  ) {
    final theme = Theme.of(context);
    final isProtected = isServiceRunning && activeLimitsCount > 0;

    return Card(
      elevation: 0,
      color: isProtected
          ? Colors.green.withValues(alpha: 0.1)
          : theme.colorScheme.primaryContainer.withValues(alpha: 0.2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Row(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: isProtected ? Colors.green : theme.colorScheme.primary,
              child: Icon(
                isProtected ? Icons.shield : Icons.shield_outlined,
                color: Colors.white,
                size: 28,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isProtected ? 'Protection Service Active' : 'Protection Service Idle',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isProtected ? Colors.green : theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isProtected
                        ? 'Actively monitoring $activeLimitsCount app ${activeLimitsCount == 1 ? 'limit' : 'limits'}'
                        : 'Enable service & set app limits below',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSetPinDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Set 4-Digit Security PIN'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Enter a 4-digit PIN to restrict limit extensions on locked apps:'),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              maxLength: 4,
              obscureText: true,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Enter 4-digit PIN (e.g. 1234)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final pin = controller.text.trim();
              if (pin.length == 4 && int.tryParse(pin) != null) {
                await ref.read(appLimitServiceProvider).setSecurityPin(pin);
                if (context.mounted) {
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Security PIN saved successfully')),
                  );
                }
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter a valid 4-digit numeric PIN')),
                );
              }
            },
            child: const Text('Save PIN'),
          ),
        ],
      ),
    );
  }
}
