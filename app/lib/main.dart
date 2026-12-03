import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'firebase_options.dart';
import 'localization.dart';
import 'auth_service.dart';

// Top-level chronological showtime parser used by FDFS & showtime sorting
int parseShowtimeToMinutes(String timeStr) {
  try {
    final clean = timeStr.trim().toUpperCase();
    final isPm = clean.endsWith('PM');
    final isAm = clean.endsWith('AM');
    final digits = clean.replaceAll(RegExp(r'[^\d:]'), '').split(':');
    if (digits.length >= 2) {
      int h = int.parse(digits[0]);
      int m = int.parse(digits[1]);
      if (isPm && h < 12) h += 12;
      if (isAm && h == 12) h = 0;
      return h * 60 + m;
    }
  } catch (_) {}
  return 9999;
}

// Direct link launcher for District & BookMyShow across Web and Mobile
Future<void> launchBookingUrl(String url) async {
  if (url.isEmpty) return;
  try {
    final uri = Uri.parse(url.trim());
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      await launchUrl(uri, mode: LaunchMode.platformDefault);
    }
  } catch (_) {
    Clipboard.setData(ClipboardData(text: url));
  }
}

// ── Native MethodChannel to Kotlin alarm ─────────────────────────────────────
const _alarmChannel = MethodChannel('com.doomsdaywatch/alarm');

// ── FCM Background Handler (top-level) ────────────────────────────────────────
@pragma('vm:entry-point')
Future<void> _fcmBackgroundHandler(RemoteMessage message) async {
  try {
    await dotenv.load(fileName: ".env");
  } catch (_) {}
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (message.notification != null || message.data.isNotEmpty) {
    try {
      await _alarmChannel.invokeMethod('start');
    } catch (_) {}
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await dotenv.load(fileName: ".env");
  } catch (e) {
    debugPrint("dotenv load warning: $e");
  }
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (!kIsWeb) {
    FirebaseMessaging.onBackgroundMessage(_fcmBackgroundHandler);
  }
  runApp(const DoomsdayWatchApp());
}

class DoomsdayWatchApp extends StatefulWidget {
  const DoomsdayWatchApp({super.key});

  @override
  State<DoomsdayWatchApp> createState() => _DoomsdayWatchAppState();
}

class _DoomsdayWatchAppState extends State<DoomsdayWatchApp> {
  String _langCode = 'en';

  void _toggleLanguage() {
    HapticFeedback.lightImpact();
    setState(() {
      _langCode = _langCode == 'en' ? 'ta' : 'en';
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Doomsday Watch',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF08090C),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00E676),
          surface: Color(0xFF12141A),
          onPrimary: Colors.black,
        ),
        cardColor: const Color(0xFF14171E),
        dividerColor: const Color(0xFF1F232D),
      ),
      home: RootNavigation(
        langCode: _langCode,
        onToggleLang: _toggleLanguage,
      ),
    );
  }
}

// ── Root Navigation: Login vs Main Screen ───────────────────────────────────

class RootNavigation extends StatefulWidget {
  final String langCode;
  final VoidCallback onToggleLang;

  const RootNavigation({
    super.key,
    required this.langCode,
    required this.onToggleLang,
  });

  @override
  State<RootNavigation> createState() => _RootNavigationState();
}

class _RootNavigationState extends State<RootNavigation> {
  bool _isLoading = true;
  Map<String, String>? _currentUser;

  @override
  void initState() {
    super.initState();
    _checkLogin();
  }

  Future<void> _checkLogin() async {
    final user = await AuthService.getLoggedInUser();
    if (mounted) {
      setState(() {
        _currentUser = user;
        _isLoading = false;
      });
    }
  }

  void _onLoginSuccess(Map<String, String> user) {
    setState(() {
      _currentUser = user;
    });
  }

  void _onSignOut() async {
    HapticFeedback.mediumImpact();
    await AuthService.clearUser();
    setState(() {
      _currentUser = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFF08090C),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF00E676)),
        ),
      );
    }

    if (_currentUser == null) {
      return LoginScreen(
        langCode: widget.langCode,
        onToggleLang: widget.onToggleLang,
        onLoginSuccess: _onLoginSuccess,
      );
    }

    return MainCinemaScreen(
      user: _currentUser!,
      langCode: widget.langCode,
      onToggleLang: widget.onToggleLang,
      onSignOut: _onSignOut,
    );
  }
}

// ── Glassmorphism Frosted Glass Container (High-Performance GPU Accelerated) ──

