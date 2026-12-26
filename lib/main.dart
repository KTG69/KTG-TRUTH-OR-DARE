import 'dart:math';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

const bg = Color(0xFF090611);
const panel = Color(0xFF171025);
const purple = Color(0xFF9B5CFF);
const pink = Color(0xFFE04DFF);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  String? startupError;

  try {
    await Firebase.initializeApp();

    if (FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signInAnonymously();
    }
  } catch (e) {
    debugPrint('Firebase startup error: $e');
    startupError = 'Firebase setup failed. Please check the app configuration.';
  }

  try {
    await LiveKitClient.initialize();
  } catch (e) {
    debugPrint('LiveKit initialization warning: $e');
  }

  runApp(KtgApp(startupError: startupError));
}

class KtgApp extends StatelessWidget {
  final String? startupError;

  const KtgApp({super.key, this.startupError});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'KTG TRUTH OR DARE',
    theme: ThemeData.dark().copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme.fromSeed(seedColor: purple, brightness: Brightness.dark),
      textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'Roboto'),
    ),
    home: startupError == null ? const HomePage() : const StartupErrorPage(),
  );
}

class StartupErrorPage extends StatelessWidget {
  const StartupErrorPage({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Firebase setup failed. Please check the app configuration.',
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final nameController = TextEditingController();
  final roomController = TextEditingController();
  @override
  void dispose() { nameController.dispose(); roomController.dispose(); super.dispose(); }

  Future<void> enterRoom({required bool create}) async {
    final name = nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your player name first.')),
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Authentication is not ready. Restart the app.')),
      );
      return;
    }

    final uid = user.uid;
    String code = roomController.text.trim().toUpperCase();

    try {
      if (create) {
        const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
        final random = Random.secure();
        bool created = false;

        for (int attempt = 0; attempt < 5 && !created; attempt++) {
          code = 'KTG${List.generate(5, (_) => chars[random.nextInt(chars.length)]).join()}';
          final roomRef = FirebaseFirestore.instance.collection('rooms').doc(code);
          final playerRef = roomRef.collection('players').doc(uid);

          created = await FirebaseFirestore.instance.runTransaction((tx) async {
            final room = await tx.get(roomRef);
            if (room.exists) return false;

            tx.set(roomRef, {
              'hostId': uid,
              'status': 'waiting',
              'playerCount': 1,
              'createdAt': FieldValue.serverTimestamp(),
            });
            tx.set(playerRef, {
              'name': name,
              'joinedAt': FieldValue.serverTimestamp(),
              'isHost': true,
            });
            return true;
          });
        }

        if (!created) throw Exception('Could not create a unique room. Try again.');
      } else {
        if (code.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Enter a room code.')),
          );
          return;
        }

        final roomRef = FirebaseFirestore.instance.collection('rooms').doc(code);
        final playerRef = roomRef.collection('players').doc(uid);

        await FirebaseFirestore.instance.runTransaction((tx) async {
          final room = await tx.get(roomRef);
          if (!room.exists) throw Exception('Room not found.');

          final data = room.data()!;
          if (data['status'] != 'waiting') throw Exception('This room is not accepting players.');

          final player = await tx.get(playerRef);
          if (!player.exists) {
            final count = (data['playerCount'] as num?)?.toInt() ?? 0;
            if (count >= 10) throw Exception('Room is full (10 players).');

            tx.set(playerRef, {
              'name': name,
              'joinedAt': FieldValue.serverTimestamp(),
              'isHost': false,
            });
            tx.update(roomRef, {'playerCount': count + 1});
          }
        });
      }

      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(
        builder: (_) => GameRoomPage(
          playerName: name,
          roomCode: code,
          isHost: create,
          playerId: uid,
        ),
      ));
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Container(
      decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF21103D), bg, Color(0xFF10091B)])),
      child: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: Column(children: [
        const SizedBox(height: 28),
        Container(width: 92, height: 92, decoration: BoxDecoration(shape: BoxShape.circle, color: purple.withOpacity(.15), border: Border.all(color: purple, width: 2), boxShadow: [BoxShadow(color: purple.withOpacity(.35), blurRadius: 28)]), child: const Icon(Icons.mic, size: 46, color: Colors.white)),
        const SizedBox(height: 24),
        const Text('KTG', style: TextStyle(fontSize: 22, letterSpacing: 9, color: Color(0xFFC9A8FF), fontWeight: FontWeight.w800)),
        const Text('TRUTH OR DARE', textAlign: TextAlign.center, style: TextStyle(fontSize: 34, height: 1.2, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
        const SizedBox(height: 10), const Text('PLAY • TALK • HAVE FUN', style: TextStyle(color: Colors.white60, letterSpacing: 2, fontSize: 11)),
        const SizedBox(height: 42),
        _field(nameController, 'Your player name', Icons.person),
        const SizedBox(height: 14),
        _button('CREATE PRIVATE ROOM', Icons.add_circle_outline, () => enterRoom(create: true)),
        const SizedBox(height: 18),
        const Text('OR JOIN WITH A CODE', style: TextStyle(color: Colors.white54, fontSize: 11, letterSpacing: 1.5)),
        const SizedBox(height: 14), _field(roomController, 'Enter room code', Icons.key, caps: true),
        const SizedBox(height: 14), _button('JOIN ROOM', Icons.login, () => enterRoom(create: false), outlined: true),
        const SizedBox(height: 28),
        const Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.groups_2_outlined, size: 17, color: purple), SizedBox(width: 7), Text('UP TO 10 PLAYERS', style: TextStyle(color: Colors.white60, fontSize: 12)), SizedBox(width: 18), Icon(Icons.mic_none, size: 17, color: purple), SizedBox(width: 7), Text('VOICE PARTY', style: TextStyle(color: Colors.white60, fontSize: 12))]),
        const SizedBox(height: 24), const Text('Keep it fun. Every player can skip any prompt.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white38, fontSize: 11)),
      ]))))),
    ),
  );

  Widget _field(TextEditingController c, String hint, IconData icon, {bool caps = false}) => TextField(controller: c, textCapitalization: caps ? TextCapitalization.characters : TextCapitalization.words, style: const TextStyle(color: Colors.white), decoration: InputDecoration(prefixIcon: Icon(icon, color: purple), hintText: hint, filled: true, fillColor: panel, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: purple))));

  Widget _button(String label, IconData icon, VoidCallback onTap, {bool outlined = false}) =>
      SizedBox(
        width: double.infinity,
        height: 54,
        child: ElevatedButton.icon(
          onPressed: () {
            debugPrint('KTG BUTTON PRESSED: $label');
            onTap();
          },
          icon: Icon(icon),
          label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1)),
          style: ElevatedButton.styleFrom(
            backgroundColor: outlined ? panel : purple,
            foregroundColor: Colors.white,
            side: outlined ? const BorderSide(color: purple) : BorderSide.none,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
      );
}

