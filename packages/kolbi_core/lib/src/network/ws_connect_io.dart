import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Native platforms send the headers (a login token goes in `Authorization`, SPEC-AUTH-001 design.md §9.1).
WebSocketChannel connectWebSocket(Uri uri, Map<String, String> headers) =>
    headers.isEmpty
    ? WebSocketChannel.connect(uri)
    : IOWebSocketChannel.connect(uri, headers: headers);