class GlassContainer extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final Color? borderColor;
  final double borderWidth;
  final double? blur;
  final double opacity;
  final Color? tintColor;

  const GlassContainer({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = 16.0,
    this.borderColor,
    this.borderWidth = 1.0,
    this.blur,
    this.opacity = 0.48,
    this.tintColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: (tintColor ?? const Color(0xFF0C1018)).withValues(alpha: opacity),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: borderColor ?? Colors.white.withValues(alpha: 0.12),
          width: borderWidth,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

// ── 1. Login / Registration Screen (Human-Centered Design) ──────────────────

class LoginScreen extends StatefulWidget {
  final String langCode;
  final VoidCallback onToggleLang;
  final Function(Map<String, String>) onLoginSuccess;

  const LoginScreen({
    super.key,
    required this.langCode,
    required this.onToggleLang,
    required this.onLoginSuccess,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _adminPassCtrl = TextEditingController();

  bool _isAdminPhone = false;
  bool _isSubmitting = false;
  bool _obscureAdminPass = true;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _phoneCtrl.addListener(() {
      final text = _phoneCtrl.text.trim();
      final isAdmin = AuthService.isAdminPhone(text);
      if (isAdmin != _isAdminPhone) {
        setState(() => _isAdminPhone = isAdmin);
      }
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _adminPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();

    if (name.isEmpty) {
      setState(() => _errorMsg = 'Please enter your full name');
      return;
    }
    if (phone.length != 10) {
      setState(() => _errorMsg = 'Please enter a valid 10-digit mobile number');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMsg = null;
    });

    try {
      if (_isAdminPhone) {
        final pass = _adminPassCtrl.text.trim();
        if (pass.isEmpty) {
          setState(() {
            _errorMsg = 'Please enter the admin security password';
            _isSubmitting = false;
          });
          return;
        }

        final isValid = await AuthService.verifyAdminCredentials(pass);
        if (!isValid) {
          setState(() {
            _errorMsg = 'Incorrect admin security password';
            _isSubmitting = false;
          });
          return;
        }

        await AuthService.saveUserLocally(name, phone, 'admin');
        await AuthService.registerUserInFirestore(name, phone, 'admin');
        HapticFeedback.heavyImpact();
        widget.onLoginSuccess({'name': name, 'phone': phone, 'role': 'admin'});
      } else {
        await AuthService.saveUserLocally(name, phone, 'user');
        await AuthService.registerUserInFirestore(name, phone, 'user');
        HapticFeedback.lightImpact();
        widget.onLoginSuccess({'name': name, 'phone': phone, 'role': 'user'});
      }
    } catch (e) {
      setState(() {
        _errorMsg = 'Registration failed: ${e.toString()}';
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.langCode;
    return Scaffold(
      backgroundColor: const Color(0xFF08090C),
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          // Background poster with elegant dark gradient
          Positioned.fill(
            child: Image.asset(
              'assets/doomsday_poster.png',
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
            ),
          ),
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.25),
                    Colors.black.withValues(alpha: 0.40),
                    const Color(0xFF06080C).withValues(alpha: 0.65),
                  ],
                ),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // Top language bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00E676).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.3)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.radar, color: Color(0xFF00E676), size: 14),
                            SizedBox(width: 5),
                            Text(
                              'CHENNAI RADAR',
                              style: TextStyle(
                                color: Color(0xFF00E676),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF00E676),
                          backgroundColor: const Color(0xFF14171E),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: const BorderSide(color: Color(0xFF262B36)),
                          ),
                        ),
                        onPressed: widget.onToggleLang,
                        icon: const Icon(Icons.language, size: 16),
                        label: Text(
                          lang == 'en' ? 'தமிழ்' : 'English',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 10),

                        // App Emblem with subtle pulse
                        Center(
                          child: Container(
                            width: 76,
                            height: 76,
                            decoration: BoxDecoration(
                              color: const Color(0xFF14171E),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: const Color(0xFF00E676), width: 1.5),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF00E676).withValues(alpha: 0.25),
                                  blurRadius: 20,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.notifications_active,
                              color: Color(0xFF00E676),
                              size: 38,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        Text(
                          AppStrings.get('login_title', lang),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          AppStrings.get('login_tagline', lang),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF00E676),
                            fontWeight: FontWeight.w600,
                          ),
                        ),

                        const SizedBox(height: 28),

                        // Form Card with Glassmorphism
                        GlassContainer(
                          padding: const EdgeInsets.all(22),
                          borderRadius: 22,
                          blur: 16,
                          opacity: 0.38,
                          tintColor: const Color(0xFF0C1018),
                          borderColor: Colors.white.withValues(alpha: 0.14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppStrings.get('name_label', lang),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.white70,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.3,
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: _nameCtrl,
                                style: const TextStyle(color: Colors.white, fontSize: 14),
                                textCapitalization: TextCapitalization.words,
                                decoration: InputDecoration(
                                  prefixIcon: const Icon(Icons.person_outline, color: Color(0xFF00E676), size: 20),
                                  hintText: 'Enter your full name',
                                  hintStyle: const TextStyle(color: Colors.white30, fontSize: 13),
                                  filled: true,
                                  fillColor: const Color(0xFF0B0C10),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Color(0xFF262A34)),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Color(0xFF262A34)),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Color(0xFF00E676)),
                                  ),
                                ),
                              ),

                              const SizedBox(height: 18),

                              Text(
                                AppStrings.get('phone_label', lang),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.white70,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.3,
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: _phoneCtrl,
                                keyboardType: TextInputType.phone,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(10),
                                ],
                                style: const TextStyle(color: Colors.white, fontSize: 14, letterSpacing: 1.1),
                                decoration: InputDecoration(
                                  prefixIcon: const Icon(Icons.phone_android, color: Color(0xFF00E676), size: 20),
                                  prefixText: '+91 ',
                                  prefixStyle: const TextStyle(color: Color(0xFF00E676), fontWeight: FontWeight.bold),
                                  hintText: '9XXXXXXXX0',
                                  hintStyle: const TextStyle(color: Colors.white30, fontSize: 13),
                                  filled: true,
                                  fillColor: const Color(0xFF0B0C10),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Color(0xFF262A34)),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Color(0xFF262A34)),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Color(0xFF00E676)),
                                  ),
                                ),
                              ),

                              // If admin phone is detected, ask for admin pass
                              if (_isAdminPhone) ...[
                                const SizedBox(height: 18),
                                Text(
                                  AppStrings.get('admin_pass_label', lang),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF00E676),
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _adminPassCtrl,
                                  obscureText: _obscureAdminPass,
                                  style: const TextStyle(color: Colors.white, fontSize: 14),
                                  decoration: InputDecoration(
                                    prefixIcon: const Icon(Icons.lock_outline, color: Color(0xFF00E676), size: 20),
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _obscureAdminPass ? Icons.visibility_off : Icons.visibility,
                                        color: Colors.white54,
                                        size: 18,
                                      ),
                                      onPressed: () => setState(() => _obscureAdminPass = !_obscureAdminPass),
                                    ),
                                    hintText: 'Enter admin security password',
                                    hintStyle: const TextStyle(color: Colors.white30, fontSize: 13),
                                    filled: true,
                                    fillColor: const Color(0xFF0B0C10),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(color: Color(0xFF00E676)),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(color: Color(0xFF00E676)),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(color: Color(0xFF00E676), width: 1.5),
                                    ),
                                  ),
                                ),
                              ],

                              if (_errorMsg != null) ...[
                                const SizedBox(height: 14),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: Colors.red.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4)),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.error_outline, color: Colors.redAccent, size: 16),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _errorMsg!,
                                          style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],

                              const SizedBox(height: 24),

                              SizedBox(
                                width: double.infinity,
                                height: 50,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF00E676),
                                    foregroundColor: Colors.black,
                                    elevation: 2,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  onPressed: _isSubmitting ? null : _submit,
                                  child: _isSubmitting
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                                        )
                                      : Text(
                                          AppStrings.get('continue_btn', lang),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                            letterSpacing: 0.3,
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 20),
                        const Center(
                          child: Text(
                            'Critical alert alarms will trigger automatically when tickets drop.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11, color: Colors.white38),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Center(
                          child: InkWell(
                            onTap: () async {
                              final uri = Uri.parse('https://www.linkedin.com/in/harsh-limkar/');
                              if (await canLaunchUrl(uri)) {
                                await launchUrl(uri, mode: LaunchMode.externalApplication);
                              }
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(Icons.link, size: 14, color: Color(0xFF00E676)),
                                  SizedBox(width: 6),
                                  Text(
                                    'Built by Harsh Limkar',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF00E676),
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── 2. Main Cinema Screen (Grouped Theaters matching user reference) ─────────

class MainCinemaScreen extends StatefulWidget {
  final Map<String, String> user;
  final String langCode;
  final VoidCallback onToggleLang;
  final VoidCallback onSignOut;

  const MainCinemaScreen({
    super.key,
    required this.user,
    required this.langCode,
    required this.onToggleLang,
    required this.onSignOut,
  });

  @override
  State<MainCinemaScreen> createState() => _MainCinemaScreenState();
}

class _MainCinemaScreenState extends State<MainCinemaScreen> with WidgetsBindingObserver {
  bool _alarmActive = false;
  String _searchQuery = '';
  String _selectedLangFilter = 'all';    // 'all' | 'Tamil' | 'English'
  String _selectedPlatform = 'all';      // 'all' | 'district' | 'bookmyshow'
  Set<String> _favoriteCinemas = {};

  // Alert mode: 'sound_vibrate' (Default) | 'vibrate_only' | 'sound_only'
  String _alertMode = 'sound_vibrate';
  bool _showOnboarding = false;

  // Tracks which cinema/showtime opened tickets when alarm fires
  String? _alertCinema;
  String? _alertShowtime;
  String? _alertFormat;
  String? _alertBookingUrl;

  final TextEditingController _searchCtrl = TextEditingController();
  StreamSubscription? _fcmSub;
  Timer? _playbackSyncTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadFavorites();
    _loadAlertMode();
    _checkOnboarding();
    _setupFCM();
    _startPlaybackSync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncAlarmState();
    }
  }

  void _startPlaybackSync() {
    if (kIsWeb) return;
    _syncAlarmState();
    _playbackSyncTimer = Timer.periodic(const Duration(milliseconds: 800), (_) {
      _syncAlarmState();
    });
  }

  Future<void> _syncAlarmState() async {
    if (kIsWeb) return;
    try {
      final bool? isPlaying = await _alarmChannel.invokeMethod<bool>('isPlaying');
      if (mounted && isPlaying != null && isPlaying != _alarmActive) {
        setState(() => _alarmActive = isPlaying);
      }
    } catch (_) {}
  }

  Future<void> _handleMusicToggle() async {
    HapticFeedback.heavyImpact();
    if (_alarmActive) {
      await _stopAlarm();
    } else {
      await _startAlarm(
        cinema: _alertCinema ?? 'Casino Cinemas (Pure RGB Laser)',
        showtime: _alertShowtime ?? '11:00 PM',
        format: _alertFormat ?? 'ATMOS X RGB',
        url: _alertBookingUrl ?? (dotenv.env['DEFAULT_BOOKING_URL'] ?? ''),
      );
    }
  }

  Future<void> _loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    final favList = prefs.getStringList('favorite_cinemas') ?? [];
    if (mounted) setState(() => _favoriteCinemas = favList.toSet());
  }

  Future<void> _loadAlertMode() async {
    final prefs = await SharedPreferences.getInstance();
    final mode = prefs.getString('alert_mode') ?? 'vibrate_only';
    if (mounted) setState(() => _alertMode = mode);
  }

  Future<void> _setAlertMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('alert_mode', mode);
    setState(() => _alertMode = mode);
    HapticFeedback.heavyImpact();
    if (!kIsWeb) {
      try {
        await _alarmChannel.invokeMethod('setAlertMode', {'mode': mode});
        if (mode == 'vibrate_only' || mode == 'sound_vibrate') {
          await _alarmChannel.invokeMethod('testVibrate');
        }
      } catch (_) {}
    }
  }

  Future<void> _checkOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    final done = prefs.getBool('onboarding_complete') ?? false;
    if (!done && mounted) {
      setState(() => _showOnboarding = true);
    }
  }

  Future<void> _completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_complete', true);
    if (mounted) setState(() => _showOnboarding = false);
  }

  Future<void> _toggleFavorite(String cinemaName) async {
    HapticFeedback.selectionClick();
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      if (_favoriteCinemas.contains(cinemaName)) {
        _favoriteCinemas.remove(cinemaName);
      } else {
        _favoriteCinemas.add(cinemaName);
      }
    });
    await prefs.setStringList('favorite_cinemas', _favoriteCinemas.toList());
  }

  Future<void> _setupFCM() async {
    try {
      final fcm = FirebaseMessaging.instance;
      await fcm.requestPermission();
      if (!kIsWeb) {
        await fcm.subscribeToTopic('doomsday_watch');
      }

      _fcmSub = FirebaseMessaging.onMessage.listen((msg) {
        final data = msg.data;
        final cinema = data['cinema'] ?? msg.notification?.title ?? 'Cinema';
        final showtime = data['showtime'] ?? '';
        final fmt = data['format'] ?? '';
        final url = data['booking_url'] ?? '';
        _startAlarm(cinema: cinema, showtime: showtime, format: fmt, url: url);
      });
    } catch (e) {
      debugPrint("FCM setup notice: $e");
    }
  }

  Future<void> _startAlarm({String? cinema, String? showtime, String? format, String? url}) async {
    HapticFeedback.heavyImpact();
    final chosenCinema = cinema ?? _alertCinema ?? 'Casino Cinemas (Pure RGB Laser)';
    final chosenShowtime = showtime ?? _alertShowtime ?? '11:00 PM';
    final chosenFormat = format ?? _alertFormat ?? 'ATMOS X RGB';
    final chosenUrl = url ?? _alertBookingUrl;

    if (mounted) {
      setState(() {
        _alertCinema = chosenCinema;
        _alertShowtime = chosenShowtime;
        _alertFormat = chosenFormat;
        _alertBookingUrl = chosenUrl;
        _alarmActive = true;
      });
    }

    if (!kIsWeb) {
      try {
        await _alarmChannel.invokeMethod('start', {
          'cinema': chosenCinema,
          'showtime': chosenShowtime,
          'format': chosenFormat,
        });
      } catch (_) {}
    }
  }

  Future<void> _stopAlarm() async {
    HapticFeedback.mediumImpact();
    if (!kIsWeb) {
      try {
        await _alarmChannel.invokeMethod('stop');
      } catch (_) {}
    }
    if (mounted) setState(() => _alarmActive = false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _playbackSyncTimer?.cancel();
    _searchCtrl.dispose();
    _fcmSub?.cancel();
    super.dispose();
  }

  void _openAdminPanel() {
    HapticFeedback.lightImpact();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminDashboardScreen(langCode: widget.langCode),
      ),
    );
  }

  void _showSettingsSheet() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF12141A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40, height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Row(
                    children: [
                      Icon(Icons.settings, color: Color(0xFF00E676), size: 20),
                      SizedBox(width: 8),
                      Text(
                        'ALERT SETTINGS',
                        style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Choose how you want to be alerted when tickets open.',
                    style: TextStyle(fontSize: 12, color: Colors.white60),
                  ),
                  const SizedBox(height: 18),
                  _buildAlertModeOption(
                    icon: Icons.vibration,
                    label: 'Vibrate Only',
                    subtitle: 'Haptic vibration pattern — silent & discreet',
                    value: 'vibrate_only',
                    badge: 'DEFAULT',
                    setSheetState: setSheetState,
                  ),
                  const SizedBox(height: 8),
                  _buildAlertModeOption(
                    icon: Icons.volume_up_rounded,
                    label: 'Sound + Vibration',
                    subtitle: 'Loud X-Men siren + continuous vibration',
                    value: 'sound_vibrate',
                    badge: 'OPTIONAL',
                    setSheetState: setSheetState,
                  ),
                  const SizedBox(height: 8),
                  _buildAlertModeOption(
                    icon: Icons.volume_up_rounded,
                    label: 'Sound Only',
                    subtitle: 'Loud X-Men siren at max volume',
                    value: 'sound_only',
                    badge: 'OPTIONAL',
                    setSheetState: setSheetState,
                  ),
                  const SizedBox(height: 16),
                  InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _showOnboarding = true);
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF14171E),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.35)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.help_outline, color: Color(0xFF00E676), size: 20),
                          SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('App Instructions & Guide', style: TextStyle(
                                  color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold,
                                )),
                                SizedBox(height: 2),
                                Text('How alarms, ringtones & bookings work', style: TextStyle(
                                  color: Colors.white54, fontSize: 10,
                                )),
                              ],
                            ),
                          ),
                          Icon(Icons.arrow_forward_ios, color: Colors.white38, size: 12),
                        ],
                      ),
                    ),
                  ),
                  if (widget.user['role'] == 'admin') ...[
                    const SizedBox(height: 10),
                    InkWell(
                      onTap: () {
                        Navigator.pop(ctx);
                        _openAdminPanel();
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00E676).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.4)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.admin_panel_settings, color: Color(0xFF00E676), size: 20),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Admin Control Panel',
                                style: TextStyle(color: Color(0xFF00E676), fontSize: 13, fontWeight: FontWeight.bold),
                              ),
                            ),
                            Icon(Icons.arrow_forward_ios, color: Color(0xFF00E676), size: 12),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      widget.onSignOut();
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.25)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.logout, color: Colors.redAccent, size: 20),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Sign Out',
                              style: TextStyle(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAlertModeOption({
    required IconData icon,
    required String label,
    required String subtitle,
    required String value,
    String? badge,
    required StateSetter setSheetState,
  }) {
    final isSelected = _alertMode == value;
    final isDefault = value == 'vibrate_only';
    return InkWell(
      onTap: () {
        _setAlertMode(value);
        setSheetState(() {});
      },
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF00E676).withValues(alpha: 0.15)
              : Colors.black.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? const Color(0xFF00E676) : Colors.white.withValues(alpha: 0.1),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: isSelected ? const Color(0xFF00E676) : Colors.white54, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(label, style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700,
                        color: isSelected ? const Color(0xFF00E676) : Colors.white,
                      )),
                      if (badge != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isDefault
                                ? const Color(0xFF00E676).withValues(alpha: 0.18)
                                : Colors.white.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isDefault
                                  ? const Color(0xFF00E676).withValues(alpha: 0.6)
                                  : Colors.white24,
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                              color: isDefault ? const Color(0xFF00E676) : Colors.white70,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.white54)),
                ],
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 22, height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? const Color(0xFF00E676) : Colors.transparent,
                border: Border.all(
                  color: isSelected ? const Color(0xFF00E676) : Colors.white38,
                  width: 2,
                ),
              ),
              child: isSelected
                  ? const Icon(Icons.check, size: 14, color: Colors.black)
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOnboardingOverlay() {
    return Container(
      color: Colors.black.withValues(alpha: 0.95),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white70, size: 24),
                  onPressed: _completeOnboarding,
                ),
              ),
              Container(
                width: 76, height: 76,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFF00E676), width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF00E676).withValues(alpha: 0.3),
                      blurRadius: 24, spreadRadius: 2,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.asset('assets/app_logo.png', fit: BoxFit.cover),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Welcome to\nDOOMSDAY WATCH',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Your Avengers: Doomsday ticket radar',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Color(0xFF00E676), fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 32),

              _buildOnboardingStep(
                icon: Icons.radar,
                title: 'Real-Time Monitoring',
                description: 'Scans District & BookMyShow every 30 seconds for ticket availability across all Chennai cinemas.',
              ),
              _buildOnboardingStep(
                icon: Icons.vibration,
                title: 'Vibration Alert (Default)',
                description: 'By default, urgent haptic vibrations alert you when tickets drop. Sound is optional!',
              ),
              _buildOnboardingStep(
                icon: Icons.notifications_active,
                title: 'Sound Siren (Optional)',
                description: 'Want loud siren alerts? Enable Sound + Vibration or Sound Only anytime from Settings.',
              ),
              _buildOnboardingStep(
                icon: Icons.open_in_new,
                title: 'One-Tap Direct Booking',
                description: 'Tap any showtime to instantly launch District or BookMyShow and secure your seats.',
              ),

              const SizedBox(height: 28),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF00E676),
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _completeOnboarding,
                  child: const Text(
                    'GET STARTED',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, letterSpacing: 1),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOnboardingStep({
    required IconData icon,
    required String title,
    required String description,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42, height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFF00E676).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.3)),
            ),
            child: Icon(icon, color: const Color(0xFF00E676), size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white,
                )),
                const SizedBox(height: 4),
                Text(description, style: const TextStyle(
                  fontSize: 12, color: Colors.white60, height: 1.4,
                )),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Parses showtime string into minutes since midnight for strict chronological ordering
  static int parseTimeToMinutes(String timeStr) {
    return parseShowtimeToMinutes(timeStr);
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.langCode;

    return Scaffold(
      backgroundColor: const Color(0xFF08090C),
      body: Stack(
        children: [
          // Background Artwork Poster
          Positioned.fill(
            child: Image.asset(
              'assets/doomsday_poster.png',
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
            ),
          ),
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.25),
                    Colors.black.withValues(alpha: 0.40),
                    const Color(0xFF06080C).withValues(alpha: 0.65),
                  ],
                ),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // ── Top Header Bar (Spacious Human-Centered Design) ──────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                  child: Column(
                    children: [
                      // Top Row: Title + Action Controls (Streamlined, No Overlap)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // App Branding with Logo and Title
                          Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: const Color(0xFF00E676), width: 1.2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF00E676).withValues(alpha: 0.35),
                                      blurRadius: 10,
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(9),
                                  child: Image.asset('assets/app_logo.png', fit: BoxFit.cover),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    AppStrings.get('app_title', lang),
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Container(
                                        width: 5,
                                        height: 5,
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Color(0xFF00E676),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'CHENNAI • 17 DEC 2026',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: const Color(0xFF00E676).withValues(alpha: 0.9),
                                          letterSpacing: 0.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),

                          // Right Actions Group (3 sleek, balanced controls)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Language Toggle Pill
                              InkWell(
                                onTap: widget.onToggleLang,
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF14171E),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: const Color(0xFF232733)),
                                  ),
                                  child: Text(
                                    lang == 'en' ? 'தமிழ்' : 'EN',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF00E676),
                                    ),
                                  ),
                                ),
                              ),

                              const SizedBox(width: 6),

                              // Music On / Off Button
                              InkWell(
                                onTap: _handleMusicToggle,
                                borderRadius: BorderRadius.circular(20),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: _alarmActive ? Colors.redAccent : const Color(0xFF14171E),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: _alarmActive ? Colors.redAccent : const Color(0xFF00E676).withValues(alpha: 0.35),
                                    ),
                                    boxShadow: _alarmActive
                                        ? [
                                            BoxShadow(
                                              color: Colors.redAccent.withValues(alpha: 0.5),
                                              blurRadius: 8,
                                              spreadRadius: 1,
                                            )
                                          ]
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        _alarmActive
                                            ? (_alertMode == 'vibrate_only' ? Icons.vibration : Icons.volume_off_rounded)
                                            : (_alertMode == 'vibrate_only' ? Icons.vibration : Icons.notifications_active_outlined),
                                        size: 13,
                                        color: _alarmActive ? Colors.white : const Color(0xFF00E676),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        _alarmActive
                                            ? (_alertMode == 'vibrate_only' ? 'STOP VIBE' : 'OFF MUSIC')
                                            : 'TEST',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                          color: _alarmActive ? Colors.white : const Color(0xFF00E676),
                                          letterSpacing: 0.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              const SizedBox(width: 6),

                              // Menu Button (Settings, Guide, Admin, Sign Out)
                              InkWell(
                                onTap: _showSettingsSheet,
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF14171E),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: const Color(0xFF232733)),
                                  ),
                                  child: const Icon(Icons.tune_rounded, size: 16, color: Colors.white70),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),

                      const SizedBox(height: 8),

                      // Sub-Bar: Live Badge & Platform Indicators
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF00E676).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.35), width: 0.8),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.radar, color: Color(0xFF00E676), size: 12),
                                SizedBox(width: 5),
                                Text(
                                  'RADAR ACTIVE • 30S SCAN',
                                  style: TextStyle(
                                    color: Color(0xFF00E676),
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              _buildMiniPlatformDot('District', const Color(0xFF3B82F6)),
                              const SizedBox(width: 10),
                              _buildMiniPlatformDot('BookMyShow', const Color(0xFFE53935)),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // ── Pulsing Alert Banner when Alarm is Active (Showing Opened Cinema) ──
                if (_alarmActive)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E0B0B).withValues(alpha: 0.90),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.redAccent, width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.redAccent.withValues(alpha: 0.35),
                            blurRadius: 14,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.notifications_active, color: Colors.redAccent, size: 18),
                              const SizedBox(width: 6),
                              const Text(
                                'TICKETS AVAILABLE NOW!',
                                style: TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const Spacer(),
                              InkWell(
                                onTap: _stopAlarm,
                                borderRadius: BorderRadius.circular(6),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.redAccent,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'STOP ALARM',
                                    style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _alertCinema ?? 'Casino Cinemas (Pure RGB Laser)',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Showtime: ${_alertShowtime ?? '11:00 PM'} • ${_alertFormat ?? 'ATMOS X RGB'}',
                            style: const TextStyle(
                              color: Color(0xFF00E676),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            height: 34,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF00E676),
                                foregroundColor: Colors.black,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              onPressed: () {
                                if (_alertBookingUrl != null && _alertBookingUrl!.isNotEmpty) {
                                  launchBookingUrl(_alertBookingUrl!);
                                }
                                _stopAlarm();
                              },
                              icon: const Icon(Icons.open_in_new, size: 14),
                              label: const Text(
                                'BOOK TICKETS NOW',
                                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // ── Search & Filter Row with High-Performance Glass ─────────
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                    decoration: InputDecoration(
                      hintText: AppStrings.get('search_hint', lang),
                      hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                      prefixIcon: const Icon(Icons.search, color: Color(0xFF00E676), size: 18),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, color: Colors.white54, size: 16),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: Colors.black.withValues(alpha: 0.50),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: const Color(0xFF00E676).withValues(alpha: 0.2)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFF00E676), width: 1.5),
                      ),
                    ),
                  ),
                ),

                // Filter Chips (Language & Platform)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    children: [
                      _buildFilterChip(AppStrings.get('all_languages', lang), _selectedLangFilter == 'all', () {
                        setState(() => _selectedLangFilter = 'all');
                      }),
                      const SizedBox(width: 8),
                      _buildFilterChip('Tamil', _selectedLangFilter == 'Tamil', () {
                        setState(() => _selectedLangFilter = 'Tamil');
                      }),
                      const SizedBox(width: 8),
                      _buildFilterChip('English', _selectedLangFilter == 'English', () {
                        setState(() => _selectedLangFilter = 'English');
                      }),
                      const SizedBox(width: 12),
                      Container(width: 1, height: 20, color: const Color(0xFF2A2E3A)),
                      const SizedBox(width: 12),
                      _buildFilterChip(AppStrings.get('all_platforms', lang), _selectedPlatform == 'all', () {
                        setState(() => _selectedPlatform = 'all');
                      }),
                      const SizedBox(width: 8),
                      _buildFilterChip('District', _selectedPlatform == 'district', () {
                        setState(() => _selectedPlatform = 'district');
                      }, dotColor: const Color(0xFF3B82F6)),
                      const SizedBox(width: 8),
                      _buildFilterChip('BookMyShow', _selectedPlatform == 'bookmyshow', () {
                        setState(() => _selectedPlatform = 'bookmyshow');
                      }, dotColor: const Color(0xFFE53935)),
                    ],
                  ),
                ),

                const SizedBox(height: 4),

                // ── Stream of Cinema Bookings from Firestore ────────────────
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance.collection('bookings').snapshots(),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Unable to reach live radar feed. Reconnecting automatically...',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.redAccent, fontSize: 13),
                            ),
                          ),
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(color: Color(0xFF00E676)),
                        );
                      }

                      final allDocs = snapshot.data!.docs;
                      if (allDocs.isEmpty) {
                        return Center(
                          child: Text(
                            AppStrings.get('no_shows', lang),
                            style: const TextStyle(color: Colors.white38),
                          ),
                        );
                      }

                      // Convert to list of show models
                      final List<Map<String, dynamic>> rawShows = [];
                      for (final doc in allDocs) {
                        final data = doc.data() as Map<String, dynamic>;
                        rawShows.add(data);
                      }

                      // Apply search and filters
                      final filtered = rawShows.where((s) {
                        final cinema = (s['cinema'] as String? ?? '').toLowerCase();
                        final langName = (s['language'] as String? ?? '').toLowerCase();
                        final plat = (s['platform'] as String? ?? '').toLowerCase();

                        if (_searchQuery.isNotEmpty && !cinema.contains(_searchQuery)) {
                          return false;
                        }
                        if (_selectedLangFilter != 'all') {
                          if (!langName.contains(_selectedLangFilter.toLowerCase())) return false;
                        }
                        if (_selectedPlatform != 'all') {
                          if (plat != _selectedPlatform.toLowerCase()) return false;
                        }
                        return true;
                      }).toList();

                      // Group shows by Cinema
                      final Map<String, List<Map<String, dynamic>>> cinemaGroups = {};
                      for (final s in filtered) {
                        final cinemaName = s['cinema'] as String? ?? 'Unknown Cinema';
                        cinemaGroups.putIfAbsent(cinemaName, () => []).add(s);
                      }

                      // Compute FDFS: morning shows (04:00 AM - 11:59 AM) filtered by active language/platform
                      final fdfsShows = rawShows.where((s) {
                        final time = s['showtime'] as String? ?? '';
                        final mins = parseTimeToMinutes(time);
                        if (mins < 240 || mins >= 720) return false;
                        final langName = (s['language'] as String? ?? '').toLowerCase();
                        final plat = (s['platform'] as String? ?? '').toLowerCase();
                        if (_selectedLangFilter != 'all' &&
                            !langName.contains(_selectedLangFilter.toLowerCase())) {
                          return false;
                        }
                        if (_selectedPlatform != 'all' &&
                            plat != _selectedPlatform.toLowerCase()) {
                          return false;
                        }
                        return true;
                      }).toList();

                      // Sort chronologically (06:00 AM < 06:10 AM < 06:30 AM < 09:35 AM)
                      fdfsShows.sort((a, b) {
                        final mA = parseTimeToMinutes(a['showtime'] as String? ?? '');
                        final mB = parseTimeToMinutes(b['showtime'] as String? ?? '');
                        return mA.compareTo(mB);
                      });

                      // Sort all raw shows by detected_at descending for Recently Opened Section
                      final recentlyOpenedShows = List<Map<String, dynamic>>.from(rawShows);
                      recentlyOpenedShows.sort((a, b) {
                        final dtA = a['detected_at'] as String? ?? '';
                        final dtB = b['detected_at'] as String? ?? '';
                        return dtB.compareTo(dtA);
                      });

                      // Sort cinema groups: favorite cinemas first, then alphabetical
                      final cinemaNames = cinemaGroups.keys.toList();
                      cinemaNames.sort((a, b) {
                        final aFav = _favoriteCinemas.contains(a);
                        final bFav = _favoriteCinemas.contains(b);
                        if (aFav && !bFav) return -1;
                        if (!aFav && bFav) return 1;
                        return a.compareTo(b);
                      });

                      final hasRecent = recentlyOpenedShows.isNotEmpty;
                      final headerOffset = hasRecent ? 2 : 1;
                      final lastIndex = headerOffset + (cinemaNames.isEmpty ? 1 : cinemaNames.length);

                      return ListView.builder(
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 80),
                        itemCount: lastIndex + 1,
                        itemBuilder: (context, index) {
                          // Item 0: Recently Opened With Exact Detection Time
                          if (hasRecent && index == 0) {
                            return _buildRecentlyOpenedSection(recentlyOpenedShows, lang);
                          }

                          // Item 1: FDFS Top Highlight Card
                          if (index == (hasRecent ? 1 : 0)) {
                            return _buildFDFSHeader(fdfsShows, lang);
                          }

                          // Last Item: Built by Harsh Limkar Footer
                          if (index == lastIndex) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 24, bottom: 40),
                              child: Center(
                                child: InkWell(
                                  onTap: () async {
                                    final uri = Uri.parse('https://www.linkedin.com/in/harsh-limkar/');
                                    if (await canLaunchUrl(uri)) {
                                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: const [
                                        Icon(Icons.link, size: 16, color: Color(0xFF00E676)),
                                        SizedBox(width: 8),
                                        Text(
                                          'Built by Harsh Limkar',
                                          style: TextStyle(
                                            color: Color(0xFF00E676),
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: 0.3,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }

                          if (cinemaNames.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.all(32),
                              child: Center(
                                child: Text(
                                  AppStrings.get('no_shows', lang),
                                  style: const TextStyle(color: Colors.white38),
                                ),
                              ),
                            );
                          }

                          final cinemaName = cinemaNames[index - headerOffset];
                          final shows = cinemaGroups[cinemaName]!;
                          return CinemaCard(
                            cinemaName: cinemaName,
                            shows: shows,
                            langCode: lang,
                            isFavorite: _favoriteCinemas.contains(cinemaName),
                            onToggleFavorite: () => _toggleFavorite(cinemaName),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          // ── STOP ALARM Floating Bar ───────────────────────────────────────
          if (_alarmActive)
            Positioned(
              left: 16,
              right: 16,
              bottom: 24,
              child: GlassContainer(
                borderRadius: 18,
                blur: 16,
                opacity: 0.88,
                tintColor: const Color(0xFF00E676),
                borderColor: Colors.white.withValues(alpha: 0.4),
                borderWidth: 1.5,
                padding: EdgeInsets.zero,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _stopAlarm,
                    borderRadius: BorderRadius.circular(18),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _alertMode == 'vibrate_only' ? Icons.vibration : Icons.music_off_rounded,
                            color: Colors.black,
                            size: 26,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _alertCinema != null
                                  ? 'STOP ALARM: $_alertCinema'
                                  : (_alertMode == 'vibrate_only' ? 'STOP VIBRATION' : 'TURN OFF MUSIC'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.black,
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // ── Onboarding Overlay for New Users ─────────────────────────────
          if (_showOnboarding)
            Positioned.fill(
              child: _buildOnboardingOverlay(),
            ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, bool isSelected, VoidCallback onTap, {Color? dotColor}) {
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF00E676).withValues(alpha: 0.20)
              : Colors.black.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? const Color(0xFF00E676) : Colors.white.withValues(alpha: 0.12),
            width: isSelected ? 1.4 : 0.8,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF00E676).withValues(alpha: 0.25),
                    blurRadius: 8,
                  )
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dotColor != null) ...[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                color: isSelected ? const Color(0xFF00E676) : Colors.white70,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String formatDetectedTime(String? iso) {
    if (iso == null || iso.isEmpty) return 'Just now';
    try {
      final dt = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);

      final hour = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
      final minute = dt.minute.toString().padLeft(2, '0');
      final period = dt.hour >= 12 ? 'PM' : 'AM';
      final timeStr = '$hour:$minute $period';

      if (diff.inMinutes < 2) {
        return 'Just now ($timeStr)';
      } else if (diff.inMinutes < 60) {
        return '${diff.inMinutes}m ago ($timeStr)';
      } else if (diff.inHours < 24 && dt.day == now.day) {
        return 'Today $timeStr';
      } else {
        return timeStr;
      }
    } catch (_) {
      return 'Recently';
    }
  }

  Widget _buildRecentlyOpenedSection(List<Map<String, dynamic>> recentShows, String lang) {
    if (recentShows.isEmpty) return const SizedBox.shrink();

    return GlassContainer(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      borderRadius: 18,
      blur: 16,
      opacity: 0.45,
      tintColor: const Color(0xFF140808),
      borderColor: Colors.redAccent.withValues(alpha: 0.45),
      borderWidth: 1.2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.fiber_new_rounded, color: Colors.redAccent, size: 16),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  lang == 'ta' ? 'சமீபத்தில் திறக்கப்பட்டவை' : 'RECENTLY OPENED TICKETS',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: Colors.redAccent,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.redAccent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(Icons.radar_rounded, size: 10, color: Colors.white),
                    SizedBox(width: 4),
                    Text(
                      'NEW DROPS',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            lang == 'ta'
                ? 'ரேடார் மூலம் கண்டறியப்பட்ட புதிய திரையரங்குகள் மற்றும் நேரங்கள்'
                : 'Latest theatres and showtimes detected by Doomsday Radar',
            style: const TextStyle(fontSize: 11, color: Colors.white60),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: recentShows.take(8).map((s) {
                final time = s['showtime'] as String? ?? '—';
                final cinema = s['cinema'] as String? ?? '';
                final shortCinema = cinema.split(',').first;
                final langName = s['language'] as String? ?? '';
                final fmt = s['format'] as String? ?? '';
                final plat = s['platform'] as String? ?? '';
                final detectedAt = s['detected_at'] as String? ?? '';
                final timeBadge = formatDetectedTime(detectedAt);

                return InkWell(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    showBookingDetailModal(context, s, cinema);
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: 184,
                    margin: const EdgeInsets.only(right: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.redAccent.withValues(alpha: 0.35), width: 1.1),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.redAccent.withValues(alpha: 0.15),
                          blurRadius: 8,
                        )
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Opened Time Badge
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF00E676).withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.4), width: 0.8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.access_time_filled_rounded, size: 10, color: Color(0xFF00E676)),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  timeBadge,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF00E676),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Showtime & Platform Pill
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              time,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(
                                color: plat == 'district' ? const Color(0xFF3B82F6) : const Color(0xFFEF4444),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                plat == 'district' ? 'DISTRICT' : 'BMS',
                                style: const TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),

                        // Cinema Name
                        Text(
                          shortCinema,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 3),

                        // Format & Language
                        Text(
                          '$langName • $fmt',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white60,
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Action button
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF00E676).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.4)),
                          ),
                          child: const Center(
                            child: Text(
                              'BOOK NOW ↗',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF00E676),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFDFSHeader(List<Map<String, dynamic>> fdfsShows, String lang) {
    return GlassContainer(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      borderRadius: 18,
      blur: 16,
      opacity: 0.42,
      tintColor: const Color(0xFF071410),
      borderColor: const Color(0xFF00E676).withValues(alpha: 0.45),
      borderWidth: 1.2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: const Color(0xFF00E676).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.flash_on_rounded, color: Color(0xFF00E676), size: 16),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppStrings.get('fdfs_title', lang),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF00E676),
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFB300),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  '17 DEC 2026',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.black),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            AppStrings.get('fdfs_subtitle', lang),
            style: const TextStyle(fontSize: 11, color: Colors.white60),
          ),
          const SizedBox(height: 12),

          // Horizontal scroll of strictly earliest morning FDFS shows
          if (fdfsShows.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: fdfsShows.take(8).map((s) {
                  final time = s['showtime'] as String? ?? '—';
                  final cinema = s['cinema'] as String? ?? '';
                  final shortCinema = cinema.split(',').first;
                  final langName = s['language'] as String? ?? '';
                  final fmt = s['format'] as String? ?? '';
                  final plat = s['platform'] as String? ?? '';

                  return InkWell(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      showBookingDetailModal(context, s, cinema);
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 176,
                      margin: const EdgeInsets.only(right: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.35), width: 1.1),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.wb_sunny_rounded, color: Color(0xFFFFB300), size: 13),
                              const SizedBox(width: 4),
                              Text(
                                time,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF00E676),
                                ),
                              ),
                              const Spacer(),
                              _buildPlatformBadge(plat, 11, compact: true),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            shortCinema,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '$langName • $fmt',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF00E676).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'BOOK NOW ↗',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF00E676),
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Top-Level Booking Modal Sheet ──────────────────────────────────────────

