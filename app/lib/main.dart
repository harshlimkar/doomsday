import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'firebase_options.dart';
import 'localization.dart';
import 'auth_service.dart';

// ── Native MethodChannel to Kotlin alarm ─────────────────────────────────────
const _alarmChannel = MethodChannel('com.doomsdaywatch/alarm');

// ── FCM Background Handler (top-level) ────────────────────────────────────────
@pragma('vm:entry-point')
Future<void> _fcmBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (message.notification != null || message.data.isNotEmpty) {
    try {
      await _alarmChannel.invokeMethod('start');
    } catch (_) {}
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  FirebaseMessaging.onBackgroundMessage(_fcmBackgroundHandler);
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
        scaffoldBackgroundColor: const Color(0xFF090A0C),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00E676),      // Bright green accent
          surface: Color(0xFF131519),      // Deep card dark
          onPrimary: Colors.black,
        ),
        cardColor: const Color(0xFF15171C),
        dividerColor: const Color(0xFF22262E),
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
    await AuthService.clearUser();
    setState(() {
      _currentUser = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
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

// ── 1. Login / Registration Screen ──────────────────────────────────────────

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
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _phoneCtrl.addListener(() {
      final text = _phoneCtrl.text.trim();
      final isAdmin = text == AuthService.adminPhone;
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
    if (phone.length < 10) {
      setState(() => _errorMsg = 'Please enter a valid 10-digit mobile number');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMsg = null;
    });

    String role = 'user';
    if (_isAdminPhone) {
      final pass = _adminPassCtrl.text;
      final ok = await AuthService.verifyAdminCredentials(pass);
      if (!ok) {
        setState(() {
          _isSubmitting = false;
          _errorMsg = 'Incorrect admin security password';
        });
        return;
      }
      role = 'admin';
    }

    try {
      await AuthService.registerUserInFirestore(name, phone, role);
      await AuthService.saveUserLocally(name, phone, role);

      if (mounted) {
        widget.onLoginSuccess({'name': name, 'phone': phone, 'role': role});
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _errorMsg = 'Registration failed. Check network connection.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.langCode;
    return Scaffold(
      body: Stack(
        children: [
          // Background poster with dark vignette
          Positioned.fill(
            child: Image.asset(
              'assets/doomsday_poster.png',
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
            ),
          ),
          Positioned.fill(
            child: Container(
              color: Colors.black.withValues(alpha: 0.85),
            ),
          ),

          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Language Toggle
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF00E676),
                          backgroundColor: const Color(0xFF14161A),
                        ),
                        onPressed: widget.onToggleLang,
                        icon: const Icon(Icons.language, size: 16),
                        label: Text(lang == 'en' ? 'தமிழ்' : 'English',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),

                  const SizedBox(height: 30),

                  // App Emblem
                  Center(
                    child: Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: const Color(0xFF131519),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFF00E676), width: 1.5),
                      ),
                      child: const Icon(Icons.notifications_active,
                          color: Color(0xFF00E676), size: 42),
                    ),
                  ),
                  const SizedBox(height: 18),

                  Text(
                    AppStrings.get('login_title', lang),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    AppStrings.get('login_tagline', lang),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFF00E676),
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  const SizedBox(height: 36),

                  // Form Card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF14161A),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF23262D)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.get('name_label', lang),
                          style: const TextStyle(fontSize: 13, color: Colors.white70, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _nameCtrl,
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.person_outline, color: Color(0xFF00E676), size: 20),
                            hintText: 'Name',
                            hintStyle: const TextStyle(color: Colors.white30),
                            filled: true,
                            fillColor: const Color(0xFF0B0C0E),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: Color(0xFF2A2E38)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: Color(0xFF00E676)),
                            ),
                          ),
                        ),

                        const SizedBox(height: 18),

                        Text(
                          AppStrings.get('phone_label', lang),
                          style: const TextStyle(fontSize: 13, color: Colors.white70, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.phone_android, color: Color(0xFF00E676), size: 20),
                            hintText: '9xxxxxxxx0',
                            hintStyle: const TextStyle(color: Colors.white30),
                            filled: true,
                            fillColor: const Color(0xFF0B0C0E),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: Color(0xFF2A2E38)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: Color(0xFF00E676)),
                            ),
                          ),
                        ),

                        // If admin phone is detected, ask for admin pass
                        if (_isAdminPhone) ...[
                          const SizedBox(height: 18),
                          Text(
                            AppStrings.get('admin_pass_label', lang),
                            style: const TextStyle(fontSize: 13, color: Color(0xFF00E676), fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _adminPassCtrl,
                            obscureText: true,
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.lock_outline, color: Color(0xFF00E676), size: 20),
                              hintText: 'Enter admin security password',
                              hintStyle: const TextStyle(color: Colors.white30),
                              filled: true,
                              fillColor: const Color(0xFF0B0C0E),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(color: Color(0xFF00E676)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(color: Color(0xFF00E676), width: 1.5),
                              ),
                            ),
                          ),
                        ],

                        if (_errorMsg != null) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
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
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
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
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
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

