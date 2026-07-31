import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../analytics/provider/usage_provider.dart';
import 'package:intl/intl.dart';

class AIChatScreen extends ConsumerStatefulWidget {
  const AIChatScreen({super.key});

  @override
  ConsumerState<AIChatScreen> createState() => _AIChatScreenState();
}

class _AIChatScreenState extends ConsumerState<AIChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<Map<String, String>> _messages = [
    {
      'role': 'assistant',
      'content':
          'Hello! I am Qwen 2.5 0.5B, your on-device AI Digital Wellbeing Coach.\n\nI run 100% offline on your phone using llama.cpp. Ask me anything about your screen time, top apps, focus score, or recommendations for today!',
    }
  ];

  bool _isThinking = false;
  bool _isModelLoading = false;

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage(String text) async {
    final query = text.trim();
    if (query.isEmpty || _isThinking) return;

    _textController.clear();
    setState(() {
      _messages.add({'role': 'user', 'content': query});
      _messages.add({'role': 'assistant', 'content': ''});
      _isThinking = true;
    });

    _scrollToBottom();

    try {
      final slmEngine = ref.read(localSLMEngineProvider);
      final usageService = ref.read(usageServiceProvider);
      final qwenService = ref.read(qwenModelServiceProvider);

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
      final modelPath = await qwenService.getModelPath();

      // Show model loading state if needed
      if (!slmEngine.isModelLoaded && modelPath != null) {
        setState(() {
          _isModelLoading = true;
        });
      }

      final topApps = usage.take(5).map((e) => {
        'name': e.appName,
        'duration': '${e.totalTimeVisible.inHours}h ${e.totalTimeVisible.inMinutes % 60}m'
      }).toList();

      final sleepMap = {
        'duration': sleep != null ? '${sleep.duration.inHours}h ${sleep.duration.inMinutes % 60}m' : '7h 30m',
        'start': sleep != null ? DateFormat('hh:mm a').format(sleep.sleepStart) : '11:00 PM',
        'end': sleep != null ? DateFormat('hh:mm a').format(sleep.sleepEnd) : '06:30 AM',
      };

      final tokenStream = slmEngine.streamLocalAiTokens(
        userMessage: query,
        totalScreenTime: sot,
        topApps: topApps,
        unlockCount: unlocks,
        focusStats: focus,
        sleepStats: sleepMap,
        localModelPath: modelPath,
      );

      final int assistantIndex = _messages.length - 1;

      await for (final token in tokenStream) {
        if (!mounted) break;
        setState(() {
          final current = _messages[assistantIndex]['content'] ?? '';
          _messages[assistantIndex]['content'] = current + token;
          _isThinking = false;
          _isModelLoading = false;
        });
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _messages.last['content'] = 'Notice: Token generation error ($e)';
          _isThinking = false;
          _isModelLoading = false;
        });
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _clearChat() {
    setState(() {
      _messages.clear();
      _messages.add({
        'role': 'assistant',
        'content': 'Chat cleared! How can I assist you with your digital wellness now?',
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final slmEngine = ref.watch(localSLMEngineProvider);
    final isModelReady = slmEngine.isModelLoaded;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Qwen 2.5 0.5B AI',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: isModelReady ? Colors.green : Colors.orange,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  isModelReady
                      ? 'GGUF Model Active • On-Device Inference'
                      : 'Template Mode • Download Model in Settings',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded),
            tooltip: 'Clear Chat History',
            onPressed: _clearChat,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // Chat Messages List
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(20),
              physics: const BouncingScrollPhysics(),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final message = _messages[index];
                final isUser = message['role'] == 'user';
                final content = message['content'] ?? '';

                if (content.isEmpty && !isUser && (_isThinking || _isModelLoading)) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          radius: 18,
                          child: Icon(
                            Icons.psychology,
                            size: 20,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                _isModelLoading
                                    ? 'Loading GGUF model...'
                                    : 'Generating tokens...',
                                style: const TextStyle(fontSize: 13, color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!isUser) ...[
                        CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          radius: 18,
                          child: Icon(
                            Icons.psychology,
                            size: 20,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isUser
                                ? theme.colorScheme.primary
                                : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.only(
                              topLeft: const Radius.circular(20),
                              topRight: const Radius.circular(20),
                              bottomLeft: Radius.circular(isUser ? 20 : 4),
                              bottomRight: Radius.circular(isUser ? 4 : 20),
                            ),
                          ),
                          child: Text(
                            content,
                            style: TextStyle(
                              color: isUser
                                  ? theme.colorScheme.onPrimary
                                  : theme.colorScheme.onSurface,
                              fontSize: 15,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ),
                      if (isUser) ...[
                        const SizedBox(width: 12),
                        CircleAvatar(
                          backgroundColor: theme.colorScheme.secondaryContainer,
                          radius: 18,
                          child: Icon(
                            Icons.person,
                            size: 20,
                            color: theme.colorScheme.secondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),

          // Quick Prompt Suggestion Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                _buildPromptChip('👋 Hi Qwen!'),
                _buildPromptChip('📊 How is my screen time today?'),
                _buildPromptChip('⚡ Analyze my focus score'),
                _buildPromptChip('🔥 What is my top app?'),
                _buildPromptChip('🌙 Give me a bedtime tip'),
              ],
            ),
          ),

          // Bottom Input Bar
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: SafeArea(
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (val) => _sendMessage(val),
                      decoration: InputDecoration(
                        hintText: 'Message Qwen Local AI...',
                        filled: true,
                        fillColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton.filled(
                    icon: const Icon(Icons.arrow_upward_rounded),
                    onPressed: () => _sendMessage(_textController.text),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPromptChip(String label) {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      child: ActionChip(
        label: Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        ),
        onPressed: () {
          _sendMessage(label.replaceAll(RegExp(r'^[^\w\s]+'), '').trim());
        },
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }
}
