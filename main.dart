import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter_contacts/flutter_contacts.dart';

void main() => runApp(const AssistantApp());

class AssistantApp extends StatelessWidget {
  const AssistantApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'My Assistant',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: const AssistantScreen(),
    );
  }
}

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _speechReady = false;
  bool _listening = false;
  String _heard = '';
  final List<String> _log = [];
  List<Contact> _contacts = [];

  @override
  void initState() {
    super.initState();
    _setup();
  }

  Future<void> _setup() async {
    _speechReady = await _speech.initialize(
      onStatus: (status) {
        if (status == 'done' || status == 'notListening') {
          if (mounted) setState(() => _listening = false);
        }
      },
      onError: (e) {
        if (mounted) setState(() => _listening = false);
      },
    );
    await _tts.setSpeechRate(0.5);
    if (await FlutterContacts.requestPermission(readonly: true)) {
      _contacts = await FlutterContacts.getContacts(withProperties: true);
    }
    if (mounted) setState(() {});
    if (!_speechReady) {
      _reply('Microphone is not available. Please allow microphone permission.');
    } else {
      _reply('Hi! Tap the microphone and tell me what to do.');
    }
  }

  // ---------- Speaking and showing replies ----------

  Future<void> _reply(String text) async {
    if (mounted) setState(() => _log.insert(0, 'Assistant: $text'));
    await _tts.speak(text);
  }

  // ---------- Listening ----------

  Future<void> _toggleListening() async {
    if (!_speechReady) return;
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    await _tts.stop();
    setState(() {
      _listening = true;
      _heard = '';
    });
    await _speech.listen(
      onResult: (result) {
        setState(() => _heard = result.recognizedWords);
        if (result.finalResult && result.recognizedWords.isNotEmpty) {
          _listening = false;
          _log.insert(0, 'You: ${result.recognizedWords}');
          _handleCommand(result.recognizedWords);
        }
      },
      listenFor: const Duration(seconds: 20),
      pauseFor: const Duration(seconds: 3),
    );
  }

  // ---------- Understanding commands ----------

  Future<void> _handleCommand(String raw) async {
    final text = raw.toLowerCase().trim();

    // "call mom" / "phone john"
    var m = RegExp(r'^(?:call|phone|ring)\s+(.+)$').firstMatch(text);
    if (m != null) return _call(m.group(1)!);

    // "whatsapp john saying hello"  or  "whatsapp john"
    m = RegExp(r'^whatsapp\s+(.+?)(?:\s+(?:saying|say|that)\s+(.+))?$')
        .firstMatch(text);
    if (m != null) return _whatsapp(m.group(1)!, m.group(2));

    // "text john saying I am on my way"
    m = RegExp(r'^(?:text|sms|message)\s+(.+?)(?:\s+(?:saying|say|that says|that)\s+(.+))?$')
        .firstMatch(text);
    if (m != null) return _sms(m.group(1)!, m.group(2));

    // "set alarm for 6:30 am"
    if (text.contains('alarm')) return _alarm(text);

    // "open youtube"
    m = RegExp(r'^(?:open|launch|start)\s+(.+)$').firstMatch(text);
    if (m != null) return _openApp(m.group(1)!);

    if (text.contains('what time') || text == 'time') {
      final now = TimeOfDay.now();
      return _reply('It is ${now.format(context)}.');
    }
    if (text.contains('what day') || text.contains('date') || text.contains('today')) {
      final d = DateTime.now();
      const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
      const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
      return _reply('Today is ${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]} ${d.year}.');
    }

    // Anything else: search Google
    return _search(raw);
  }

  // ---------- Contacts helper ----------

  /// Returns a phone number for a spoken name (or digits), or null.
  String? _findNumber(String spoken) {
    final digitsOnly = spoken.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digitsOnly.length >= 7) return digitsOnly;

    final name = spoken.toLowerCase().trim();
    for (final c in _contacts) {
      if (c.displayName.toLowerCase().contains(name) && c.phones.isNotEmpty) {
        return c.phones.first.number;
      }
    }
    return null;
  }

  // ---------- Actions ----------

  Future<void> _call(String who) async {
    final number = _findNumber(who);
    if (number == null) return _reply("I couldn't find $who in your contacts.");
    await _reply('Calling $who.');
    await launchUrl(Uri(scheme: 'tel', path: number));
  }

  Future<void> _sms(String who, String? message) async {
    final number = _findNumber(who);
    if (number == null) return _reply("I couldn't find $who in your contacts.");
    await _reply('Opening a message to $who.');
    await launchUrl(Uri(
      scheme: 'sms',
      path: number,
      queryParameters: {if (message != null) 'body': message},
    ));
  }

  Future<void> _whatsapp(String who, String? message) async {
    final number = _findNumber(who);
    if (number == null) return _reply("I couldn't find $who in your contacts.");
    var digits = number.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('0')) digits = '27${digits.substring(1)}'; // South Africa
    final url = 'https://wa.me/$digits'
        '${message != null ? '?text=${Uri.encodeComponent(message)}' : ''}';
    await _reply('Opening WhatsApp for $who.');
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  Future<void> _alarm(String text) async {
    // Supports "6:30 am", "6 30 pm", "18:00", "7 am"
    final m = RegExp(r'(\d{1,2})(?:[:\s.](\d{2}))?\s*(a\.?m\.?|p\.?m\.?)?').firstMatch(
      text.replaceAll('o\'clock', '').replaceAll(RegExp(r'alarm'), ''),
    );
    if (m == null) return _reply('What time should I set the alarm for?');

    var hour = int.parse(m.group(1)!);
    final minute = int.tryParse(m.group(2) ?? '0') ?? 0;
    final ampm = m.group(3)?.replaceAll('.', '');
    if (ampm == 'pm' && hour < 12) hour += 12;
    if (ampm == 'am' && hour == 12) hour = 0;
    if (hour > 23 || minute > 59) return _reply("That time doesn't look right.");

    await AndroidIntent(
      action: 'android.intent.action.SET_ALARM',
      arguments: <String, dynamic>{
        'android.intent.extra.alarm.HOUR': hour,
        'android.intent.extra.alarm.MINUTES': minute,
        'android.intent.extra.alarm.SKIP_UI': true,
      },
    ).launch();
    final mm = minute.toString().padLeft(2, '0');
    await _reply('Alarm set for $hour:$mm.');
  }

  Future<void> _openApp(String name) async {
    final n = name.trim();
    if (n.contains('youtube')) {
      await _reply('Opening YouTube.');
      await launchUrl(Uri.parse('https://www.youtube.com'), mode: LaunchMode.externalApplication);
    } else if (n.contains('whatsapp')) {
      await _reply('Opening WhatsApp.');
      await launchUrl(Uri.parse('https://wa.me/'), mode: LaunchMode.externalApplication);
    } else if (n.contains('map')) {
      await _reply('Opening Maps.');
      await launchUrl(Uri.parse('geo:0,0?q='), mode: LaunchMode.externalApplication);
    } else if (n.contains('camera')) {
      await _reply('Opening the camera.');
      await const AndroidIntent(action: 'android.media.action.STILL_IMAGE_CAMERA').launch();
    } else if (n.contains('setting')) {
      await _reply('Opening settings.');
      await const AndroidIntent(action: 'android.settings.SETTINGS').launch();
    } else if (n.contains('google') || n.contains('browser') || n.contains('chrome')) {
      await _reply('Opening the browser.');
      await launchUrl(Uri.parse('https://www.google.com'), mode: LaunchMode.externalApplication);
    } else {
      await _reply("I don't know how to open $n yet.");
    }
  }

  Future<void> _search(String query) async {
    await _reply('Searching for $query.');
    await launchUrl(
      Uri.parse('https://www.google.com/search?q=${Uri.encodeComponent(query)}'),
      mode: LaunchMode.externalApplication,
    );
  }

  // ---------- Screen ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Assistant')),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              reverse: true,
              padding: const EdgeInsets.all(16),
              itemCount: _log.length,
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(_log[i], style: const TextStyle(fontSize: 16)),
              ),
            ),
          ),
          if (_listening || _heard.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _listening && _heard.isEmpty ? 'Listening...' : _heard,
                style: const TextStyle(fontSize: 18, fontStyle: FontStyle.italic),
                textAlign: TextAlign.center,
              ),
            ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: _toggleListening,
            child: CircleAvatar(
              radius: 44,
              backgroundColor: _listening ? Colors.redAccent : Colors.indigo,
              child: Icon(_listening ? Icons.stop : Icons.mic, size: 40, color: Colors.white),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}
