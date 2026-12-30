import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../library/cloud_library.dart';

/// On the isolated LG build, supplement the platform with the same public
/// CA bundle already shipped for the HTTPS library/account services. Never
/// disable certificate or hostname validation. Other platforms keep their
/// usual HTTP factory (including injected test clients).
http.Client createMareaHttpClient() =>
    const String.fromEnvironment('ZANZIBARR_TV_OS') == 'webos'
        ? _WebOsTrustedClient() : http.Client();

class _WebOsTrustedClient extends http.BaseClient {
  Future<IOClient>? _client;
  bool _closed = false;

  Future<IOClient> _create() async =>
      IOClient(await CloudLibrary.createTrustedHttpClient());

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (_closed) throw http.ClientException('Client closed');
    final task = _client ??= _create();
    late final IOClient client;
    try {
      client = await task;
    } catch (_) {
      if (_client == task) _client = null;
      rethrow;
    }
    if (_closed) throw http.ClientException('Client closed');
    return client.send(request);
  }

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    final task = _client;
    _client = null;
    if (task != null) {
      unawaited(task.then<void>((client) { client.close(); },
          onError: (Object _, StackTrace __) {}));
    }
    super.close();
  }
}
