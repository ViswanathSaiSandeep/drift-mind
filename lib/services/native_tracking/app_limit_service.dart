import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/app_limit.dart';

class AppLimitService {
  static const _channel = MethodChannel('com.driftmind.app/usage_stats');
  static const String _limitsStorageKey = 'drift_mind_app_limits_v1';
  static const String _pinStorageKey = 'drift_mind_security_pin_v1';

  Future<List<AppLimit>> getAppLimits() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? jsonStr = prefs.getString(_limitsStorageKey);
      List<AppLimit> limits;
      if (jsonStr == null || jsonStr.isEmpty) {
        limits = _getSampleDefaultLimits();
      } else {
        final List<dynamic> list = json.decode(jsonStr);
        limits = list.map((item) => AppLimit.fromMap(Map<String, dynamic>.from(item))).toList();
      }

      // Always sync current limits to Native Android SharedPreferences
      if (!kIsWeb) {
        final String syncJson = json.encode(limits.map((l) => l.toMap()).toList());
        await _channel.invokeMethod('syncAppLimits', {'limitsJson': syncJson});
        if (limits.any((l) => l.isEnabled)) {
          await startLockService();
        }
      }

      return limits;
    } catch (e) {
      debugPrint('Failed to load app limits: $e');
      return _getSampleDefaultLimits();
    }
  }

  Future<void> saveAppLimits(List<AppLimit> limits) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String jsonStr = json.encode(limits.map((l) => l.toMap()).toList());
      await prefs.setString(_limitsStorageKey, jsonStr);

      // Sync to Native Android SharedPreferences and start service if on Android
      if (!kIsWeb) {
        await _channel.invokeMethod('syncAppLimits', {'limitsJson': jsonStr});
        if (limits.any((l) => l.isEnabled)) {
          await startLockService();
        }
      }
    } catch (e) {
      debugPrint('Failed to save app limits: $e');
    }
  }

  Future<void> setAppLimit(AppLimit limit) async {
    final limits = await getAppLimits();
    final index = limits.indexWhere((l) => l.packageName == limit.packageName);
    if (index >= 0) {
      limits[index] = limit;
    } else {
      limits.add(limit);
    }
    await saveAppLimits(limits);
  }

  Future<void> removeAppLimit(String packageName) async {
    final limits = await getAppLimits();
    limits.removeWhere((l) => l.packageName == packageName);
    await saveAppLimits(limits);
  }

  Future<bool> hasOverlayPermission() async {
    if (kIsWeb) return true;
    try {
      final bool hasPermission = await _channel.invokeMethod('hasOverlayPermission');
      return hasPermission;
    } catch (e) {
      debugPrint('Failed to check overlay permission: $e');
      return false;
    }
  }

  Future<void> openOverlaySettings() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod('openOverlaySettings');
    } catch (e) {
      debugPrint('Failed to open overlay settings: $e');
    }
  }

  Future<void> openOemPermissions() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod('openOemPermissions');
    } catch (e) {
      debugPrint('Failed to open OEM permissions: $e');
    }
  }

  Future<bool> hasFullScreenIntentPermission() async {
    if (kIsWeb) return true;
    try {
      final bool hasPermission = await _channel.invokeMethod('hasFullScreenIntentPermission');
      return hasPermission;
    } catch (e) {
      debugPrint('Failed to check full screen intent permission: $e');
      return true; // Assume granted if check fails
    }
  }

  Future<void> openFullScreenIntentSettings() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod('openFullScreenIntentSettings');
    } catch (e) {
      debugPrint('Failed to open full screen intent settings: $e');
    }
  }

  Future<bool> hasAccessibilityPermission() async {
    if (kIsWeb) return true;
    try {
      final bool hasPermission = await _channel.invokeMethod('hasAccessibilityPermission');
      return hasPermission;
    } catch (e) {
      debugPrint('Failed to check accessibility permission: $e');
      return false;
    }
  }

  Future<void> openAccessibilitySettings() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod('openAccessibilitySettings');
    } catch (e) {
      debugPrint('Failed to open accessibility settings: $e');
    }
  }

  Future<bool> startLockService() async {
    if (kIsWeb) return true;
    try {
      final bool success = await _channel.invokeMethod('startLockService');
      return success;
    } catch (e) {
      debugPrint('Failed to start lock service: $e');
      return false;
    }
  }

  Future<bool> stopLockService() async {
    if (kIsWeb) return true;
    try {
      final bool success = await _channel.invokeMethod('stopLockService');
      return success;
    } catch (e) {
      debugPrint('Failed to stop lock service: $e');
      return false;
    }
  }

  Future<bool> isLockServiceRunning() async {
    if (kIsWeb) return true;
    try {
      final bool isRunning = await _channel.invokeMethod('isLockServiceRunning');
      return isRunning;
    } catch (e) {
      debugPrint('Failed to check lock service status: $e');
      return false;
    }
  }

  Future<String> getSecurityPin() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_pinStorageKey) ?? '0000';
    } catch (e) {
      return '0000';
    }
  }

  Future<void> setSecurityPin(String pin) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_pinStorageKey, pin);
      if (!kIsWeb) {
        await _channel.invokeMethod('setSecurityPin', {'pin': pin});
      }
    } catch (e) {
      debugPrint('Failed to set security pin: $e');
    }
  }

  List<AppLimit> _getSampleDefaultLimits() {
    return [
      AppLimit(
        packageName: 'com.google.android.youtube',
        appName: 'YouTube',
        limitMinutes: 45,
        isEnabled: true,
      ),
      AppLimit(
        packageName: 'com.android.chrome',
        appName: 'Chrome',
        limitMinutes: 60,
        isEnabled: true,
      ),
    ];
  }
}
