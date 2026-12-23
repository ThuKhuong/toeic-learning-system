import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:flutter_tts/flutter_tts.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Pronunciation Test',
      home: const PronunciationTestScreen(),
    );
  }
}

class PronunciationTestScreen extends StatefulWidget {
  const PronunciationTestScreen({super.key});

  @override
  State<PronunciationTestScreen> createState() => _PronunciationTestScreenState();
}

class _PronunciationTestScreenState extends State<PronunciationTestScreen> {
  final AudioPlayer _audioPlayer = AudioPlayer();
  final FlutterTts _flutterTts = FlutterTts();
  bool _isPlaying = false;

  @override
  void dispose() {
    _audioPlayer.dispose();
    _flutterTts.stop();
    super.dispose();
  }

  Future<void> _testAudioUrl() async {
    setState(() => _isPlaying = true);
    
    try {
      // Test Dictionary API URL
      const audioUrl = 'https://api.dictionaryapi.dev/media/pronunciations/en/business-us.mp3';
      await _audioPlayer.setUrl(audioUrl);
      await _audioPlayer.setVolume(1.0);
      await _audioPlayer.play();
      
      Get.snackbar(
        'Success',
        'Audio played successfully!',
        backgroundColor: Colors.green[100],
        colorText: Colors.green[800],
      );
    } catch (e) {
      Get.snackbar(
        'Error',
        'Audio failed: $e',
        backgroundColor: Colors.red[100],
        colorText: Colors.red[800],
      );
    } finally {
      setState(() => _isPlaying = false);
    }
  }

  Future<void> _testTTS() async {
    setState(() => _isPlaying = true);
    
    try {
      await _flutterTts.setLanguage("en-US");
      await _flutterTts.setSpeechRate(0.5);
      await _flutterTts.setVolume(1.0);
      await _flutterTts.setPitch(1.0);

      await _flutterTts.speak("business");
      
      Get.snackbar(
        'Success',
        'TTS played successfully!',
        backgroundColor: Colors.green[100],
        colorText: Colors.green[800],
      );
    } catch (e) {
      Get.snackbar(
        'Error',
        'TTS failed: $e',
        backgroundColor: Colors.red[100],
        colorText: Colors.red[800],
      );
    } finally {
      setState(() => _isPlaying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pronunciation Test'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'Test Pronunciation Features',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 30),
            
            ElevatedButton(
              onPressed: _isPlaying ? null : _testAudioUrl,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              ),
              child: _isPlaying 
                ? const CircularProgressIndicator(color: Colors.white)
                : const Text('Test Audio URL (Dictionary API)', style: TextStyle(fontSize: 16)),
            ),
            
            const SizedBox(height: 20),
            
            ElevatedButton(
              onPressed: _isPlaying ? null : _testTTS,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              ),
              child: _isPlaying 
                ? const CircularProgressIndicator(color: Colors.white)
                : const Text('Test TTS (Text-to-Speech)', style: TextStyle(fontSize: 16)),
            ),
            
            const SizedBox(height: 30),
            
            const Text(
              'Check console for detailed logs',
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}