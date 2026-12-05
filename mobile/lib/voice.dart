import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

/// Records the microphone as 16 kHz mono PCM in memory and returns it as a WAV file.
/// Nothing is written to disk.
class VoiceRecorder {
  static const sampleRate = 16000;
  static const maxDuration = Duration(seconds: 60);

  final AudioRecorder _recorder = AudioRecorder();
  final BytesBuilder _pcm = BytesBuilder(copy: false);
  StreamSubscription<Uint8List>? _subscription;
  Timer? _limit;

  /// Asks for microphone permission the first time; returns false if refused.
  Future<bool> start({required void Function() onLimit}) async {
    if (!await _recorder.hasPermission()) return false;
    _pcm.clear();
    final stream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: sampleRate,
        numChannels: 1,
      ),
    );
    _subscription = stream.listen(_pcm.add);
    _limit = Timer(maxDuration, onLimit);
    return true;
  }

  /// Stops recording and returns the WAV bytes, or null if nothing was captured.
  Future<Uint8List?> stop() async {
    _limit?.cancel();
    await _recorder.stop();
    await _subscription?.cancel();
    _subscription = null;
    final pcm = _pcm.takeBytes();
    // Under a quarter second is a tap, not a question.
    if (pcm.length < sampleRate ~/ 2) return null;
    return wavFromPcm16(pcm, sampleRate);
  }

  Future<void> dispose() async {
    _limit?.cancel();
    await _subscription?.cancel();
    await _recorder.dispose();
  }
}

/// Wraps raw little-endian 16-bit mono PCM in a 44-byte WAV header.
Uint8List wavFromPcm16(Uint8List pcm, int sampleRate) {
  final header = ByteData(44);
  void ascii(int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      header.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  header.setUint32(4, 36 + pcm.length, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  header.setUint32(16, 16, Endian.little); // PCM format chunk size
  header.setUint16(20, 1, Endian.little); // PCM
  header.setUint16(22, 1, Endian.little); // mono
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * 2, Endian.little); // byte rate
  header.setUint16(32, 2, Endian.little); // block align
  header.setUint16(34, 16, Endian.little); // bits per sample
  ascii(36, 'data');
  header.setUint32(40, pcm.length, Endian.little);
  return (BytesBuilder(copy: false)
        ..add(header.buffer.asUint8List())
        ..add(pcm))
      .takeBytes();
}
