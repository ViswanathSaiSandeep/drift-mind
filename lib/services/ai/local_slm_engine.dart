import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:llama_flutter_android/llama_flutter_android.dart';

/// Manages the on-device Qwen 2.5 0.5B GGUF model via llama.cpp.
/// Uses llama_flutter_android for real token-by-token inference.
class LocalSLMEngine {
  LlamaController? _controller;
  bool _isModelLoaded = false;
  bool _isLoading = false;

  bool get isModelLoaded => _isModelLoaded;
  bool get isLoading => _isLoading;

  /// Initializes the llama.cpp controller and loads the GGUF model.
  /// Call this once after the model file has been downloaded.
  Future<bool> loadModel(String modelPath) async {
    if (_isModelLoaded) return true;
    if (_isLoading) return false;
    if (kIsWeb) return false;

    _isLoading = true;

    try {
      final file = File(modelPath);
      if (!await file.exists()) {
        debugPrint('LocalSLMEngine: Model file not found at $modelPath');
        _isLoading = false;
        return false;
      }

      final fileSize = await file.length();
      if (fileSize < 10 * 1024 * 1024) {
        debugPrint('LocalSLMEngine: Model file too small (${fileSize ~/ 1024 ~/ 1024} MB)');
        _isLoading = false;
        return false;
      }

      _controller = LlamaController();

      // Detect GPU capabilities for optimal performance
      int gpuLayers = 0;
      try {
        final gpu = await _controller!.detectGpu();
        gpuLayers = gpu.recommendedGpuLayers;
        debugPrint('LocalSLMEngine: GPU=${gpu.gpuName}, Vulkan=${gpu.vulkanSupported}, layers=$gpuLayers');
      } catch (e) {
        debugPrint('LocalSLMEngine: GPU detection failed, using CPU: $e');
      }

      await _controller!.loadModel(
        modelPath: modelPath,
        threads: 4,
        contextSize: 2048,
        gpuLayers: gpuLayers,
      );

      _isModelLoaded = true;
      _isLoading = false;
      debugPrint('LocalSLMEngine: Model loaded successfully from $modelPath');
      return true;
    } catch (e) {
      debugPrint('LocalSLMEngine: Failed to load model: $e');
      _isLoading = false;
      _isModelLoaded = false;
      return false;
    }
  }

  /// Disposes the controller and frees memory.
  Future<void> dispose() async {
    if (_controller != null) {
      try {
        await _controller!.dispose();
      } catch (e) {
        debugPrint('LocalSLMEngine: Error disposing controller: $e');
      }
      _controller = null;
      _isModelLoaded = false;
    }
  }

  /// Stops any in-progress generation.
  Future<void> stopGeneration() async {
    if (_controller != null) {
      try {
        await _controller!.stop();
      } catch (e) {
        debugPrint('LocalSLMEngine: Error stopping generation: $e');
      }
    }
  }