void showBookingDetailModal(BuildContext context, Map<String, dynamic> show, String cinemaName) {
  final showtime = show['showtime'] as String? ?? '';
  final lang = show['language'] as String? ?? '';
  final fmt = show['format'] as String? ?? '';
  final plat = show['platform'] as String? ?? '';
  final bookingUrl = show['booking_url'] as String? ?? '';
  final isDistrict = plat.toLowerCase().contains('district');
  final brandColor = isDistrict ? const Color(0xFF3B82F6) : const Color(0xFFE53935);
  final brandName = isDistrict ? 'DISTRICT' : 'BOOKMYSHOW';

  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF10131A),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00E676).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.4)),
                  ),
                  child: const Text(
                    'AVENGERS: DOOMSDAY',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF00E676),
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                const Spacer(),
                _buildPlatformBadge(plat, 14),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              cinemaName,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Text(
                    showtime,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF00E676),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$lang • $fmt',
                  style: const TextStyle(fontSize: 13, color: Colors.white70, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Opens ticket booking directly in your installed app or browser.',
              style: TextStyle(fontSize: 12, color: Colors.white54),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: brandColor,
                  foregroundColor: Colors.white,
                  elevation: 4,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () {
                  HapticFeedback.heavyImpact();
                  if (bookingUrl.isNotEmpty) {
                    launchBookingUrl(bookingUrl);
                  }
                  Navigator.pop(ctx);
                },
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: Text(
                  'OPEN IN $brandName',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, letterSpacing: 0.5),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

// ── 3. Cinema Card (Grouped Shows with Marvel Tactical Ticket Styling) ──────

class CinemaCard extends StatelessWidget {
  final String cinemaName;
  final List<Map<String, dynamic>> shows;
  final String langCode;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;

  const CinemaCard({
    super.key,
    required this.cinemaName,
    required this.shows,
    required this.langCode,
    required this.isFavorite,
    required this.onToggleFavorite,
  });

  @override
  Widget build(BuildContext context) {
    // Sort shows strictly chronologically ascending (06:00 AM < 09:00 AM < 01:00 PM < 04:30 PM)
    final sortedShows = List<Map<String, dynamic>>.from(shows);
    sortedShows.sort((a, b) {
      final tA = _MainCinemaScreenState.parseTimeToMinutes(a['showtime'] as String? ?? '');
      final tB = _MainCinemaScreenState.parseTimeToMinutes(b['showtime'] as String? ?? '');
      return tA.compareTo(tB);
    });

    final firstShow = sortedShows.first;
    final platform = firstShow['platform'] as String? ?? 'district';

    // Parse clean primary cinema name and technical details
    final String cleanCinema;
    final String cleanDetails;
    if (cinemaName.contains('(')) {
      final parts = cinemaName.split('(');
      cleanCinema = parts[0].trim();
      cleanDetails = parts[1].replaceAll(')', '').trim();
    } else if (cinemaName.contains(',')) {
      final parts = cinemaName.split(',');
      cleanCinema = parts[0].trim();
      cleanDetails = parts.sublist(1).join(', ').trim();
    } else {
      cleanCinema = cinemaName;
      cleanDetails = 'Chennai • ${AppStrings.get('non_cancellable', langCode)}';
    }

    return GlassContainer(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      borderRadius: 18,
      blur: 16,
      opacity: 0.40,
      tintColor: const Color(0xFF0C1018),
      borderColor: isFavorite
          ? const Color(0xFF00E676).withValues(alpha: 0.6)
          : Colors.white.withValues(alpha: 0.12),
      borderWidth: isFavorite ? 1.4 : 1.0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cinema Header Row: Logo Avatar + Clean Name & Details + Favorite Button
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Theater Brand Avatar (Glass Squircle)
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: Colors.black.withValues(alpha: 0.45),
                  border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.3)),
                ),
                child: Center(
                  child: Text(
                    _getInitial(cinemaName),
                    style: const TextStyle(
                      color: Color(0xFF00E676),
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 12),

              // Title & Technical Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cleanCinema,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        _buildPlatformBadge(platform, 13),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            cleanDetails,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: Colors.white54),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Favorite toggle button
              IconButton(
                onPressed: onToggleFavorite,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  isFavorite ? Icons.favorite : Icons.favorite_border,
                  color: isFavorite ? const Color(0xFF00E676) : Colors.white30,
                  size: 20,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // ── Horizontal Scroll of Showtime Buttons Styled as Ticket Tokens ──
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: sortedShows.map((s) => Padding(
                padding: const EdgeInsets.only(right: 10),
                child: _buildShowtimePill(context, s),
              )).toList(),
            ),
          ),
        ],
      ),
    );
  }

  String _getInitial(String name) {
    if (name.contains('EGA')) return 'EGA';
    if (name.contains('Casino')) return 'CAS';
    if (name.contains('PVR')) return 'PVR';
    if (name.contains('Cinepolis')) return 'CIN';
    if (name.contains('Seven')) return '7S';
    return name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'M';
  }

  Widget _buildShowtimePill(BuildContext context, Map<String, dynamic> show) {
    final showtime = show['showtime'] as String? ?? '—';
    final lang = show['language'] as String? ?? '';
    final fmt = show['format'] as String? ?? '';
    final avail = show['available_seats'] as int? ?? 0;
    final isAvailable = avail > 0 || (show['status'] == 'available');

    final mins = _MainCinemaScreenState.parseTimeToMinutes(showtime);
    final isMorning = mins < 720;

    final color = isAvailable ? const Color(0xFF00E676) : Colors.white38;
    final borderColor = isAvailable ? const Color(0xFF00E676).withValues(alpha: 0.45) : Colors.white.withValues(alpha: 0.15);

    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        final bookingUrl = show['booking_url'] as String? ?? '';
        if (bookingUrl.isNotEmpty) {
          launchBookingUrl(bookingUrl);
        }
        showBookingDetailModal(context, show, cinemaName);
      },
      borderRadius: BorderRadius.circular(12),
      child: Column(
        children: [
          // Translucent Glass Pill Box
          Container(
            constraints: const BoxConstraints(minWidth: 88),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.42),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor, width: 1.2),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      showtime,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                    if (isMorning) ...[
                      const SizedBox(width: 3),
                      const Icon(Icons.wb_sunny_outlined, size: 10, color: Color(0xFFFFB300)),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  _extractAudiCode(cinemaName, fmt),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 9,
                    color: Colors.white70,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          // Subtitle line below pill
          Text(
            avail > 0 && avail <= 30
                ? '$avail left'
                : (fmt.isNotEmpty ? '$lang • $fmt' : lang),
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: avail > 0 && avail <= 30 ? const Color(0xFFFFB300) : Colors.white38,
            ),
          ),
        ],
      ),
    );
  }

  String _extractAudiCode(String cinema, String fmt) {
    if (cinema.contains('Casino')) return 'ATMOS X RGB';
    if (cinema.contains('EGA')) return 'EGA';
    if (cinema.contains('PVR')) return 'PVR AUDI';
    return fmt.isNotEmpty ? fmt.toUpperCase() : 'STANDARD';
  }
}