class GameRoomPage extends StatefulWidget {
  final String playerName, roomCode;
  final bool isHost;
  final String playerId;
  const GameRoomPage({super.key, required this.playerName, required this.roomCode, required this.isHost, required this.playerId});
  @override
  State<GameRoomPage> createState() => _GameRoomPageState();
}

class _GameRoomPageState extends State<GameRoomPage> {
  bool muted = true;
  bool _voiceConnecting = false;
  bool _voiceConnected = false;
  String? _voiceError;
  Room? _voiceRoom;

  Future<void> _joinVoice() async {
    if (_voiceConnecting || _voiceConnected) return;

    setState(() {
      _voiceConnecting = true;
      _voiceError = null;
    });

    try {
      final permission = await Permission.microphone.request();
      if (!permission.isGranted) {
        throw Exception('Microphone permission was not granted.');
      }

      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw Exception('Please sign in again.');
      }

      final idToken = await user.getIdToken();
      if (idToken == null || idToken.isEmpty) {
        throw Exception('Could not verify your Firebase login.');
      }

      final response = await http.post(
        Uri.parse('https://ktg-voice-server.onrender.com/token'),
        headers: {
          'Authorization': 'Bearer $idToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'roomCode': widget.roomCode}),
      );

      final data = jsonDecode(response.body);
      if (response.statusCode != 200) {
        throw Exception(
          data is Map ? (data['error'] ?? 'Voice authorization failed') : 'Voice authorization failed',
        );
      }

      if (data is! Map ||
          data['serverUrl'] is! String ||
          data['token'] is! String) {
        throw Exception('Invalid voice server response.');
      }

      final room = Room();
      await room.connect(data['serverUrl'] as String, data['token'] as String);

      // Join muted. Players can turn on their microphones themselves.
      await room.localParticipant?.setMicrophoneEnabled(false);

      if (!mounted) {
        await room.disconnect();
        return;
      }

      setState(() {
        _voiceRoom = room;
        _voiceConnected = true;
        _voiceConnecting = false;
        muted = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _voiceConnecting = false;
        _voiceConnected = false;
        _voiceError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _toggleVoiceMute() async {
    final room = _voiceRoom;
    if (room == null || !_voiceConnected) return;

    final nextMuted = !muted;
    try {
      await room.localParticipant?.setMicrophoneEnabled(!nextMuted);
      if (!mounted) return;
      setState(() => muted = nextMuted);
    } catch (e) {
      if (!mounted) return;
      setState(() => _voiceError = 'Could not change microphone: $e');
    }
  }

  Future<void> _leaveVoice() async {
    final room = _voiceRoom;
    _voiceRoom = null;

    try {
      await room?.disconnect();
    } catch (e) {
      debugPrint('Voice disconnect error: $e');
    }

    if (!mounted) return;
    setState(() {
      _voiceConnected = false;
      _voiceConnecting = false;
      muted = true;
    });
  }

  @override
  void dispose() {
    final room = _voiceRoom;
    _voiceRoom = null;
    room?.disconnect();
    super.dispose();
  }
  String selected = 'Waiting for the next turn…';
  String activePlayer = 'Waiting for players';
  final players = <String>[];
  final truths = ['What is one thing that always makes you laugh?', 'What is a skill you would love to learn?', 'What is your most memorable holiday?', 'What is one kind thing someone did for you?', 'If you could visit any country, where would you go?'];
  final dares = ['Speak in a funny accent for one round.', 'Give everyone in the room a genuine compliment.', 'Hum a song and let others guess it.', 'Tell a two-sentence fictional adventure.', 'Do your best impression of a cartoon character.'];

  void draw(String type) {
    final pool = type == 'TRUTH' ? truths : dares;
    setState(() { selected = pool[DateTime.now().millisecond % pool.length]; activePlayer = widget.playerName; });
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: bg,
      title: const Text('GAME ROOM', style: TextStyle(letterSpacing: 2, fontWeight: FontWeight.w800)),
      actions: [
        IconButton(
          onPressed: _voiceConnected ? _toggleVoiceMute : _joinVoice,
          icon: Icon(
            muted ? Icons.mic_off : Icons.mic,
            color: purple,
          ),
        ),
      ],
    ),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: purple.withOpacity(.45))), child: Column(children: [const Text('ROOM CODE', style: TextStyle(color: Colors.white54, letterSpacing: 2, fontSize: 11)), const SizedBox(height: 8), SelectableText(widget.roomCode, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 4, color: Color(0xFFD6B9FF))), const SizedBox(height: 6), Text(widget.isHost ? 'You are the host' : 'You joined as a player', style: const TextStyle(color: Colors.white54))]),),
      const SizedBox(height: 20),
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('rooms')
            .doc(widget.roomCode)
            .collection('players')
            .orderBy('joinedAt')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text('Could not load players.', style: TextStyle(color: Colors.white54));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Text('PLAYERS', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.5)),
                const Spacer(),
                Text('${docs.length}/10', style: const TextStyle(color: purple, fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 10),
              ...docs.map((doc) {
                final data = doc.data();
                final isSelf = doc.id == widget.playerId;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _playerTile(
                    (data['name'] as String?) ?? 'Player',
                    isSelf ? 'You' : ((data['isHost'] == true) ? 'Host' : 'Player'),
                    Icons.person,
                    isSelf,
                  ),
                );
              }),
            ],
          );
        },
      ),
      const SizedBox(height: 20),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18)),
        child: Column(
          children: [
            const Icon(Icons.graphic_eq, color: purple, size: 34),
            const SizedBox(height: 8),
            const Text('VOICE PARTY', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
            const SizedBox(height: 5),
            Text(
              _voiceError ??
                  (_voiceConnecting
                      ? 'Connecting to voice room...'
                      : _voiceConnected
                          ? 'Connected • ${muted ? "Microphone muted" : "Microphone on"}'
                          : 'Join the room to talk with other players.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 14),
            if (_voiceConnecting)
              const CircularProgressIndicator(color: purple),
            if (!_voiceConnecting)
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  OutlinedButton.icon(
                    onPressed: _voiceConnected ? _leaveVoice : _joinVoice,
                    icon: Icon(_voiceConnected ? Icons.call_end : Icons.headset_mic),
                    label: Text(_voiceConnected ? 'LEAVE VOICE' : 'JOIN VOICE'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: purple,
                      side: const BorderSide(color: purple),
                    ),
                  ),
                  if (_voiceConnected)
                    OutlinedButton.icon(
                      onPressed: _toggleVoiceMute,
                      icon: Icon(muted ? Icons.mic_off : Icons.mic),
                      label: Text(muted ? 'UNMUTE' : 'MUTE'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: purple,
                        side: const BorderSide(color: purple),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
      const SizedBox(height: 24),
      const Text('YOUR TURN', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)), const SizedBox(height: 10),
      Container(width: double.infinity, padding: const EdgeInsets.all(22), decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), gradient: const LinearGradient(colors: [Color(0xFF35165C), Color(0xFF1B102B)]), border: Border.all(color: purple.withOpacity(.5))), child: Column(children: [Text(activePlayer, style: const TextStyle(color: Color(0xFFD6B9FF), fontWeight: FontWeight.bold)), const SizedBox(height: 14), Text(selected, textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)), const SizedBox(height: 18), Row(children: [Expanded(child: _choice('TRUTH', Colors.blueAccent, () => draw('TRUTH'))), const SizedBox(width: 10), Expanded(child: _choice('DARE', pink, () => draw('DARE')))]), const SizedBox(height: 10), TextButton(onPressed: () => setState(() { selected = 'You skipped this turn. Choose again when ready.'; }), child: const Text('SKIP THIS TURN', style: TextStyle(color: Colors.white60))) ])),
      const SizedBox(height: 18),
      const Text('Safety first: no dangerous, humiliating, private, or pressured challenges. Anyone can skip or leave.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white38, fontSize: 11)),
    ]),
  );

  Widget _playerTile(String name, String sub, IconData icon, bool self) => Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14)), child: Row(children: [CircleAvatar(backgroundColor: purple.withOpacity(.2), child: Icon(icon, color: purple)), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(name, style: const TextStyle(fontWeight: FontWeight.bold)), Text(sub, style: const TextStyle(color: Colors.white54, fontSize: 11))])), if (self) const Icon(Icons.verified, color: purple, size: 18)]));
  Widget _choice(String text, Color color, VoidCallback tap) => SizedBox(height: 48, child: ElevatedButton(onPressed: tap, style: ElevatedButton.styleFrom(backgroundColor: color, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))), child: Text(text, style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5))));
}
