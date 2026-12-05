import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'models.dart';

class DaliliApiException implements Exception {
  const DaliliApiException(this.statusCode);

  final int? statusCode;

  String get messageKey => switch (statusCode) {
    401 => 'authRequired',
    429 => 'rateLimited',
    503 => 'serviceUnavailable',
    _ => 'networkError',
  };
}

class DaliliApi {
  DaliliApi({http.Client? client}) : _client = client ?? http.Client();

  static const _configuredBaseUrl = String.fromEnvironment('DALILI_API_URL');

  static String get baseUrl => _configuredBaseUrl.isNotEmpty
      ? _configuredBaseUrl
      : kDebugMode
      ? 'http://10.0.2.2:8000'
      : '';

  final http.Client _client;
  Completer<void>? _activeAbort;

  static Map<String, dynamic> decodeResponse(http.Response response) {
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is Map<String, dynamic>) return decoded;
    throw const FormatException('Expected a JSON object from the API.');
  }

  Stream<AskEvent> ask(
    String question,
    String language, {
    String? accessToken,
    List<Map<String, String>> history = const [],
  }) async* {
    final apiUrl = baseUrl;
    if (apiUrl.isEmpty) throw const DaliliApiException(503);
    late final Uri uri;
    try {
      uri = Uri.parse('${apiUrl.replaceFirst(RegExp(r'/+$'), '')}/v1/ask');
    } on FormatException {
      throw const DaliliApiException(503);
    }
    if (!uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        (!kDebugMode && uri.scheme != 'https') ||
        (kDebugMode && !{'http', 'https'}.contains(uri.scheme))) {
      throw const DaliliApiException(503);
    }

    final abort = Completer<void>();
    _activeAbort = abort;
    try {
      final request =
          http.AbortableRequest('POST', uri, abortTrigger: abort.future)
            ..headers.addAll({
              'Accept': 'text/event-stream',
              'Content-Type': 'application/json',
            });
      if (accessToken != null && accessToken.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $accessToken';
      }
      request.body = jsonEncode({
        'question': question,
        'language': language,
        // Earlier turns help the server understand follow-ups like "and for master?".
        'history': history,
      });

      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        await response.stream.listen((_) {}).cancel();
        throw DaliliApiException(response.statusCode);
      }

      var eventName = '';
      final data = <String>[];
      await for (final line
          in response.stream
              .transform(utf8.decoder)
              .transform(const LineSplitter())
              .timeout(const Duration(seconds: 60))) {
        if (line.isEmpty) {
          final event = _decodeEvent(eventName, data);
          if (event != null) yield event;
          eventName = '';
          data.clear();
        } else if (line.startsWith('event:')) {
          eventName = line.substring(6).trim();
        } else if (line.startsWith('data:')) {
          data.add(line.substring(5).trimLeft());
        }
      }
      final finalEvent = _decodeEvent(eventName, data);
      if (finalEvent != null) yield finalEvent;
    } on TimeoutException {
      if (!abort.isCompleted) abort.complete();
      throw const DaliliApiException(null);
    } on http.ClientException {
      if (!abort.isCompleted) abort.complete();
      throw const DaliliApiException(null);
    } on FormatException {
      if (!abort.isCompleted) abort.complete();
      throw const DaliliApiException(null);
    } finally {
      if (identical(_activeAbort, abort)) _activeAbort = null;
    }
  }

  AskEvent? _decodeEvent(String eventName, List<String> data) {
    if (eventName.isEmpty || data.isEmpty) return null;
    final decoded = jsonDecode(data.join('\n'));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Expected an SSE event object.');
    }

    return switch (eventName) {
      'sources' => AskEvent(
        type: eventName,
        found: decoded['found'] == true,
        sources: SourceRef.fromApiList(decoded['sources']),
      ),
      'token' => AskEvent(
        type: eventName,
        text: decoded['text'] is String ? decoded['text'] as String : '',
      ),
      'complete' => AskEvent(type: eventName, found: decoded['found'] == true),
      'error' => AskEvent(type: eventName),
      _ => null,
    };
  }

  /// Sends a recorded WAV clip and returns the transcript. Throws [DaliliApiException] on failure.
  Future<String> transcribe(Uint8List wav, String language) async {
    final apiUrl = baseUrl;
    if (apiUrl.isEmpty) throw const DaliliApiException(503);
    final uri = Uri.parse(
      '${apiUrl.replaceFirst(RegExp(r'/+$'), '')}/v1/transcribe',
    ).replace(queryParameters: {'language': language});
    try {
      final response = await _client
          .post(uri, headers: {'Content-Type': 'audio/wav'}, body: wav)
          .timeout(const Duration(seconds: 60));
      if (response.statusCode != 200) {
        throw DaliliApiException(response.statusCode);
      }
      final text = decodeResponse(response)['text'];
      return text is String ? text.trim() : '';
    } on TimeoutException {
      throw const DaliliApiException(null);
    } on http.ClientException {
      throw const DaliliApiException(null);
    } on FormatException {
      throw const DaliliApiException(null);
    }
  }

  void cancel() {
    final abort = _activeAbort;
    if (abort != null && !abort.isCompleted) abort.complete();
  }

  void close() {
    cancel();
    _client.close();
  }
}
