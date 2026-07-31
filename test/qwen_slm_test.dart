import 'package:flutter_test/flutter_test.dart';
import 'package:drift_mind/services/ai/local_slm_engine.dart';
import 'package:drift_mind/services/ai/qwen_model_service.dart';

void main() {
  group('Qwen On-Device SLM Tests', () {
    late LocalSLMEngine engine;
    late QwenModelService modelService;

    setUp(() {
      engine = LocalSLMEngine();
      modelService = QwenModelService();
    });

    test('LocalSLMEngine calculates focus score accurately', () async {
      final focusResult = await engine.calculateFocusScore(
        rawFocusStats: {'interruptions': 2, 'longestSessionMs': 45 * 60 * 1000},
        totalScreenTime: const Duration(hours: 3, minutes: 15),
        unlockCount: 15,
      );

      expect(focusResult['focusScore'], greaterThanOrEqualTo(80));
      expect(focusResult['tier'], equals('Focus Master'));
      expect(focusResult['interruptions'], equals(2));
    });

    test('LocalSLMEngine penalizes high interruptions and excessive unlocks', () async {
      final focusResult = await engine.calculateFocusScore(
        rawFocusStats: {'interruptions': 18, 'longestSessionMs': 10 * 60 * 1000},
        totalScreenTime: const Duration(hours: 7, minutes: 30),
        unlockCount: 85,
      );

      expect(focusResult['focusScore'], lessThan(60));
    });

    test('LocalSLMEngine synthesizes structured insights and action plan', () async {
      final text = await engine.generateLocalInsights(
        totalScreenTime: const Duration(hours: 4, minutes: 30),
        topApps: [
          {'name': 'Chrome', 'duration': '2h 15m'},
          {'name': 'Instagram', 'duration': '1h 00m'},
        ],
        unlockCount: 32,
        focusStats: {'focusScore': 88, 'interruptions': 4, 'longestSessionMs': 50 * 60 * 1000},
        sleepStats: {'duration': '7h 45m', 'start': '11:00 PM', 'end': '06:45 AM'},
      );

      expect(text, contains('Insights:'));
      expect(text, contains('Recommendations:'));
      expect(text, contains('Chrome'));
    });

    test('QwenModelService exposes correct model metadata', () {
      expect(QwenModelService.modelName, equals('Qwen 2.5 0.5B Instruct'));
      expect(QwenModelService.modelRepo, contains('Qwen2.5-0.5B-Instruct-GGUF'));
      expect(QwenModelService.huggingFaceUrl, contains('huggingface.co'));
    });
  });
}
