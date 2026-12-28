import 'dart:convert';

import 'package:http/http.dart' as http;

import 'backend.dart';

/// Alamat semu untuk data di HP. ".invalid" tidak pernah ada di internet.
final offlineBaseUri = Uri.parse('https://hp.invalid/v1');

/// Pengganti jaringan: permintaan ApiClient dijawab [OfflineBackend], tidak ada yang keluar dari HP.
class OfflineClient extends http.BaseClient {
  OfflineClient(this.backend);
  final OfflineBackend backend;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    var path = request.url.path;
    if (path.startsWith('/v1/')) path = path.substring(3);
    final auth = request.headers['Authorization'];
    final reply = await backend.handle(OfflineRequest(
      request.method,
      path,
      query: request.url.queryParameters,
      token: auth != null && auth.startsWith('Bearer ') ? auth.substring(7) : null,
      body: switch (request) {
        http.MultipartRequest() => {...request.fields},
        http.Request() when request.body.isNotEmpty => Map<String, dynamic>.from(jsonDecode(request.body) as Map),
        _ => const {},
      },
      file: request is http.MultipartRequest && request.files.isNotEmpty ? await request.files.first.finalize().toBytes() : null,
    ));
    final bytes = reply.body == null ? const <int>[] : utf8.encode(jsonEncode(reply.body));
    return http.StreamedResponse(Stream.value(bytes), reply.status,
        contentLength: bytes.length, request: request, headers: const {'content-type': 'application/json; charset=utf-8'});
  }
}
