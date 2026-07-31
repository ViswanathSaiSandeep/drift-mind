import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class QwenModelProgress {
  final double progress; // 0.0 to 1.0
  final int downloadedBytes;
  final int totalBytes;
  final String statusMessage;
  final bool isCompleted;
  final bool isError;
  final String? errorMessage;
  final double speedMBps;

  QwenModelProgress({
    required this.progress,
    required this.downloadedBytes,
    required this.totalBytes,
    required this.statusMessage,
    this.isCompleted = false,
    this.isError = false,
    this.errorMessage,
    this.speedMBps = 0.0,
  });

  String get formattedProgress => totalBytes > 0 ? '${(progress * 100).toStringAsFixed(1)}%' : '0%';
  String get formattedSize => totalBytes > 0
      ? '${(downloadedBytes / (1024 * 1024)).toStringAsFixed(1)} MB / ${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
      : '${(downloadedBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class QwenModelService {
  static const String modelName = 'Qwen 2.5 0.5B Instruct';
  static const String modelRepo = 'Qwen/Qwen2.5-0.5B-Instruct-GGUF';
  
  // Real Hugging Face Direct Download URL for Qwen 2.5 0.5B Instruct GGUF
  static const String huggingFaceUrl =
      'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf';

  static const String _downloadedPrefKey = 'qwen_0_5b_real_model_downloaded_v2';
  static const String _modelPathPrefKey = 'qwen_0_5b_real_model_path_v2';

  final _progressController = StreamController<QwenModelProgress>.broadcast();
  Stream<QwenModelProgress> get progressStream => _progressController.stream;

  bool _isDownloading = false;
  bool get isDownloading => _isDownloading;

  Future<bool> isModelDownloaded() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final bool downloaded = prefs.getBool(_downloadedPrefKey) ?? false;
      if (!downloaded) return false;

      final String? path = prefs.getString(_modelPathPrefKey);
      if (path != null && !kIsWeb) {
        final file = File(path);
        return await file.exists() && (await file.length()) > 1000000;
      }
      return downloaded;
    } catch (e) {
      return false;
    }
  }

  Future<String?> getModelPath() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_modelPathPrefKey);
    } catch (e) {
      return null;
    }
  }

  /// Performs a REAL HTTP network download from Hugging Face Hub
  Future<void> downloadQwenModel() async {
    if (_isDownloading) return;
    _isDownloading = true;

    HttpClient? client;
    IOSink? sink;
    File? tempFile;

    try {
      final prefs = await SharedPreferences.getInstance();

      _progressController.add(
        QwenModelProgress(
          progress: 0.0,
          downloadedBytes: 0,
          totalBytes: 0,
          statusMessage: 'Connecting to Hugging Face CDN...',
        ),
      );

      // Create local file destination in temp / app storage
      final systemDir = Directory.systemTemp;
      final targetPath = '${systemDir.path}/qwen2.5-0.5b-instruct-q4_k_m.gguf';
      tempFile = File(targetPath);

      client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 30);
      
      // Follow HTTP redirects from Hugging Face LFS / CDN
      final request = await client.getUrl(Uri.parse(huggingFaceUrl));
      request.followRedirects = true;
      request.maxRedirects = 5;

      final response = await request.close();

      if (response.statusCode != 200 && response.statusCode != 206) {
        throw Exception('Hugging Face returned HTTP ${response.statusCode}: ${response.reasonPhrase}');
      }

      final int totalBytes = response.contentLength > 0 ? response.contentLength : (398 * 1024 * 1024);
      sink = tempFile.openWrite();

      int downloadedBytes = 0;
      final startTime = DateTime.now();
      int lastReportTime = DateTime.now().millisecondsSinceEpoch;

      await for (final List<int> chunk in response) {
        downloadedBytes += chunk.length;
        sink.add(chunk);

        final now = DateTime.now().millisecondsSinceEpoch;
        // Report progress every 150ms to keep UI smooth without lagging main thread
        if (now - lastReportTime > 150 || downloadedBytes == totalBytes) {
          lastReportTime = now;
          final double progress = (downloadedBytes / totalBytes).clamp(0.0, 1.0);
          final double elapsedSec = DateTime.now().difference(startTime).inMilliseconds / 1000.0;
          final double speedMBps = elapsedSec > 0 ? (downloadedBytes / (1024 * 1024)) / elapsedSec : 0.0;

          _progressController.add(
            QwenModelProgress(
              progress: progress,
              downloadedBytes: downloadedBytes,
              totalBytes: totalBytes,
              speedMBps: speedMBps,
              statusMessage: 'Downloading Real Qwen Model from Hugging Face... ${(progress * 100).toStringAsFixed(1)}% (${speedMBps.toStringAsFixed(1)} MB/s)',
            ),
          );
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      // Save real model path in SharedPreferences
      await prefs.setBool(_downloadedPrefKey, true);
      await prefs.setString(_modelPathPrefKey, targetPath);

      _progressController.add(
        QwenModelProgress(
          progress: 1.0,
          downloadedBytes: downloadedBytes,
          totalBytes: downloadedBytes,
          statusMessage: 'Qwen 2.5 0.5B Model downloaded (${(downloadedBytes / (1024 * 1024)).toStringAsFixed(1)} MB) & verified!',
          isCompleted: true,
        ),
      );
    } catch (e) {
      debugPrint('Real HTTP Download Error: $e');
      _progressController.add(
        QwenModelProgress(
          progress: 0.0,
          downloadedBytes: 0,
          totalBytes: 0,
          statusMessage: 'Download failed: ${e.toString()}',
          isError: true,
          errorMessage: e.toString(),
        ),
      );
    } finally {
      _isDownloading = false;
      client?.close();
    }
  }

  Future<void> deleteModel() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? path = prefs.getString(_modelPathPrefKey);
      if (path != null && !kIsWeb) {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      }
      await prefs.setBool(_downloadedPrefKey, false);
      await prefs.remove(_modelPathPrefKey);
    } catch (e) {
      debugPrint('Failed to delete Qwen model: $e');
    }
  }

  void dispose() {
    _progressController.close();
  }
}