class _MainCinemaScreenState extends State<MainCinemaScreen> {
  bool _alarmActive = false;
  String _searchQuery = '';
  String _selectedLangFilter = 'all';    // 'all' | 'Tamil' | 'English'
  String _selectedPlatform = 'all';      // 'all' | 'district' | 'bookmyshow'

  StreamSubscription? _fcmSub;

  @override
  void initState() {
    super.initState();
    _setupFCM();
  }

  Future<void> _setupFCM() async {
    final fcm = FirebaseMessaging.instance;
    await fcm.requestPermission();
    await fcm.subscribeToTopic('doomsday_watch');

    _fcmSub = FirebaseMessaging.onMessage.listen((msg) {
      if (msg.notification != null) {
        _startAlarm();
      }
    });
  }

  Future<void> _startAlarm() async {
    await _alarmChannel.invokeMethod('start');
    if (mounted) setState(() => _alarmActive = true);
  }

  Future<void> _stopAlarm() async {
    await _alarmChannel.invokeMethod('stop');
    if (mounted) setState(() => _alarmActive = false);
  }

  @override
  void dispose() {
    _fcmSub?.cancel();
    super.dispose();
  }

  void _openAdminPanel() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminDashboardScreen(langCode: widget.langCode),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.langCode;
    final isAdmin = widget.user['role'] == 'admin';

