import 'dart:convert';

class AppLimit {
  final String packageName;
  final String appName;
  final int limitMinutes;
  final bool isEnabled;
  final DateTime updatedAt;

  AppLimit({
    required this.packageName,
    required this.appName,
    required this.limitMinutes,
    this.isEnabled = true,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now();

  AppLimit copyWith({
    String? packageName,
    String? appName,
    int? limitMinutes,
    bool? isEnabled,
    DateTime? updatedAt,
  }) {
    return AppLimit(
      packageName: packageName ?? this.packageName,
      appName: appName ?? this.appName,
      limitMinutes: limitMinutes ?? this.limitMinutes,
      isEnabled: isEnabled ?? this.isEnabled,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'packageName': packageName,
      'appName': appName,
      'limitMinutes': limitMinutes,
      'isEnabled': isEnabled,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory AppLimit.fromMap(Map<String, dynamic> map) {
    return AppLimit(
      packageName: map['packageName'] ?? '',
      appName: map['appName'] ?? '',
      limitMinutes: map['limitMinutes'] ?? 30,
      isEnabled: map['isEnabled'] ?? true,
      updatedAt: map['updatedAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['updatedAt'])
          : DateTime.now(),
    );
  }

  String toJson() => json.encode(toMap());

  factory AppLimit.fromJson(String source) => AppLimit.fromMap(json.decode(source));

  Duration get limitDuration => Duration(minutes: limitMinutes);

  String get formattedLimit {
    if (limitMinutes < 60) {
      return '$limitMinutes mins';
    }
    final hours = limitMinutes ~/ 60;
    final mins = limitMinutes % 60;
    if (mins == 0) {
      return '${hours}h';
    }
    return '${hours}h ${mins}m';
  }
}
