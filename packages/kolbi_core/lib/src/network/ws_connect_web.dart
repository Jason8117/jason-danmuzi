import 'package:web_socket_channel/web_socket_channel.dart';

/// Browsers cannot set WebSocket headers; the web build uses the development token in the query only.
WebSocketChannel connectWebSocket(Uri uri, Map<String, String> headers) =>
    WebSocketChannel.connect(uri);
