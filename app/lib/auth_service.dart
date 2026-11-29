import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  // Loaded dynamically from .env — NEVER hardcoded in source
  static String get adminPhone => (dotenv.env['ADMIN_PHONE'] ?? '').trim();

  static bool isAdminPhone(String phone) {
    final expected = adminPhone;
    return expected.isNotEmpty && phone.trim() == expected;
  }

  static Future<Map<String, String>?> getLoggedInUser() async {
    final prefs = await SharedPreferences.getInstance();
    final phone = prefs.getString('user_phone');
    final name = prefs.getString('user_name');
    final role = prefs.getString('user_role') ?? 'user';
    if (phone != null && name != null) {
      return {'name': name, 'phone': phone, 'role': role};
    }
    return null;
  }

  static Future<void> saveUserLocally(String name, String phone, String role) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_name', name);
    await prefs.setString('user_phone', phone);
    await prefs.setString('user_role', role);
  }

  static Future<void> clearUser() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('user_name');
    await prefs.remove('user_phone');
    await prefs.remove('user_role');
  }

  static Future<bool> verifyAdminCredentials(String inputPassword) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('admin_auth')
          .doc('credentials')
          .get();
      if (!doc.exists) return false;

      final data = doc.data();
      if (data == null) return false;

      final salt = data['salt'] as String? ?? '';
      final expectedHash = data['password_hash'] as String? ?? '';

      final computedHash = sha256.convert(utf8.encode(inputPassword + salt)).toString();
      return computedHash == expectedHash;
    } catch (_) {
      return false;
    }
  }

  static Future<void> registerUserInFirestore(String name, String phone, String role) async {
    final docRef = FirebaseFirestore.instance.collection('users').doc(phone);
    await docRef.set({
      'name': name.trim(),
      'phone': phone.trim(),
      'role': role,
      'registered_at': DateTime.now().toUtc().toIso8601String(),
    }, SetOptions(merge: true));
  }

  static Future<void> deleteUser(String phone) async {
    await FirebaseFirestore.instance.collection('users').doc(phone).delete();
  }
}