Widget _buildPlatformBadge(String platform, double size, {bool compact = false}) {
  final isDistrict = platform.toLowerCase().contains('district');
  final asset = isDistrict ? 'assets/district_logo.png' : 'assets/bms_logo.png';
  final label = compact ? (isDistrict ? 'DISTRICT' : 'BMS') : (isDistrict ? 'DISTRICT' : 'BOOKMYSHOW');
  final color = isDistrict ? const Color(0xFF3B82F6) : const Color(0xFFE53935);

  return Container(
    padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 5, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(4),
      border: Border.all(color: color.withValues(alpha: 0.4), width: 0.6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: Image.asset(asset, width: size, height: size, fit: BoxFit.contain),
        ),
        const SizedBox(width: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            color: color,
            letterSpacing: 0.3,
          ),
        ),
      ],
    ),
  );
}

Widget _buildMiniPlatformDot(String name, Color color) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      ),
      const SizedBox(width: 4),
      Text(
        name,
        style: const TextStyle(fontSize: 10, color: Colors.white54, fontWeight: FontWeight.w600),
      ),
    ],
  );
}

// ── 4. Admin Dashboard Screen ───────────────────────────────────────────────

class AdminDashboardScreen extends StatelessWidget {
  final String langCode;
  const AdminDashboardScreen({super.key, required this.langCode});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF08090C),
      appBar: AppBar(
        backgroundColor: const Color(0xFF12141A),
        title: Text(
          AppStrings.get('admin_panel', langCode),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 14),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF00E676).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFF00E676), width: 0.8),
            ),
            child: const Row(
              children: [
                Icon(Icons.shield, color: Color(0xFF00E676), size: 14),
                SizedBox(width: 4),
                Text(
                  'AUTHORIZED ADMIN',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF00E676)),
                ),
              ],
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Stats Row
            Row(
              children: [
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance.collection('users').snapshots(),
                    builder: (context, snap) {
                      final count = snap.hasData ? snap.data!.docs.length : 0;
                      return _buildStatCard('Registered Users', '$count', Icons.people_outline);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance.collection('bookings').snapshots(),
                    builder: (context, snap) {
                      final count = snap.hasData ? snap.data!.docs.length : 0;
                      return _buildStatCard('Live Shows Tracked', '$count', Icons.movie_outlined);
                    },
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Registered Users Section
            const Text(
              'Registered User Database',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white),
            ),
            const SizedBox(height: 4),
            const Text(
              'Real-time profiles synchronized across devices',
              style: TextStyle(fontSize: 12, color: Colors.white54),
            ),
            const SizedBox(height: 12),

            StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('users').snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Failed to load registered users.',
                      style: TextStyle(color: Colors.redAccent),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: CircularProgressIndicator(color: Color(0xFF00E676)),
                    ),
                  );
                }

                final users = snapshot.data!.docs;
                if (users.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF12141A),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Center(
                      child: Text('No registered users yet', style: TextStyle(color: Colors.white38)),
                    ),
                  );
                }

                return ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: users.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final data = users[index].data() as Map<String, dynamic>;
                    final name = data['name'] as String? ?? '—';
                    final phone = data['phone'] as String? ?? '—';
                    final role = data['role'] as String? ?? 'user';
                    final isAdminUser = role == 'admin' || AuthService.isAdminPhone(phone);

                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF14171E),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isAdminUser ? const Color(0xFF00E676).withValues(alpha: 0.4) : const Color(0xFF222631),
                        ),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: isAdminUser
                                ? const Color(0xFF00E676).withValues(alpha: 0.2)
                                : const Color(0xFF222631),
                            foregroundColor: isAdminUser ? const Color(0xFF00E676) : Colors.white70,
                            radius: 18,
                            child: Icon(isAdminUser ? Icons.shield : Icons.person, size: 18),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      name,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                    if (isAdminUser) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF00E676),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: const Text(
                                          'ADMIN',
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.black,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '+91 $phone',
                                  style: const TextStyle(fontSize: 12, color: Colors.white54),
                                ),
                              ],
                            ),
                          ),

                          // Delete user button (disabled for primary admin)
                          if (!isAdminUser)
                            IconButton(
                              icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                              onPressed: () async {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    backgroundColor: const Color(0xFF14171E),
                                    title: const Text('Delete User', style: TextStyle(color: Colors.white)),
                                    content: Text('Remove $name ($phone) from database?',
                                        style: const TextStyle(color: Colors.white70)),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(ctx, false),
                                        child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
                                      ),
                                      FilledButton(
                                        style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
                                        onPressed: () => Navigator.pop(ctx, true),
                                        child: const Text('Delete'),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  await AuthService.deleteUser(phone);
                                }
                              },
                            ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(String title, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF12141A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF222631)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: const Color(0xFF00E676), size: 22),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            style: const TextStyle(fontSize: 11, color: Colors.white54),
          ),
        ],
      ),
    );
  }
}
