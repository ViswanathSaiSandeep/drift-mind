import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../analytics/provider/usage_provider.dart';
import 'package:intl/intl.dart';

import '../../chat/screens/ai_chat_screen.dart';

class InsightsTab extends ConsumerStatefulWidget {
  const InsightsTab({super.key});

  @override
  ConsumerState<InsightsTab> createState() => _InsightsTabState();
}

class _InsightsTabState extends ConsumerState<InsightsTab> {
  final TextEditingController _chatController = TextEditingController();
  final ScrollController _chatScrollController = ScrollController();

  final List<Map<String, String>> _chatMessages = [
    {
      'sender': 'ai',
      'text':
          'Hi! I am your Qwen Local AI Coach (100% Private & Offline). Ask me anything about your daily screen time, top apps, focus score, or recommendations!',
    }
  ];

  bool _isThinking = false;

  @override
  void dispose() {
    _chatController.dispose();
    _chatScrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage(String text) async {
    final query = text.trim();
    if (query.isEmpty || _isThinking) return;

    _chatController.clear();
    setState(() {
      _chatMessages.add({'sender': 'user', 'text': query});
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

      final topApps = usage.take(5).map((e) => {
        'name': e.appName,
        'duration': '${e.totalTimeVisible.inHours}h ${e.totalTimeVisible.inMinutes % 60}m'
      }).toList();

      final sleepMap = {
        'duration': sleep != null ? '${sleep.duration.inHours}h ${sleep.duration.inMinutes % 60}m' : '7h 30m',
        'start': sleep != null ? DateFormat('hh:mm a').format(sleep.sleepStart) : '11:00 PM',
        'end': sleep != null ? DateFormat('hh:mm a').format(sleep.sleepEnd) : '06:30 AM',
      };

      final response = await slmEngine.chatWithLocalAI(
        userMessage: query,
        totalScreenTime: sot,
        topApps: topApps,
        unlockCount: unlocks,
        focusStats: focus,
        sleepStats: sleepMap,
        localModelPath: modelPath,
      );

      if (mounted) {
        setState(() {
          _chatMessages.add({'sender': 'ai', 'text': response});
          _isThinking = false;
        });
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _chatMessages.add({'sender': 'ai', 'text': 'Local AI Notice: Failed to generate response ($e)'});
          _isThinking = false;
        });
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScrollController.hasClients) {
        _chatScrollController.animateTo(
          _chatScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final aiInsightsAsync = ref.watch(aiInsightsProvider);

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: Text(
          'Local AI Coach',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
            letterSpacing: -0.5,
          ),
        ),
        centerTitle: false,
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          IconButton.filledTonal(
            icon: const Icon(Icons.forum_outlined),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const AIChatScreen()),
              );
            },
            tooltip: 'Open Fullscreen AI Chat (ChatGPT style)',
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.invalidate(aiInsightsProvider),
            tooltip: 'Refresh Local AI Analysis',
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: aiInsightsAsync.when(
        data: (insights) => _buildInsightsContent(context, insights),
        loading: () => _buildLoadingState(context),
        error: (e, _) => _buildErrorState(context, e.toString()),
      ),
    );
  }

  Widget _buildLoadingState(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 56,
            height: 56,
            child: CircularProgressIndicator(
              strokeWidth: 5,
              color: theme.colorScheme.primary,
              strokeCap: StrokeCap.round,
            ),
          ),
          const SizedBox(height: 28),
          Text(
            'Qwen Local AI is analyzing...',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '100% On-Device Local Telemetry Inference',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(BuildContext context, String error) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Card(
          elevation: 0,
          color: theme.colorScheme.errorContainer.withValues(alpha: 0.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline_rounded, size: 56, color: theme.colorScheme.error),
                const SizedBox(height: 16),
                Text(
                  'Local AI Error',
                  style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  error,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry Analysis'),
                  onPressed: () => ref.invalidate(aiInsightsProvider),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInsightsContent(BuildContext context, String text) {
    final theme = Theme.of(context);
    final insights = _parsePoints(text, 'Insights');
    final recommendations = _parsePoints(text, 'Recommendations');
    final focusScoreAsync = ref.watch(focusScoreProvider);
    final focusScore = focusScoreAsync.value ?? 85;

    return SingleChildScrollView(
      controller: _chatScrollController,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Material 3 Expressive AI Model Banner
          _buildM3ExpressiveBanner(context),
          const SizedBox(height: 20),

          // 2. Material 3 Expressive Focus Score Hero Card
          _buildM3FocusScoreHero(context, focusScore),
          const SizedBox(height: 28),

          // 3. Interactive Local AI Chat Section
          _buildM3SectionHeader(
            context,
            'Chat with AI Coach',
            'Ask questions about your screen time & usage telemetry',
            Icons.chat_bubble_outline_rounded,
            theme.colorScheme.tertiary,
          ),
          const SizedBox(height: 14),
          _buildM3ChatBox(context),
          const SizedBox(height: 28),

          // 4. Material 3 Expressive Key Insights
          if (insights.isNotEmpty) ...[
            _buildM3SectionHeader(
              context,
              'Key Insights',
              'Evaluated from your daily telemetry',
              Icons.auto_awesome_rounded,
              theme.colorScheme.primary,
            ),
            const SizedBox(height: 14),
            ...insights.asMap().entries.map((entry) => _buildM3InsightCard(
                  context,
                  entry.key + 1,
                  entry.value,
                  _getCategoryForIndex(entry.key),
                  _getColorForIndex(context, entry.key),
                )),
            const SizedBox(height: 28),
          ],

          // 5. Material 3 Expressive Action Plan
          if (recommendations.isNotEmpty) ...[
            _buildM3SectionHeader(
              context,
              'Action Plan',
              'AI recommendations to improve digital balance',
              Icons.lightbulb_rounded,
              Colors.amber.shade700,
            ),
            const SizedBox(height: 14),
            ...recommendations.asMap().entries.map((entry) => _buildM3RecommendationCard(
                  context,
                  entry.key + 1,
                  entry.value,
                )),
            const SizedBox(height: 24),
          ],
        ],
      ),
    );
  }

  Widget _buildM3ChatBox(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Chat history bubbles
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _chatMessages.length,
              itemBuilder: (context, index) {
                final msg = _chatMessages[index];
                final isUser = msg['sender'] == 'user';

                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.75,
                    ),
                    decoration: BoxDecoration(
                      color: isUser
                          ? theme.colorScheme.primaryContainer
                          : theme.colorScheme.tertiaryContainer.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(20),
                        topRight: const Radius.circular(20),
                        bottomLeft: Radius.circular(isUser ? 20 : 4),
                        bottomRight: Radius.circular(isUser ? 4 : 20),
                      ),
                    ),
                    child: Text(
                      msg['text'] ?? '',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: isUser
                            ? theme.colorScheme.onPrimaryContainer
                            : theme.colorScheme.onTertiaryContainer,
                        height: 1.4,
                      ),
                    ),
                  ),
                );
              },
            ),

            if (_isThinking) ...[
              Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: theme.colorScheme.tertiary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Qwen Local AI is thinking...',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],

            // Quick suggestion chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildQuickChip('📊 Total Screen Time'),
                  _buildQuickChip('⚡ Focus Score'),
                  _buildQuickChip('🔥 Most Used App'),
                  _buildQuickChip('🌙 Sleep & Rest'),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Input field & Send button
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _chatController,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (val) => _sendMessage(val),
                    decoration: InputDecoration(
                      hintText: 'Ask Local AI about your usage...',
                      hintStyle: const TextStyle(fontSize: 13),
                      filled: true,
                      fillColor: theme.colorScheme.surface,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  icon: const Icon(Icons.send_rounded, size: 20),
                  onPressed: () => _sendMessage(_chatController.text),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickChip(String label) {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      child: ActionChip(
        label: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
        onPressed: () {
          _sendMessage(label.replaceAll(RegExp(r'^[^\w\s]+'), '').trim());
        },
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }

  Widget _buildM3ExpressiveBanner(BuildContext context) {
    final theme = Theme.of(context);
    final qwenService = ref.watch(qwenModelServiceProvider);

    return FutureBuilder<bool>(
      future: qwenService.isModelDownloaded(),
      builder: (context, snapshot) {
        final isDownloaded = snapshot.data ?? false;

        return Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                theme.colorScheme.primaryContainer,
                theme.colorScheme.tertiaryContainer,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(32),
              topRight: Radius.circular(12),
              bottomRight: Radius.circular(32),
              bottomLeft: Radius.circular(32),
            ),
            boxShadow: [
              BoxShadow(
                color: theme.colorScheme.primary.withValues(alpha: 0.12),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.psychology_rounded,
                      color: theme.colorScheme.primary,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Qwen 2.5 0.5B Instruct',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isDownloaded ? 'Local GGUF Engine Active' : 'On-Device Local AI Engine',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDownloaded ? Colors.green.shade700 : Colors.blue.shade700,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isDownloaded ? 'GGUF Active' : '100% Offline',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(
                    Icons.lock_rounded,
                    size: 14,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Zero Data Leaves Device • 0 API Keys Required',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildM3FocusScoreHero(BuildContext context, int focusScore) {
    final theme = Theme.of(context);
    final focusAnalysisAsync = ref.watch(localAiFocusAnalysisProvider);
    final aiSummary = focusAnalysisAsync.value?['aiSummary'] as String? ??
        'Local AI is analyzing your daily focus patterns...';

    final Color scoreColor = focusScore >= 85
        ? const Color(0xFF10B981)
        : focusScore >= 65
            ? Colors.amber.shade700
            : const Color(0xFFF43F5E);

    String tierLabel;
    if (focusScore >= 85) {
      tierLabel = 'Focus Master';
    } else if (focusScore >= 65) {
      tierLabel = 'Balanced Flow';
    } else if (focusScore >= 45) {
      tierLabel = 'Moderate Focus';
    } else {
      tierLabel = 'High Distraction Risk';
    }

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(32),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AI Focus Score',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: scoreColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        tierLabel,
                        style: TextStyle(
                          color: scoreColor,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 76,
                      height: 76,
                      child: CircularProgressIndicator(
                        value: focusScore / 100.0,
                        strokeWidth: 8,
                        backgroundColor: scoreColor.withValues(alpha: 0.15),
                        color: scoreColor,
                        strokeCap: StrokeCap.round,
                      ),
                    ),
                    Text(
                      '$focusScore',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: scoreColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.auto_awesome,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      aiSummary,
                      style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.4,
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildM3SectionHeader(
    BuildContext context,
    String title,
    String subtitle,
    IconData icon,
    Color iconColor,
  ) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
        const SizedBox(width: 14),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: -0.3,
              ),
            ),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildM3InsightCard(
    BuildContext context,
    int index,
    String text,
    String category,
    Color categoryColor,
  ) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Card(
        elevation: 0,
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(8),
            bottomRight: Radius.circular(24),
            bottomLeft: Radius.circular(24),
          ),
          side: BorderSide(
            color: categoryColor.withValues(alpha: 0.2),
            width: 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: categoryColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      category,
                      style: TextStyle(
                        color: categoryColor,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    '0$index',
                    style: TextStyle(
                      color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                text,
                style: theme.textTheme.bodyLarge?.copyWith(
                  height: 1.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildM3RecommendationCard(
    BuildContext context,
    int index,
    String text,
  ) {
    final theme = Theme.of(context);
    final amber = Colors.amber.shade800;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Card(
        elevation: 0,
        color: amber.withValues(alpha: 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(
            color: amber.withValues(alpha: 0.25),
            width: 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: amber,
                child: Text(
                  '$index',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  text,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    height: 1.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _getCategoryForIndex(int index) {
    switch (index) {
      case 0:
        return 'Screen Usage';
      case 1:
        return 'Focus Efficiency';
      case 2:
        return 'Habits & Rest';
      default:
        return 'Wellness Insight';
    }
  }

  Color _getColorForIndex(BuildContext context, int index) {
    final theme = Theme.of(context);
    switch (index) {
      case 0:
        return theme.colorScheme.primary;
      case 1:
        return const Color(0xFF10B981);
      case 2:
        return Colors.purple.shade600;
      default:
        return theme.colorScheme.secondary;
    }
  }

  List<String> _parsePoints(String text, String sectionName) {
    final cleanText = text.replaceAll(RegExp(r'```json|```'), '').trim();
    final lines = cleanText.split('\n');
    bool inSection = false;
    List<String> points = [];

    for (var line in lines) {
      final trimmed = line.trim();
      if (trimmed.toLowerCase().contains(sectionName.toLowerCase())) {
        inSection = true;
        continue;
      }
      if (inSection &&
          (trimmed.toLowerCase().contains('insights') ||
              trimmed.toLowerCase().contains('recommendations')) &&
          !trimmed.toLowerCase().contains(sectionName.toLowerCase())) {
        break;
      }

      if (inSection) {
        if (trimmed == '{' ||
            trimmed == '}' ||
            trimmed == '},' ||
            trimmed == '[' ||
            trimmed == ']' ||
            trimmed == '],' ||
            trimmed.startsWith('```')) {
          continue;
        }

        final match = RegExp(r'^(?:\d+\.|\*|-)\s*(.*)').firstMatch(trimmed);
        if (match != null) {
          String val = match.group(1)!
              .replaceAll('"', '')
              .replaceAll("'", '')
              .trim();
          if (val.isNotEmpty && val != '}' && val != '],') {
            points.add(val);
          }
        } else if (trimmed.isNotEmpty &&
            !trimmed.startsWith('*') &&
            !trimmed.startsWith('{') &&
            !trimmed.startsWith('}')) {
          if (!trimmed.contains('":')) {
            String val = trimmed
                .replaceAll('"', '')
                .replaceAll("'", '')
                .trim();
            if (val.length > 3) points.add(val);
          }
        }
      }
    }
    return points;
  }
}