    return Scaffold(
      body: Stack(
        children: [
          // ── Background Poster ──────────────────────────────────────────────
          Positioned.fill(
            child: Image.asset(
              'assets/doomsday_poster.png',
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0xFF090A0C).withValues(alpha: 0.65),
                    const Color(0xFF090A0C).withValues(alpha: 0.88),
                    const Color(0xFF090A0C).withValues(alpha: 0.98),
                  ],
                ),
              ),
            ),
          ),

          // ── Main Scrollable Body ───────────────────────────────────────────
          SafeArea(
            child: Column(
              children: [
                // ── Top Header Bar ──────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      // Logo & Titles
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  AppStrings.get('app_title', lang),
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF00E676).withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: const Color(0xFF00E676), width: 0.8),
                                  ),
                                  child: const Text(
                                    '17 DEC',
                                    style: TextStyle(
                                      color: Color(0xFF00E676),
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                const Icon(Icons.location_on, size: 12, color: Color(0xFF00E676)),
                                const SizedBox(width: 3),
                                Text(
                                  AppStrings.get('subtitle', lang),
                                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      // Admin Dashboard Button (if admin)
                      if (isAdmin)
                        IconButton.filledTonal(
                          tooltip: AppStrings.get('admin_panel', lang),
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xFF00E676).withValues(alpha: 0.18),
                            foregroundColor: const Color(0xFF00E676),
                          ),
                          onPressed: _openAdminPanel,
                          icon: const Icon(Icons.admin_panel_settings, size: 20),
                        ),

                      const SizedBox(width: 6),

                      // Language Toggle
                      InkWell(
                        onTap: widget.onToggleLang,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF16181D),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF272A32)),
                          ),
                          child: Text(
                            lang == 'en' ? 'தமிழ்' : 'EN',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF00E676),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(width: 6),

                      // Test Alarm button
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF16181D),
                          foregroundColor: const Color(0xFF00E676),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          side: const BorderSide(color: Color(0xFF272A32)),
                        ),
                        onPressed: _startAlarm,
                        icon: const Icon(Icons.notifications_active, size: 15),
                        label: Text(
                          AppStrings.get('test_alarm', lang),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Search & Filter Row ─────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: TextField(
                    onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: AppStrings.get('search_hint', lang),
                      hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                      prefixIcon: const Icon(Icons.search, color: Color(0xFF00E676), size: 18),
                      filled: true,
                      fillColor: const Color(0xFF121418),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFF22262E)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFF22262E)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFF00E676)),
                      ),
                    ),
                  ),
                ),

                // Filter Chips (Language & Platform)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    children: [
                      _buildFilterChip('All Languages', _selectedLangFilter == 'all', () {
                        setState(() => _selectedLangFilter = 'all');
                      }),
                      const SizedBox(width: 6),
                      _buildFilterChip('Tamil', _selectedLangFilter == 'Tamil', () {
                        setState(() => _selectedLangFilter = 'Tamil');
                      }),
                      const SizedBox(width: 6),
                      _buildFilterChip('English', _selectedLangFilter == 'English', () {
                        setState(() => _selectedLangFilter = 'English');
                      }),
                      const SizedBox(width: 14),
                      Container(width: 1, height: 18, color: const Color(0xFF2B303A)),
                      const SizedBox(width: 14),
                      _buildFilterChip('All Platforms', _selectedPlatform == 'all', () {
                        setState(() => _selectedPlatform = 'all');
                      }),
                      const SizedBox(width: 6),
                      _buildFilterChip('District', _selectedPlatform == 'district', () {
                        setState(() => _selectedPlatform = 'district');
                      }),
                      const SizedBox(width: 6),
                      _buildFilterChip('BookMyShow', _selectedPlatform == 'bookmyshow', () {
                        setState(() => _selectedPlatform = 'bookmyshow');
                      }),
                    ],
                  ),
                ),

                const SizedBox(height: 4),

                // ── Stream of Cinema Bookings from Firestore ────────────────
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance.collection('bookings').snapshots(),
                    builder: (context, snapshot) {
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

                      // Compute FDFS (Earliest available shows)
                      final fdfsShows = rawShows.where((s) {
                        final time = s['showtime'] as String? ?? '';
                        return time.contains('AM') || time.contains('06:') || time.contains('07:') || time.contains('08:') || time.contains('09:');
                      }).toList();
                      fdfsShows.sort((a, b) => (a['showtime'] as String? ?? '').compareTo(b['showtime'] as String? ?? ''));

                      final cinemaNames = cinemaGroups.keys.toList();

                      return ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 80),
                        itemCount: 1 + (cinemaNames.isEmpty ? 1 : cinemaNames.length),
                        itemBuilder: (context, index) {
                          // Item 0: FDFS Top Highlight Card
                          if (index == 0) {
                            return _buildFDFSHeader(fdfsShows, lang);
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

                          final cinemaName = cinemaNames[index - 1];
                          final shows = cinemaGroups[cinemaName]!;
                          return CinemaCard(
                            cinemaName: cinemaName,
                            shows: shows,
                            langCode: lang,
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
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF00E676),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF00E676).withValues(alpha: 0.4),
                      blurRadius: 16,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _stopAlarm,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.stop_circle, color: Colors.black, size: 28),
                          const SizedBox(width: 10),
                          Text(
                            AppStrings.get('stop_alarm', lang),
                            style: const TextStyle(
                              color: Colors.black,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, bool isSelected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF00E676) : const Color(0xFF131519),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? const Color(0xFF00E676) : const Color(0xFF262A33),
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? Colors.black : Colors.white70,
          ),
        ),
      ),
    );
  }

  Widget _buildFDFSHeader(List<Map<String, dynamic>> fdfsShows, String lang) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF121418),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.6), width: 1.2),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF00E676).withValues(alpha: 0.12),
            const Color(0xFF121418),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.stars, color: Color(0xFF00E676), size: 18),
              const SizedBox(width: 6),
              Text(
                AppStrings.get('fdfs_title', lang),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF00E676),
                  letterSpacing: 0.6,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF00E676),
                  borderRadius: BorderRadius.circular(4),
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
          const SizedBox(height: 10),

          // Horizontal scroll of earliest FDFS shows
          if (fdfsShows.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: fdfsShows.take(8).map((s) {
                  final time = s['showtime'] as String? ?? '—';
                  final cinema = s['cinema'] as String? ?? '';
                  final shortCinema = cinema.split(',').first;
                  final langName = s['language'] as String? ?? '';
                  final fmt = s['format'] as String? ?? '';
                  final plat = s['platform'] as String? ?? '';

                  return Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF191C22),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              time,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF00E676),
                              ),
                            ),
                            const SizedBox(width: 6),
                            _buildPlatformBadge(plat, 12),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          shortCinema,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white),
                        ),
                        Text(
                          '$langName • $fmt',
                          style: const TextStyle(fontSize: 10, color: Colors.white54),
                        ),
                      ],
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

// ── 3. Cinema Card (Grouped Shows matching user reference screenshot) ──────

class CinemaCard extends StatelessWidget {
  final String cinemaName;
  final List<Map<String, dynamic>> shows;
  final String langCode;

  const CinemaCard({
    super.key,
    required this.cinemaName,
    required this.shows,
    required this.langCode,
  });

