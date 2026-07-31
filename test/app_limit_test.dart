import 'package:flutter_test/flutter_test.dart';
import 'package:drift_mind/models/app_limit.dart';

void main() {
  group('AppLimit Model Tests', () {
    test('AppLimit formatting for minutes and hours', () {
      final limit30 = AppLimit(
        packageName: 'com.instagram.android',
        appName: 'Instagram',
        limitMinutes: 30,
      );
      expect(limit30.formattedLimit, '30 mins');

      final limit60 = AppLimit(
        packageName: 'com.google.youtube',
        appName: 'YouTube',
        limitMinutes: 60,
      );
      expect(limit60.formattedLimit, '1h');

      final limit90 = AppLimit(
        packageName: 'com.google.chrome',
        appName: 'Chrome',
        limitMinutes: 90,
      );
      expect(limit90.formattedLimit, '1h 30m');
    });

    test('AppLimit serialization toMap and fromMap', () {
      final now = DateTime.now();
      final limit = AppLimit(
        packageName: 'com.facebook.katana',
        appName: 'Facebook',
        limitMinutes: 45,
        isEnabled: true,
        updatedAt: now,
      );

      final map = limit.toMap();
      expect(map['packageName'], 'com.facebook.katana');
      expect(map['appName'], 'Facebook');
      expect(map['limitMinutes'], 45);
      expect(map['isEnabled'], isTrue);

      final restored = AppLimit.fromMap(map);
      expect(restored.packageName, limit.packageName);
      expect(restored.appName, limit.appName);
      expect(restored.limitMinutes, limit.limitMinutes);
      expect(restored.isEnabled, limit.isEnabled);
    });

    test('AppLimit JSON encoding and decoding', () {
      final limit = AppLimit(
        packageName: 'com.twitter.android',
        appName: 'X / Twitter',
        limitMinutes: 15,
        isEnabled: false,
      );

      final jsonStr = limit.toJson();
      final restored = AppLimit.fromJson(jsonStr);

      expect(restored.packageName, 'com.twitter.android');
      expect(restored.appName, 'X / Twitter');
      expect(restored.limitMinutes, 15);
      expect(restored.isEnabled, isFalse);
    });

    test('AppLimit copyWith updates fields correctly', () {
      final original = AppLimit(
        packageName: 'com.tiktok.android',
        appName: 'TikTok',
        limitMinutes: 20,
        isEnabled: true,
      );

      final updated = original.copyWith(limitMinutes: 40, isEnabled: false);
      expect(updated.packageName, 'com.tiktok.android');
      expect(updated.limitMinutes, 40);
      expect(updated.isEnabled, isFalse);
    });
  });
}
