import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../models/app_limit.dart';
import '../../../services/native_tracking/app_limit_service.dart';
import '../../../services/native_tracking/usage_service.dart';

final appLimitServiceProvider = Provider((ref) => AppLimitService());
final usageServiceProvider = Provider((ref) => UsageService());

class AppLimitsNotifier extends StateNotifier<AsyncValue<List<AppLimit>>> {
  final AppLimitService _service;

  AppLimitsNotifier(this._service) : super(const AsyncValue.loading()) {
    loadLimits();
  }

  Future<void> loadLimits() async {
    state = const AsyncValue.loading();
    try {
      final limits = await _service.getAppLimits();
      state = AsyncValue.data(limits);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> setLimit(AppLimit limit) async {
    await _service.setAppLimit(limit);
    await loadLimits();
  }

  Future<void> removeLimit(String packageName) async {
    await _service.removeAppLimit(packageName);
    await loadLimits();
  }

  Future<void> toggleLimitEnabled(String packageName, bool isEnabled) async {
    final currentList = state.value ?? [];
    final index = currentList.indexWhere((l) => l.packageName == packageName);
    if (index >= 0) {
      final updated = currentList[index].copyWith(isEnabled: isEnabled);
      await _service.setAppLimit(updated);
      await loadLimits();
    }
  }
}

final appLimitsNotifierProvider =
    StateNotifierProvider<AppLimitsNotifier, AsyncValue<List<AppLimit>>>((ref) {
  final service = ref.watch(appLimitServiceProvider);
  return AppLimitsNotifier(service);
});

final isLockServiceRunningProvider = FutureProvider<bool>((ref) async {
  final service = ref.watch(appLimitServiceProvider);
  return await service.isLockServiceRunning();
});

final overlayPermissionProvider = FutureProvider<bool>((ref) async {
  final service = ref.watch(appLimitServiceProvider);
  return await service.hasOverlayPermission();
});

final usageAccessPermissionProvider = FutureProvider<bool>((ref) async {
  final service = ref.watch(usageServiceProvider);
  return await service.hasPermission();
});

final appLimitSearchQueryProvider = StateProvider<String>((ref) => '');
