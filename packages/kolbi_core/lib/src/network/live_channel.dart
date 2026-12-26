import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'api_client.dart';
import 'ws_connect_web.dart' if (dart.library.io) 'ws_connect_io.dart';

enum LiveStatus { connecting, connected, disconnected }

abstract interface class LiveConnection {
  Stream<Map<String, dynamic>> get messages;
  Stream<LiveStatus> get status;
  void connect();
  Future<void> close();
}

/// A JSON WebSocket that reconnects with capped exponential backoff.
/// The server sends a full snapshot on every connect, so nothing is lost while offline.
///
/// SPEC-AUTH-001 design.md §9.1: [LiveChannel.withTarget] reads the address and headers again for every connect,
/// so a renewed login token is used. A close with 4401 invalidates the token and reconnects at once; a reconnect
/// within [_graceForRenewal] shows no "disconnected". A token that cannot be had because the login ended stops the
/// channel (the login screens take over from the token provider's end event).
class LiveChannel implements LiveConnection {
  LiveChannel(Uri uri)
    : _target = (() async => LiveTarget(uri)),
      _invalidate = null,
      _connector = connectWebSocket;

  /// [connector] opens the socket; tests pass a fake one (the default is the platform's WebSocket).
  LiveChannel.withTarget(
    Future<LiveTarget> Function() target, {
    Future<void> Function()? invalidate,
    WebSocketChannel Function(Uri uri, Map<String, String> headers)? connector,
  }) : _target = target,
       _invalidate = invalidate,
       _connector = connector ?? connectWebSocket;

  /// The server's close code for a login token it no longer accepts (server/src/auth/sessionStreams.ts).
  static const authCloseCode = 4401;
  static const _graceForRenewal = Duration(seconds: 3);

  final Future<LiveTarget> Function() _target;
  final Future<void> Function()? _invalidate;
  final WebSocketChannel Function(Uri, Map<String, String>) _connector;
  Timer? _graceTimer;
  bool _renewing = false;
  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  final _status = StreamController<LiveStatus>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retryTimer;
  int _attempt = 0;
  bool _closed = false;

  @override
  Stream<Map<String, dynamic>> get messages => _messages.stream;
  @override
  Stream<LiveStatus> get status => _status.stream;

  @override
  void connect() {
    if (_closed) return;
    if (!_renewing) _status.add(LiveStatus.connecting);
    unawaited(_open());
  }

  Future<void> _open() async {
    final LiveTarget target;
    try {
      target = await _target();
    } on ApiException catch (e) {
      if (e.isNetwork) {
        _scheduleReconnect();
      } else {
        _stop();
      }
      return;
    }
    if (_closed) return;
    final channel = _connector(target.uri, target.headers);
    _channel = channel;

    channel.ready
        .then((_) {
          _attempt = 0;
          _renewing = false;
          _graceTimer?.cancel();
          if (!_closed) _status.add(LiveStatus.connected);
        })
        .catchError((_) {});

    _subscription = channel.stream.listen(
      (raw) {
        final decoded = jsonDecode(raw as String);
        if (decoded is Map<String, dynamic>) _messages.add(decoded);
      },
      onError: (_) => _scheduleReconnect(),
      onDone: () {
        if (channel.closeCode == authCloseCode && _invalidate != null) {
          _renew();
        } else {
          _scheduleReconnect();
        }
      },
      cancelOnError: true,
    );
  }

  /// 4401: a new token and a new connection now; "disconnected" only if that takes longer than the grace.
  void _renew() {
    if (_closed) return;
    _subscription?.cancel();
    _renewing = true;
    _graceTimer?.cancel();
    _graceTimer = Timer(_graceForRenewal, () {
      if (!_closed && _renewing) _status.add(LiveStatus.disconnected);
    });
    _invalidate!().whenComplete(connect);
  }

  void _stop() {
    _renewing = false;
    _graceTimer?.cancel();
    if (!_closed) _status.add(LiveStatus.disconnected);
  }

  void _scheduleReconnect() {
    if (_closed) return;
    _renewing = false;
    _graceTimer?.cancel();
    _status.add(LiveStatus.disconnected);
    _subscription?.cancel();
    _retryTimer?.cancel();
    final seconds = min(30, pow(2, _attempt).toInt());
    _attempt++;
    _retryTimer = Timer(Duration(seconds: seconds), connect);
  }

  @override
  Future<void> close() async {
    _closed = true;
    _retryTimer?.cancel();
    _graceTimer?.cancel();
    await _subscription?.cancel();
    await _channel?.sink.close();
    await _messages.close();
    await _status.close();
  }
}