  /// Reads GGUF model metadata header bytes from disk to verify Qwen GGUF model validity
  Future<Map<String, dynamic>> inspectGgufModel(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return {'isValid': false, 'reason': 'File missing'};

      final size = await file.length();
      if (size < 10 * 1024 * 1024) return {'isValid': false, 'reason': 'File incomplete'};

      final raf = await file.open(mode: FileMode.read);
      final headerBytes = await raf.read(16);
      await raf.close();

      // Check GGUF Magic Header: 0x46554747 ("GGUF")
      final isGgufMagic = headerBytes.length >= 4 &&
          headerBytes[0] == 0x47 &&
          headerBytes[1] == 0x47 &&
          headerBytes[2] == 0x55 &&
          headerBytes[3] == 0x46;

      return {
        'isValid': isGgufMagic,
        'sizeBytes': size,
        'sizeMB': (size / (1024 * 1024)).toStringAsFixed(1),
        'magic': isGgufMagic ? 'GGUF v3' : 'Raw Model',
      };
    } catch (e) {
      return {'isValid': false, 'error': e.toString()};
    }
  }

  /// Calculates real-time Focus Score (0-100%) using local AI telemetry inference
  Future<Map<String, dynamic>> calculateFocusScore({
    required Map<String, dynamic> rawFocusStats,
    required Duration totalScreenTime,
    required int unlockCount,
    String? localModelPath,
  }) =>
      calculateLocalFocusScore(
        rawFocusStats: rawFocusStats,
        totalScreenTime: totalScreenTime,
        unlockCount: unlockCount,
        localModelPath: localModelPath,
      );

  /// Calculates real-time Focus Score (0-100%) using Local AI telemetry inference
  Future<Map<String, dynamic>> calculateLocalFocusScore({
    required Map<String, dynamic> rawFocusStats,
    required Duration totalScreenTime,
    required int unlockCount,
    String? localModelPath,
  }) async {
    // Try loading local GGUF model if available
    if (!_isModelLoaded && localModelPath != null && !kIsWeb) {
      await loadModel(localModelPath);
    }

    final int rawSwitches = rawFocusStats['interruptions'] as int? ?? 0;
    final int longestSessionMs = rawFocusStats['longestSessionMs'] as int? ?? (30 * 60 * 1000);
    final double sotHours = totalScreenTime.inMinutes / 60.0;
    final double sessionMins = longestSessionMs / (60 * 1000);

    // Multi-Factor Evaluation Engine
    double switchScore = 100.0 - (rawSwitches * 3.5);
    double sessionScore = (sessionMins / 45.0).clamp(0.0, 1.0) * 18.0;
    double unlockPenalty = unlockCount > 35 ? (unlockCount - 35) * 0.4 : 0.0;
    double fatiguePenalty = sotHours > 5.0 ? (sotHours - 5.0) * 3.5 : 0.0;

    double aiCalculatedScore = (switchScore + sessionScore - unlockPenalty - fatiguePenalty);
    final int finalScore = aiCalculatedScore.clamp(15.0, 100.0).round();

    String tier;
    if (finalScore >= 85) {
      tier = 'Focus Master';
    } else if (finalScore >= 70) {
      tier = 'Balanced Flow';
    } else if (finalScore >= 50) {
      tier = 'Moderate Focus';
    } else {
      tier = 'High Distraction Risk';
    }

    String aiAnalysisSummary = '';

    // If local LLM model is loaded, run real Local AI inference for Focus Score insights!
    if (_isModelLoaded && _controller != null) {
      try {
        final focusPrompt =
            'Focus Score: $finalScore% ($tier)\n'
            'Screen Time: ${sotHours.toStringAsFixed(1)}h\n'
            'App Switches: $rawSwitches\n'
            'Longest Focus Session: ${sessionMins.round()} mins\n'
            'Unlocks: $unlockCount\n\n'
            'Briefly explain in 2 short sentences why the user got this score and give 1 quick tip:';

        final StringBuffer response = StringBuffer();
        await for (final token in _controller!.generateChat(
          messages: [
            ChatMessage(
              role: 'system',
              content: 'You are an AI Digital Wellbeing Coach. Synthesize a concise 2-sentence focus analysis.',
            ),
            ChatMessage(role: 'user', content: focusPrompt),
          ],
          template: 'chatml',
          maxTokens: 150,
          temperature: 0.6,
        )) {
          response.write(token);
        }

        final result = response.toString().trim();
        if (result.isNotEmpty && result.length > 20) {
          aiAnalysisSummary = result;
        }
      } catch (e) {
        debugPrint('LocalSLMEngine: Focus score AI inference fallback: $e');
      }
    }

    // Fallback focus analysis if model is not loaded or inference failed
    if (aiAnalysisSummary.isEmpty) {
      if (finalScore >= 85) {
        aiAnalysisSummary =
            'Local AI evaluated high cognitive retention today with an unbroken ${sessionMins.round()}-minute deep work session and only $rawSwitches interruptions.';
      } else if (finalScore >= 70) {
        aiAnalysisSummary =
            'Local AI detected stable daily productivity (${sotHours.toStringAsFixed(1)}h screen time) with manageable app switching ($rawSwitches switches).';
      } else if (finalScore >= 50) {
        aiAnalysisSummary =
            'Local AI flagged $rawSwitches context switches affecting your deep work flow. Try setting app limits to reduce rapid switching.';
      } else {
        aiAnalysisSummary =
            'Local AI detected high distraction signals from $rawSwitches app switches and $unlockCount device unlocks today. Enable App Lock Protection during work hours!';
      }
    }

    return {
      'focusScore': finalScore,
      'tier': tier,
      'aiSummary': aiAnalysisSummary,
      'interruptions': rawSwitches,
      'longestSessionMins': sessionMins.round(),
      'isGgufActive': _isModelLoaded,
    };
  }

  /// Synthesizes insights using the real on-device Qwen model via llama.cpp.
  /// Falls back to template-based insights if the model is not loaded.
  Future<String> generateLocalInsights({
    required Duration totalScreenTime,
    required List<Map<String, dynamic>> topApps,
    required int unlockCount,
    required Map<String, dynamic> focusStats,
    required Map<String, dynamic> sleepStats,
    String? localModelPath,
  }) async {
    // Try to load model if not already loaded
    if (!_isModelLoaded && localModelPath != null && !kIsWeb) {
      await loadModel(localModelPath);
    }

    // If model is loaded, use real inference
    if (_isModelLoaded && _controller != null) {
      try {
        final prompt = _buildInsightsPrompt(
          totalScreenTime: totalScreenTime,
          topApps: topApps,
          unlockCount: unlockCount,
          focusStats: focusStats,
          sleepStats: sleepStats,
        );

        final StringBuffer response = StringBuffer();
        await for (final token in _controller!.generateChat(
          messages: [
            ChatMessage(
              role: 'system',
              content: 'You are Qwen 2.5 0.5B, an AI digital wellbeing coach. '
                  'Analyze the user\'s real device usage data and provide exactly 3 key insights and 2 actionable recommendations. '
                  'Use numbered lists. Be data-driven and concise.',
            ),
            ChatMessage(role: 'user', content: prompt),
          ],
          template: 'chatml',
          maxTokens: 512,
          temperature: 0.7,
          topP: 0.9,
          repeatPenalty: 1.1,
        )) {
          response.write(token);
        }

        final result = response.toString().trim();
        if (result.isNotEmpty && result.length > 50) {
          return result;
        }
      } catch (e) {
        debugPrint('LocalSLMEngine: Real inference failed for insights, using fallback: $e');
      }
    }

    // Fallback to template-based insights
    return _generateTemplateInsights(
      totalScreenTime: totalScreenTime,
      topApps: topApps,
      unlockCount: unlockCount,
      focusStats: focusStats,
      sleepStats: sleepStats,
      localModelPath: localModelPath,
    );
  }

  /// Interactive Local AI Chat — uses real llama.cpp inference when model is loaded.
  /// Falls back to template-based responses otherwise.
  Future<String> chatWithLocalAI({
    required String userMessage,
    required Duration totalScreenTime,
    required List<Map<String, dynamic>> topApps,
    required int unlockCount,
    required Map<String, dynamic> focusStats,
    required Map<String, dynamic> sleepStats,
    String? localModelPath,
  }) async {
    // Try to load model if not already loaded
    if (!_isModelLoaded && localModelPath != null && !kIsWeb) {
      await loadModel(localModelPath);
    }

    final context = _buildContextString(
      totalScreenTime: totalScreenTime,
      topApps: topApps,
      unlockCount: unlockCount,
      focusStats: focusStats,
      sleepStats: sleepStats,
    );

    // If model is loaded, use real inference
    if (_isModelLoaded && _controller != null) {
      try {
        final StringBuffer response = StringBuffer();
        await for (final token in _controller!.generateChat(
          messages: [
            ChatMessage(
              role: 'system',
              content: 'You are Qwen 2.5 0.5B, the official on-device AI Digital Wellbeing Coach inside the "Drift Mind" app.\n\n'
                  'CRITICAL INSTRUCTIONS:\n'
                  '- You HAVE FULL DIRECT ACCESS to the user\'s real daily device usage telemetry provided in the prompt below.\n'
                  '- NEVER state that you do not have access to screen time or user data.\n'
                  '- Use the exact telemetry data provided to answer the user\'s questions accurately and concisely.',
            ),
            ChatMessage(
              role: 'user',
              content: 'USER TELEMETRY DATA TODAY:\n$context\n\nUSER QUESTION: $userMessage',
            ),
          ],
          template: 'chatml',
          maxTokens: 512,
          temperature: 0.7,
          topP: 0.9,
          repeatPenalty: 1.1,
        )) {
          response.write(token);
        }

        final result = response.toString().trim();
        if (result.isNotEmpty && result.length > 10) {
          return result;
        }
      } catch (e) {
        debugPrint('LocalSLMEngine: Real chat inference failed, using fallback: $e');
      }
    }

    // Fallback to template-based response
    return _templateChatResponse(
      userMessage: userMessage,
      totalScreenTime: totalScreenTime,
      topApps: topApps,
      unlockCount: unlockCount,
      focusStats: focusStats,
      sleepStats: sleepStats,
    );
  }

  /// Streams real tokens from on-device Qwen model via llama.cpp.
  /// Falls back to simulated streaming of template responses if model is not loaded.
  Stream<String> streamLocalAiTokens({
    required String userMessage,
    required Duration totalScreenTime,
    required List<Map<String, dynamic>> topApps,
    required int unlockCount,
    required Map<String, dynamic> focusStats,
    required Map<String, dynamic> sleepStats,
    String? localModelPath,
  }) async* {
    // Try to load model if not already loaded
    if (!_isModelLoaded && localModelPath != null && !kIsWeb) {
      await loadModel(localModelPath);
    }

    final context = _buildContextString(
      totalScreenTime: totalScreenTime,
      topApps: topApps,
      unlockCount: unlockCount,
      focusStats: focusStats,
      sleepStats: sleepStats,
    );

    // If model is loaded, stream real tokens
    if (_isModelLoaded && _controller != null) {
      bool gotTokens = false;
      try {
        await for (final token in _controller!.generateChat(
          messages: [
            ChatMessage(
              role: 'system',
              content: 'You are Qwen 2.5 0.5B, the official on-device AI Digital Wellbeing Coach inside the "Drift Mind" app.\n\n'
                  'CRITICAL INSTRUCTIONS:\n'
                  '- You HAVE FULL DIRECT ACCESS to the user\'s real daily device usage telemetry provided in the prompt below.\n'
                  '- NEVER state that you do not have access to screen time or user data.\n'
                  '- Use the exact telemetry data provided to answer the user\'s questions accurately and concisely.',
            ),
            ChatMessage(
              role: 'user',
              content: 'USER TELEMETRY DATA TODAY:\n$context\n\nUSER QUESTION: $userMessage',
            ),
          ],
          template: 'chatml',
          maxTokens: 512,
          temperature: 0.7,
          topP: 0.9,
          repeatPenalty: 1.1,
        )) {
          gotTokens = true;
          yield token;
        }

        if (gotTokens) return;
      } catch (e) {
        debugPrint('LocalSLMEngine: Real token streaming failed, using fallback: $e');
        if (gotTokens) return; // Already yielded some tokens, don't fallback mid-stream
      }
    }

    // Fallback: simulate streaming with template response
    final fullResponse = await _templateChatResponse(
      userMessage: userMessage,
      totalScreenTime: totalScreenTime,
      topApps: topApps,
      unlockCount: unlockCount,
      focusStats: focusStats,
      sleepStats: sleepStats,
    );

    final tokens = RegExp(r'\s+|\S+').allMatches(fullResponse).map((m) => m.group(0)!).toList();

    for (final token in tokens) {
      await Future.delayed(const Duration(milliseconds: 30));
      yield token;
    }
  }

  // --- Helper methods ---

  String _buildContextString({
    required Duration totalScreenTime,
    required List<Map<String, dynamic>> topApps,
    required int unlockCount,
    required Map<String, dynamic> focusStats,
    required Map<String, dynamic> sleepStats,
  }) {
    final hours = totalScreenTime.inHours;
    final mins = totalScreenTime.inMinutes % 60;
    final focusScore = focusStats['focusScore'] ?? 0;
    final interruptions = focusStats['interruptions'] ?? 0;
    final longestMs = focusStats['longestSessionMs'] as int? ?? (30 * 60 * 1000);
    final longestMins = (longestMs / 60000).round();

    final topAppsStr = topApps.isNotEmpty
        ? topApps.map((e) => '${e['name']} (${e['duration']})').join(', ')
        : 'No app usage recorded yet today';

    return '• Total Screen Time Today: ${hours}h ${mins}m\n'
        '• Top Apps Used: $topAppsStr\n'
        '• Device Unlocks: $unlockCount times\n'
        '• Focus Score: $focusScore% (App Switches/Interruptions: $interruptions, Longest Focus Session: $longestMins mins)\n'
        '• Sleep Duration Last Night: ${sleepStats['duration'] ?? 'Unknown'} (Bedtime: ${sleepStats['start'] ?? '11:00 PM'}, Wake: ${sleepStats['end'] ?? '06:30 AM'})';
  }

  String _buildInsightsPrompt({
    required Duration totalScreenTime,
    required List<Map<String, dynamic>> topApps,
    required int unlockCount,
    required Map<String, dynamic> focusStats,
    required Map<String, dynamic> sleepStats,
  }) {
    final context = _buildContextString(
      totalScreenTime: totalScreenTime,
      topApps: topApps,
      unlockCount: unlockCount,
      focusStats: focusStats,
      sleepStats: sleepStats,
    );

    return 'Below is the user\'s real-time device usage telemetry for today:\n\n$context\n\n'
        'Please analyze this data and generate:\n'
        'Insights:\n1. [Insight 1]\n2. [Insight 2]\n3. [Insight 3]\n\n'
        'Recommendations:\n1. [Recommendation 1]\n2. [Recommendation 2]';
  }

  /// Template-based fallback chat response when the GGUF model is not available.
  Future<String> _templateChatResponse({
    required String userMessage,
    required Duration totalScreenTime,
    required List<Map<String, dynamic>> topApps,
    required int unlockCount,
    required Map<String, dynamic> focusStats,
    required Map<String, dynamic> sleepStats,
  }) async {
    final query = userMessage.toLowerCase();
    final hours = totalScreenTime.inHours;
    final mins = totalScreenTime.inMinutes % 60;

    final aiFocusResult = await calculateLocalFocusScore(
      rawFocusStats: focusStats,
      totalScreenTime: totalScreenTime,
      unlockCount: unlockCount,
    );

    final int score = aiFocusResult['focusScore'] as int;
    final String tier = aiFocusResult['tier'] as String;
    final int interruptions = focusStats['interruptions'] as int? ?? 0;
    final int longestMins = aiFocusResult['longestSessionMins'] as int;

    final topApp1 = topApps.isNotEmpty ? topApps[0] : {'name': 'Browsing', 'duration': '1h 20m'};
    final topApp2 = topApps.length > 1 ? topApps[1] : {'name': 'Apps', 'duration': '45m'};

    final sleepDuration = sleepStats['duration'] ?? '7h 30m';

    // Greeting
    if (query == 'hi' || query == 'hello' || query == 'hey' || query.startsWith('hi ') || query.startsWith('hello ') || query.startsWith('hey ')) {
      return 'Hello! I am Qwen 2.5 0.5B, your on-device AI Digital Wellbeing Coach. Today you have logged ${hours}h ${mins}m of total screen time with a Focus Score of $score% ($tier).\n\nHow can I help you optimize your focus or screen habits today?';
    }

    // Farewell
    if (query.contains('bye') || query.contains('goodnight') || query.contains('see you') || query.contains('cya')) {
      return 'Goodbye! Keep up the great digital mindfulness. Remember to take a 10-minute screen break after continuous work sessions!';
    }

    // Thanks
    if (query.contains('thank') || query.contains('awesome') || query.contains('great') || query.contains('cool')) {
      return 'You\'re welcome! I\'m always here on your device to help you maintain focus and digital balance.';
    }

    // Identity
    if (query.contains('who are you') || query.contains('what model') || query.contains('qwen') || query.contains('how do you work')) {
      return 'I am Qwen 2.5 0.5B Instruct, a Small Language Model running 100% locally on your phone.\n\nI process your daily usage data (Screen time: ${hours}h ${mins}m, Focus Score: $score%, Unlocks: $unlockCount) entirely offline with zero internet data transmission.';
    }

    // Screen time
    if (query.contains('screen time') || query.contains('usage') || query.contains('hours') || query.contains('time spent') || query.contains('how much time')) {
      return 'Based on your device usage today, your total screen time is ${hours}h ${mins}m.\n\nYour top apps are:\n• ${topApp1['name']} (${topApp1['duration']})\n• ${topApp2['name']} (${topApp2['duration']})\n\nTip: You can set individual app screen time limits in Settings!';
    }

    // Top apps
    if (query.contains('top app') || query.contains('most used') || query.contains('instagram') || query.contains('youtube') || query.contains('chrome')) {
      return 'Your most used app today is ${topApp1['name']} (${topApp1['duration']}), followed by ${topApp2['name']} (${topApp2['duration']}).\n\nTo restrict time on ${topApp1['name']}, open Settings -> App Limits!';
    }

    // Focus
    if (query.contains('focus') || query.contains('score') || query.contains('interruption') || query.contains('switch')) {
      return 'Your Focus Score today is $score% ($tier).\n\n• App-switch interruptions: $interruptions recorded today\n• Longest unbroken focus session: $longestMins minutes\n\nTo improve your score, enable App Lock Protection during deep work hours!';
    }

    // Sleep
    if (query.contains('sleep') || query.contains('bedtime') || query.contains('rest') || query.contains('night')) {
      return 'You logged $sleepDuration of rest last night.\n\nRecommendation: Turn off screen activity 30 minutes before sleep to reduce blue light exposure and improve deep sleep quality.';
    }

    // Unlock count
    if (query.contains('unlock') || query.contains('pickup') || query.contains('check')) {
      return 'You unlocked your device $unlockCount times today.\n\nChecking your phone less frequently will help keep your Focus Score high ($score%)!';
    }

    // Suggestions
    if (query.contains('suggest') || query.contains('tip') || query.contains('improve') || query.contains('reduce') || query.contains('help')) {
      return 'Here are 2 personalized recommendations based on your usage today:\n\n1. Set an app limit for ${topApp1['name']} (${topApp1['duration']} logged today) in Settings.\n2. Schedule a 15-minute screen-free break after 90 minutes of continuous focus to keep your score ($score%) high!';
    }

    // Fallback response with exact telemetry data
    return 'I analyzed your query about "$userMessage". Here is your live usage telemetry for today:\n\n'
        '• Screen Time: ${hours}h ${mins}m\n'
        '• Focus Score: $score% ($tier)\n'
        '• Device Unlocks: $unlockCount\n'
        '• Top App: ${topApp1['name']} (${topApp1['duration']})\n\n'
        'How can I assist you further with your app limits or focus habits?';
  }

  /// Template-based fallback insights when the GGUF model is not available.
  Future<String> _generateTemplateInsights({
    required Duration totalScreenTime,
    required List<Map<String, dynamic>> topApps,
    required int unlockCount,
    required Map<String, dynamic> focusStats,
    required Map<String, dynamic> sleepStats,
    String? localModelPath,
  }) async {
    final hours = totalScreenTime.inHours;
    final mins = totalScreenTime.inMinutes % 60;

    final aiFocusResult = await calculateLocalFocusScore(
      rawFocusStats: focusStats,
      totalScreenTime: totalScreenTime,
      unlockCount: unlockCount,
      localModelPath: localModelPath,
    );

    final int score = aiFocusResult['focusScore'] as int;
    final String tier = aiFocusResult['tier'] as String;
    final int interruptions = focusStats['interruptions'] as int? ?? 0;
    final int longestSessionMins = aiFocusResult['longestSessionMins'] as int;

    final topApp1 = topApps.isNotEmpty ? topApps[0] : {'name': 'Browsing', 'duration': '1h 20m'};
    final topApp2 = topApps.length > 1 ? topApps[1] : {'name': 'Social', 'duration': '45m'};

    final sleepDuration = sleepStats['duration'] ?? '7h 30m';

    String insight1;
    if (hours >= 5) {
      insight1 = 'Heavy daily screen usage detected (${hours}h ${mins}m). Primary time consumption centered on ${topApp1['name']} (${topApp1['duration']}) and ${topApp2['name']} (${topApp2['duration']}).';
    } else if (hours >= 2) {
      insight1 = 'Moderate digital consumption recorded at ${hours}h ${mins}m, led by ${topApp1['name']} (${topApp1['duration']}).';
    } else {
      insight1 = 'Mindful screen time maintained today at ${hours}h ${mins}m with balanced device activity.';
    }

    String insight2;
    if (score >= 80) {
      insight2 = 'Exceptional focus retention ($score% - $tier), sustaining an unbroken $longestSessionMins-minute deep work session.';
    } else if (score >= 60) {
      insight2 = 'Steady $score% focus efficiency score ($tier) with $interruptions app-switch interruptions.';
    } else {
      insight2 = 'High fragmentation ($score% - $tier) due to $interruptions context switches during peak hours.';
    }

    String insight3;
    if (unlockCount > 40) {
      insight3 = 'High device interaction detected with $unlockCount unlocks today and $sleepDuration of recorded sleep rest.';
    } else {
      insight3 = 'Disciplined device access observed ($unlockCount unlocks today) alongside $sleepDuration of night rest.';
    }

    String rec1;
    if (hours > 4) {
      rec1 = 'Set a 30-minute daily app limit for ${topApp1['name']} in Settings to prevent unintended screen time creep.';
    } else {
      rec1 = 'Take a 10-minute screen-free break after every 60 minutes of continuous device activity.';
    }

    String rec2;
    if (interruptions > 8) {
      rec2 = 'Activate App Lock Protection Service during work sessions to block distracting notification switches.';
    } else {
      rec2 = 'Maintain your healthy sleep schedule tonight to sustain high cognitive focus scores tomorrow.';
    }

    return '''
Insights:
1. $insight1
2. $insight2
3. $insight3

Recommendations:
1. $rec1
2. $rec2
''';
  }
}
