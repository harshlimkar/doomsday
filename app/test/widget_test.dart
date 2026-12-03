import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:doomsday_watch/main.dart';
import 'package:doomsday_watch/localization.dart';
import 'package:doomsday_watch/auth_service.dart';

void main() {
  group('Showtime FDFS & chronological sorting', () {
    test('parseShowtimeToMinutes parses AM/PM correctly', () {
      expect(parseShowtimeToMinutes('12:30 AM'), 30);
      expect(parseShowtimeToMinutes('06:00 AM'), 360);
      expect(parseShowtimeToMinutes('11:59 AM'), 719);
      expect(parseShowtimeToMinutes('12:00 PM'), 720);
      expect(parseShowtimeToMinutes('06:30 PM'), 1110);
      expect(parseShowtimeToMinutes('11:45 PM'), 1425);
      expect(parseShowtimeToMinutes('invalid'), 9999);
    });

    test('FDFS morning window covers 04:00 AM to 11:59 AM only', () {
      bool isFdfs(String time) {
        final mins = parseShowtimeToMinutes(time);
        return mins >= 240 && mins < 720;
      }

      expect(isFdfs('06:00 AM'), isTrue);
      expect(isFdfs('09:30 AM'), isTrue);
      expect(isFdfs('11:45 AM'), isTrue);
      expect(isFdfs('12:00 PM'), isFalse);
      expect(isFdfs('03:00 PM'), isFalse);
      expect(isFdfs('01:00 AM'), isFalse);
    });
  });

  group('Localization', () {
    test('AppStrings returns English and Tamil translations', () {
      expect(AppStrings.get('fdfs_title', 'en'), 'FIRST DAY FIRST SHOW');
      expect(AppStrings.get('fdfs_title', 'ta'), 'முதல் நாள் முதல் காட்சி (FDFS)');
      expect(AppStrings.get('tamil', 'en'), 'Tamil');
      expect(AppStrings.get('english', 'ta'), 'ஆங்கிலம்');
      expect(AppStrings.get('unknown_key', 'ta'), 'unknown_key');
    });
  });

  group('Local Auth Persistence', () {
    test('AuthService saves, reads, and clears user session', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await AuthService.getLoggedInUser(), isNull);

      await AuthService.saveUserLocally('Test User', '9876543210', 'user');
      final saved = await AuthService.getLoggedInUser();
      expect(saved, isNotNull);
      expect(saved!['name'], 'Test User');
      expect(saved['phone'], '9876543210');
      expect(saved['role'], 'user');

      await AuthService.clearUser();
      expect(await AuthService.getLoggedInUser(), isNull);
    });
  });
}
