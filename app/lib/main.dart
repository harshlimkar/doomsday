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
          surface: Color(0xFF121212),
        ),
        scaffoldBackgroundColor: const Color(0xFF121212),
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

    // Foreground FCM messages trigger the alarm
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
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── App name ──────────────────────────────────────────────────
              const Text(
                'Doomsday Watch',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFE53935),
                  letterSpacing: 0.5,
                ),
              ),
              const Text(
                'Avengers: Doomsday · Chennai · 17 Dec 2026',
                style: TextStyle(fontSize: 13, color: Colors.white54),
              ),
              const SizedBox(height: 28),

              // ── Live status card ──────────────────────────────────────────
              StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('monitor_status')
                    .doc('current')
                    .snapshots(),
                builder: (context, snap) {
                  final data =
                      (snap.hasData && snap.data!.exists)
                          ? (snap.data!.data() as Map<String, dynamic>)
                          : null;
                  return _StatusCard(data: data);
                },
              ),

              const SizedBox(height: 24),

              // ── New bookings ──────────────────────────────────────────────
              const Text(
                'Available Bookings',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('bookings')
                      .orderBy('detected_at', descending: true)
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
                        final d = snap.data!.docs[i].data()
                            as Map<String, dynamic>;
                        return _BookingTile(data: d);
                      },
                    );
                  },
                ),
              ),

              // ── STOP ALARM button ─────────────────────────────────────────
              if (_alarmActive) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFE53935),
                    ),
                    onPressed: _stopAlarm,
                    icon: const Icon(Icons.stop_circle_outlined),
                    label: const Text(
                      'STOP ALARM',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                running ? Icons.circle : Icons.circle_outlined,
                color: running ? Colors.greenAccent : Colors.red,
                size: 12,
              ),
              const SizedBox(width: 8),
              Text(
                'Monitoring: ${running ? "Running" : "Stopped"}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _Row('District', _statusLabel(district)),
          const SizedBox(height: 4),
          _Row('BookMyShow', _statusLabel(bms)),
          const SizedBox(height: 10),
          Text(
            'Last checked: ${formatTime(lastChecked)}',
            style: const TextStyle(fontSize: 11, color: Colors.white38),
          ),
        ],
      ),
    );
  }

  String _statusLabel(String s) {
    if (s.startsWith('ok')) return '✅ Live & Connected';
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
        Text(label, style: const TextStyle(fontSize: 13, color: Colors.white70)),
        Text(value, style: const TextStyle(fontSize: 13)),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF2E2E2E)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            data['cinema'] as String? ?? '—',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          const SizedBox(height: 4),
          Text(
            '${data['showtime'] ?? '—'} · ${data['language'] ?? ''} ${data['format'] ?? ''}',
            style: const TextStyle(fontSize: 13, color: Colors.white70),
          ),
          const SizedBox(height: 2),
          Text(
            'Platform: ${data['platform'] ?? '—'}',
            style: const TextStyle(fontSize: 11, color: Colors.white38),
          ),
        ],
      ),
    );
  }
}
