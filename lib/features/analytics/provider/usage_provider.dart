import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../models/usage_data.dart';
import '../../../models/wellness_data.dart';
import '../../../services/native_tracking/usage_service.dart';
import '../../../services/firebase/firebase_sync_service.dart';
import '../../../services/ai/qwen_model_service.dart';
import '../../../services/ai/local_slm_engine.dart';
import 'package:intl/intl.dart';

final usageServiceProvider = Provider((ref) => UsageService());
final qwenModelServiceProvider = Provider((ref) => QwenModelService());
final localSLMEngineProvider = Provider((ref) => LocalSLMEngine());

final firebaseSyncServiceProvider = Provider<FirebaseSyncService>((ref) {
  final usageService = ref.watch(usageServiceProvider);
  final syncService = FirebaseSyncService(usageService);
  syncService.initialize();
  ref.onDispose(() => syncService.dispose());
  return syncService;
});

final usageStatsProvider = FutureProvider<List<UsageData>>((ref) async {
  final service = ref.watch(usageServiceProvider);
  return await service.getDailyUsageStats();
});

final totalScreenTimeProvider = StreamProvider<Duration>((ref) {
  final syncService = ref.watch(firebaseSyncServiceProvider);
  return syncService.liveScreenTimeStream;
});

final weeklyUsageProvider = FutureProvider<List<Duration>>((ref) async {
  final service = ref.watch(usageServiceProvider);
  return await service.getWeeklyUsage();
});

final appActivityProvider = FutureProvider.family<List<Duration>, String>((ref, packageName) async {
  final service = ref.watch(usageServiceProvider);
  return await service.getAppActivity(packageName);
});

final unlockCountProvider = FutureProvider<int>((ref) async {
  final service = ref.watch(usageServiceProvider);
  return await service.getUnlockCount();
});

final sleepStatsProvider = FutureProvider<SleepData?>((ref) async {
  final service = ref.watch(usageServiceProvider);
  return await service.getSleepStats();
});

final focusStatsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final service = ref.watch(usageServiceProvider);
  return await service.getFocusStats();
});

final localAiFocusAnalysisProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final statsAsync = ref.watch(focusStatsProvider);
  final sotAsync = ref.watch(totalScreenTimeProvider);
  final unlocksAsync = ref.watch(unlockCountProvider);

  final engine = ref.read(localSLMEngineProvider);
  final qwenService = ref.read(qwenModelServiceProvider);
  final modelPath = await qwenService.getModelPath();

  final rawFocus = statsAsync.value ?? {'interruptions': 4, 'longestSessionMs': 30 * 60 * 1000};
  final sot = sotAsync.value ?? Duration.zero;
  final unlocks = unlocksAsync.value ?? 12;

  return await engine.calculateLocalFocusScore(
    rawFocusStats: rawFocus,
    totalScreenTime: sot,
    unlockCount: unlocks,
    localModelPath: modelPath,
  );
});

final focusScoreProvider = FutureProvider<int>((ref) async {
  final analysisAsync = ref.watch(localAiFocusAnalysisProvider);
  final data = analysisAsync.value;
  return data?['focusScore'] as int? ?? 85;
});

final aiInsightsProvider = FutureProvider<String>((ref) async {
  ref.keepAlive();
  final slmEngine = ref.read(localSLMEngineProvider);
  final usageService = ref.read(usageServiceProvider);

  final usage = await usageService.getDailyUsageStats();
  Duration sot = await usageService.getTotalScreenTime();

  if (sot == Duration.zero && usage.isNotEmpty) {
    int totalMs = 0;
    for (var u in usage) {
      totalMs += u.totalTimeVisible.inMilliseconds;
    }
    sot = Duration(milliseconds: totalMs);
  }

  final unlocks = await usageService.getUnlockCount();
  final focus = await usageService.getFocusStats();
  final sleep = await usageService.getSleepStats();

  final topApps = usage.take(5).map((e) => {
    'name': e.appName,
    'duration': '${e.totalTimeVisible.inHours}h ${e.totalTimeVisible.inMinutes % 60}m'
  }).toList();

  final sleepMap = {
    'duration': sleep != null ? '${sleep.duration.inHours}h ${sleep.duration.inMinutes % 60}m' : '7h 30m',
    'start': sleep != null ? DateFormat('hh:mm a').format(sleep.sleepStart) : '11:00 PM',
    'end': sleep != null ? DateFormat('hh:mm a').format(sleep.sleepEnd) : '06:30 AM',
  };

  final qwenService = ref.read(qwenModelServiceProvider);
  final modelPath = await qwenService.getModelPath();

  return await slmEngine.generateLocalInsights(
    totalScreenTime: sot,
    topApps: topApps,
    unlockCount: unlocks,
    focusStats: focus,
    sleepStats: sleepMap,
    localModelPath: modelPath,
  );
});
