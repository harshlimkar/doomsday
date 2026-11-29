import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'firebase_options.dart';

// ── FCM background handler (top-level) ───────────────────────────────────────
@pragma('vm:entry-point')
Future<void> _fcmBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (message.notification != null || message.data.isNotEmpty) {
    const channel = MethodChannel('com.doomsdaywatch/alarm');
    try {
      await channel.invokeMethod('start');
    } catch (_) {}
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  FirebaseMessaging.onBackgroundMessage(_fcmBackgroundHandler);
  runApp(const DoomsdayWatchApp());
}

class DoomsdayWatchApp extends StatelessWidget {
  const DoomsdayWatchApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Doomsday Watch',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFE53935),
          surface: Color(0xFF141414),
        ),
        scaffoldBackgroundColor: const Color(0xFF0D0D0D),
      ),
      home: const WatchScreen(),
    );
  }
}

// ── MethodChannel to native Kotlin alarm ─────────────────────────────────────
const _alarmChannel = MethodChannel('com.doomsdaywatch/alarm');

class WatchScreen extends StatefulWidget {
  const WatchScreen({super.key});

  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  bool _alarmActive = false;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // ── Doomsday Background Poster with Vignette Overlay ─────────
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
                    const Color(0xFF0D0D0D).withValues(alpha: 0.40),
                    const Color(0xFF0D0D0D).withValues(alpha: 0.75),
                    const Color(0xFF0D0D0D).withValues(alpha: 0.92),
                  ],
                ),
              ),
            ),
          ),

          // ── Main UI Content ───────────────────────────────────────────────
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Header Title & Movie Badge ───────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Doomsday Watch',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFE53935),
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              const Icon(Icons.location_on, size: 13, color: Colors.white54),
                              const SizedBox(width: 3),
                              const Text(
                                'Chennai · 17 Dec 2026',
                                style: TextStyle(fontSize: 12, color: Colors.white70, fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                        ],
                      ),
                      // Test Alarm Quick Trigger
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF262626),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        onPressed: _startAlarm,
                        icon: const Icon(Icons.notifications_active, size: 16, color: Color(0xFFE53935)),
                        label: const Text('Test Alarm', style: TextStyle(fontSize: 12, color: Colors.white)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

              // ── Live Status Card ──────────────────────────────────────────
              StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('monitor_status')
                    .doc('current')
                    .snapshots(),
                builder: (context, snap) {
                  final data = (snap.hasData && snap.data!.exists)
                      ? (snap.data!.data() as Map<String, dynamic>)
                      : null;
                  return _StatusCard(data: data);
                },
              ),

              const SizedBox(height: 16),

              // ── Section Title with Live Count ─────────────────────────────
              StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance.collection('bookings').snapshots(),
                builder: (context, snap) {
                  final count = snap.hasData ? snap.data!.docs.length : 0;
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Available Theaters & Shows',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2E2E2E),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$count Live',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.greenAccent),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),

              // ── Bookings List ─────────────────────────────────────────────
              Expanded(
                child: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('bookings')
                      .orderBy('cinema')
                      .snapshots(),
                  builder: (context, snap) {
                    if (!snap.hasData || snap.data!.docs.isEmpty) {
                      return const Center(
                        child: Text(
                          'No bookings detected yet.',
                          style: TextStyle(color: Colors.white38),
                        ),
                      );
                    }
                    return ListView.separated(
                      itemCount: snap.data!.docs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final d = snap.data!.docs[i].data() as Map<String, dynamic>;
                        return _BookingTile(data: d);
                      },
                    );
                  },
                ),
              ),

              // ── STOP ALARM button (active state) ──────────────────────────
              if (_alarmActive) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFE53935),
                      elevation: 6,
                    ),
                    onPressed: _stopAlarm,
                    icon: const Icon(Icons.stop_circle, size: 24),
                    label: const Text(
                      'STOP ALARM',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ],
  ),
);
  }
}

// ── Status card widget ────────────────────────────────────────────────────────

class _StatusCard extends StatelessWidget {
  final Map<String, dynamic>? data;
  const _StatusCard({this.data});

  @override
  Widget build(BuildContext context) {
    final running = data?['running'] as bool? ?? false;
    final district = data?['district'] as String? ?? '—';
    final bms = data?['bookmyshow'] as String? ?? '—';
    final totalShows = data?['total_available_shows'] ?? 0;
    final lastChecked = data?['last_checked'] as String? ?? '—';

    String formatTime(String iso) {
      try {
        final dt = DateTime.parse(iso).toLocal();
        return '${dt.hour.toString().padLeft(2, '0')}:'
            '${dt.minute.toString().padLeft(2, '0')}:'
            '${dt.second.toString().padLeft(2, '0')}';
      } catch (_) {
        return iso;
      }
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF181818),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF282828)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: running ? Colors.greenAccent : Colors.red,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Remote Monitor: ${running ? "Active" : "Stopped"}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              Text(
                '$totalShows Shows Found',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white70),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: Color(0xFF262626)),
          const SizedBox(height: 8),
          _Row('District.in', _statusLabel(district)),
          const SizedBox(height: 4),
          _Row('BookMyShow', _statusLabel(bms)),
          const SizedBox(height: 6),
          Text(
            'Last checked: ${formatTime(lastChecked)}',
            style: const TextStyle(fontSize: 10, color: Colors.white38),
          ),
        ],
      ),
    );
  }

  String _statusLabel(String s) {
    if (s.startsWith('ok')) return '✅ Live';
    if (s == 'error') return '❌ Error';
    if (s == 'unsupported') return '⚠️ Unsupported';
    return s;
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String value;
  const _Row(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.white60)),
        Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

// ── Booking tile widget ───────────────────────────────────────────────────────

class _BookingTile extends StatelessWidget {
  final Map<String, dynamic> data;
  const _BookingTile({required this.data});

  @override
  Widget build(BuildContext context) {
    final cinema = data['cinema'] as String? ?? '—';
    final showtime = data['showtime'] as String? ?? '—';
    final lang = data['language'] as String? ?? 'English';
    final fmt = data['format'] as String? ?? '3D';
    final platform = data['platform'] as String? ?? '—';
    final seats = data['available_seats'];
    final seatStatus = data['seat_status'] as String? ?? 'Available';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF161616),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF262626)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  cinema,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, height: 1.2),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: platform == 'district' ? const Color(0xFF1E3A5F) : const Color(0xFF4A1525),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  platform.toUpperCase(),
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: platform == 'district' ? Colors.lightBlueAccent : const Color(0xFFFF5252),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Showtime & format badge
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF262626),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      showtime,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$lang · $fmt',
                    style: const TextStyle(fontSize: 11, color: Colors.white70, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
              // Availability count/status
              Text(
                seats != null && seats > 0 ? '$seats seats left' : seatStatus,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: (seats != null && seats > 20) ? Colors.greenAccent : const Color(0xFFFFB74D),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
