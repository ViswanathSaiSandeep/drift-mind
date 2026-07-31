import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../models/app_limit.dart';
import '../../../models/usage_data.dart';
import '../../analytics/provider/usage_provider.dart';
import '../provider/app_limit_provider.dart';
import '../widgets/set_app_limit_dialog.dart';

class AppLimitListScreen extends ConsumerStatefulWidget {
  const AppLimitListScreen({super.key});

  @override
  ConsumerState<AppLimitListScreen> createState() => _AppLimitListScreenState();
}

class _AppLimitListScreenState extends ConsumerState<AppLimitListScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _showOnlyLimited = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final usageStatsAsync = ref.watch(usageStatsProvider);
    final limitsAsync = ref.watch(appLimitsNotifierProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('App Time Limits'),
      ),
      body: Column(
        children: [
          // Search & Filter Header
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: (val) {
                    setState(() {
                      _searchQuery = val.trim().toLowerCase();
                    });
                  },
                  decoration: InputDecoration(
                    hintText: 'Search app name or package...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {
                                _searchQuery = '';
                              });
                            },
                          )
                        : null,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    filled: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    FilterChip(
                      label: const Text('All Apps'),
                      selected: !_showOnlyLimited,
                      onSelected: (val) {
                        setState(() {
                          _showOnlyLimited = false;
                        });
                      },
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('Apps with Limits'),
                      selected: _showOnlyLimited,
                      onSelected: (val) {
                        setState(() {
                          _showOnlyLimited = true;
                        });
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Main App List
          Expanded(
            child: usageStatsAsync.when(
              data: (apps) {
                final configuredLimits = limitsAsync.value ?? [];
                final limitMap = {for (var l in configuredLimits) l.packageName: l};

                // Merge usage apps with any configured limits not in recent usage list
                final Set<String> packageNames = apps.map((a) => a.packageName).toSet();
                final mergedApps = List<UsageData>.from(apps);

                for (var limit in configuredLimits) {
                  if (!packageNames.contains(limit.packageName)) {
                    mergedApps.add(
                      UsageData(
                        packageName: limit.packageName,
                        appName: limit.appName,
                        totalTimeVisible: Duration.zero,
                        lastUsed: DateTime.now(),
                      ),
                    );
                  }
                }

                // Filter list based on search and chip filter
                final filtered = mergedApps.where((app) {
                  final matchesSearch = app.appName.toLowerCase().contains(_searchQuery) ||
                      app.packageName.toLowerCase().contains(_searchQuery);
                  if (_showOnlyLimited) {
                    return matchesSearch && limitMap.containsKey(app.packageName);
                  }
                  return matchesSearch;
                }).toList();

                if (filtered.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.app_blocking_outlined, size: 64, color: theme.colorScheme.outline),
                        const SizedBox(height: 16),
                        Text(
                          _showOnlyLimited ? 'No app limits configured yet' : 'No matching apps found',
                          style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.outline),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  itemCount: filtered.length,
                  separatorBuilder: (context, index) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final app = filtered[index];
                    final limit = limitMap[app.packageName];
                    return _buildAppItem(context, ref, app, limit);
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, st) => Center(child: Text('Error loading apps: $err')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppItem(
    BuildContext context,
    WidgetRef ref,
    UsageData app,
    AppLimit? limit,
  ) {
    final theme = Theme.of(context);
    final int usedMins = app.totalTimeVisible.inMinutes;
    final int? limitMins = limit?.limitMinutes;
    final bool isEnabled = limit?.isEnabled ?? false;
    final bool isOverLimit = isEnabled && limitMins != null && usedMins >= limitMins;

    final double progress = (limitMins != null && limitMins > 0)
        ? (usedMins / limitMins).clamp(0.0, 1.0)
        : 0.0;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isOverLimit
              ? Colors.red.withValues(alpha: 0.15)
              : theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
          shape: BoxShape.circle,
        ),
        child: Icon(
          isOverLimit ? Icons.lock : Icons.touch_app,
          color: isOverLimit ? Colors.red : theme.colorScheme.primary,
        ),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              app.appName,
              style: const TextStyle(fontWeight: FontWeight.bold),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isOverLimit)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'LOCKED',
                style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Used: ${usedMins}m today',
                style: TextStyle(fontSize: 12, color: theme.colorScheme.outline),
              ),
              Text(
                limit != null ? 'Limit: ${limit.formattedLimit}' : 'No limit set',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: limit != null ? theme.colorScheme.primary : theme.colorScheme.outline,
                ),
              ),
            ],
          ),
          if (limit != null && isEnabled) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(
                  isOverLimit ? Colors.red : (progress > 0.8 ? Colors.orange : theme.colorScheme.primary),
                ),
              ),
            ),
          ],
        ],
      ),
      trailing: limit != null
          ? Switch(
              value: limit.isEnabled,
              onChanged: (val) {
                ref
                    .read(appLimitsNotifierProvider.notifier)
                    .toggleLimitEnabled(limit.packageName, val);
              },
            )
          : IconButton(
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (context) => SetAppLimitDialog(
                    packageName: app.packageName,
                    appName: app.appName,
                    existingLimit: limit,
                  ),
                );
              },
            ),
      onTap: () {
        showDialog(
          context: context,
          builder: (context) => SetAppLimitDialog(
            packageName: app.packageName,
            appName: app.appName,
            existingLimit: limit,
          ),
        );
      },
    );
  }
}