  @override
  Widget build(BuildContext context) {
    // Determine platform (District or BookMyShow)
    final firstShow = shows.first;
    final platform = firstShow['platform'] as String? ?? 'district';
    final areaPart = cinemaName.contains(',') ? cinemaName.split(',').sublist(1).join(',').trim() : 'Chennai';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF131519),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF23262E)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cinema Header Row: Logo Avatar + Name & Location + Heart
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Theater Brand Avatar (Circular)
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1F222A),
                  border: Border.all(color: const Color(0xFF2E333F)),
                ),
                child: Center(
                  child: Text(
                    _getInitial(cinemaName),
                    style: const TextStyle(
                      color: Color(0xFF00E676),
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 12),

              // Title & Area
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cinemaName,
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
                        _buildPlatformBadge(platform, 14),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '$areaPart • ${AppStrings.get('non_cancellable', langCode)}',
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

              const Icon(Icons.favorite_border, color: Colors.white30, size: 18),
            ],
          ),

          const SizedBox(height: 12),

          // ── Horizontal wrap of rounded Showtime Buttons (Pills) ─────────────
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: shows.map((s) => _buildShowtimePill(context, s)).toList(),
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

    final color = isAvailable ? const Color(0xFF00E676) : Colors.white38;
    final borderColor = isAvailable ? const Color(0xFF00E676).withValues(alpha: 0.5) : const Color(0xFF282C35);

    return InkWell(
      onTap: () {
        // Tapping opens booking URL or feedback
        final bookingUrl = show['booking_url'] as String? ?? '';
        Clipboard.setData(ClipboardData(text: bookingUrl));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF14161A),
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Color(0xFF00E676), size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Booking link copied: $showtime ($lang)',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ],
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 105,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFF17191F),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor, width: 1),
        ),
        child: Column(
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
            const SizedBox(height: 2),
            Text(
              '$lang • $fmt',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 9, color: Colors.white54, fontWeight: FontWeight.w500),
            ),
            if (avail > 0) ...[
              const SizedBox(height: 2),
              Text(
                '$avail left',
                style: const TextStyle(fontSize: 9, color: Color(0xFF00E676), fontWeight: FontWeight.bold),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Official Platform Logo Badge Helper ─────────────────────────────────────

Widget _buildPlatformBadge(String platform, double size) {
  final isDistrict = platform.toLowerCase().contains('district');
  final asset = isDistrict ? 'assets/district_logo.png' : 'assets/bms_logo.png';
  final label = isDistrict ? 'DISTRICT' : 'BOOKMYSHOW';
  final color = isDistrict ? const Color(0xFF3B82F6) : const Color(0xFFE53935);

  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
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
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            color: color,
            letterSpacing: 0.4,
          ),
        ),
      ],
    ),
  );
}

// ── 4. Admin Dashboard Screen ───────────────────────────────────────────────

class AdminDashboardScreen extends StatelessWidget {
  final String langCode;
  const AdminDashboardScreen({super.key, required this.langCode});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF090A0C),
      appBar: AppBar(
        backgroundColor: const Color(0xFF131519),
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

            const SizedBox(height: 20),

            // Registered Users List
            Text(
              AppStrings.get('registered_users', langCode),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 10),

            StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .orderBy('registered_at', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator(color: Color(0xFF00E676)));
                }

                final users = snapshot.data!.docs;
                if (users.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: Text('No users registered yet', style: TextStyle(color: Colors.white38)),
                    ),
                  );
                }

                return ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: users.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final u = users[index].data() as Map<String, dynamic>;
                    final name = u['name'] as String? ?? '—';
                    final phone = u['phone'] as String? ?? users[index].id;
                    final role = u['role'] as String? ?? 'user';
                    final date = u['registered_at'] as String? ?? '—';
                    final formattedDate = date.length > 10 ? date.substring(0, 10) : date;

                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF131519),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF22262E)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: role == 'admin'
                                  ? const Color(0xFF00E676).withValues(alpha: 0.2)
                                  : const Color(0xFF20232B),
                            ),
                            child: Icon(
                              role == 'admin' ? Icons.security : Icons.person,
                              color: role == 'admin' ? const Color(0xFF00E676) : Colors.white60,
                              size: 18,
                            ),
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
                                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                                    ),
                                    if (role == 'admin') ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF00E676),
                                          borderRadius: BorderRadius.circular(3),
                                        ),
                                        child: const Text('ADMIN',
                                            style: TextStyle(
                                                fontSize: 8, fontWeight: FontWeight.w900, color: Colors.black)),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Phone: $phone • Registered: $formattedDate',
                                  style: const TextStyle(fontSize: 11, color: Colors.white54),
                                ),
                              ],
                            ),
                          ),

                          // Delete action for non-admin users
                          if (role != 'admin')
                            IconButton(
                              icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                              onPressed: () async {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    backgroundColor: const Color(0xFF15171C),
                                    title: const Text('Confirm Deletion', style: TextStyle(color: Colors.white)),
                                    content: Text('Delete user $name ($phone)?',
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF131519),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF22262E)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(fontSize: 11, color: Colors.white54, fontWeight: FontWeight.w600)),
              Icon(icon, color: const Color(0xFF00E676), size: 16),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
