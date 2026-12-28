import 'dart:async';
import 'dart:convert';
import 'dart:io';

const String defaultServerBase = 'https://rigged-3d-arena.cloud.run';

class NativeRoomClient {
  WebSocket? _ws;
  String? id;
  String? code;
  int slot = 0;
  bool isHost = false;
  bool connected = false;

  final void Function(Map<String, dynamic> msg) onMessage;
  final void Function()? onClose;

  NativeRoomClient({required this.onMessage, this.onClose});

  static String toWsUrl(String base) {
    final clean = base.trim().replaceAll(RegExp(r'/+$'), '');
    if (clean.startsWith('ws://') || clean.startsWith('wss://')) {
      return clean.endsWith('/ws') ? clean : '$clean/ws';
    }
    if (clean.startsWith('https://')) {
      return '${clean.replaceFirst('https://', 'wss://')}/ws';
    }
    if (clean.startsWith('http://')) {
      return '${clean.replaceFirst('http://', 'ws://')}/ws';
    }
    return 'ws://$clean/ws';
  }

  static Future<Map<String, dynamic>?> fetchHealth(String base) async {
    try {
      final clean = base.trim().replaceAll(RegExp(r'/+$'), '');
      final httpBase = clean.startsWith('http')
          ? clean
          : clean.startsWith('wss://')
              ? clean.replaceFirst('wss://', 'https://').replaceAll(RegExp(r'/ws$'), '')
              : clean.startsWith('ws://')
                  ? clean.replaceFirst('ws://', 'http://').replaceAll(RegExp(r'/ws$'), '')
                  : 'http://$clean';
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
      final req = await client.getUrl(Uri.parse('$httpBase/api/health'));
      final res = await req.close().timeout(const Duration(seconds: 3));
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        return jsonDecode(body) as Map<String, dynamic>;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> connect(String baseUrl) async {
    if (_ws != null && connected) return;
    final wsUrl = toWsUrl(baseUrl);
    final completer = Completer<void>();

    final ws = await WebSocket.connect(wsUrl).timeout(const Duration(seconds: 5));
    _ws = ws;
    connected = true;

    ws.listen(
      (data) {
        try {
          final msg = jsonDecode(data.toString()) as Map<String, dynamic>;
          if (msg['type'] == 'welcome') {
            id = msg['id']?.toString();
            if (!completer.isCompleted) completer.complete();
            return;
          }
          if (msg['type'] == 'joined') {
            code = msg['code']?.toString();
            slot = (msg['slot'] as num?)?.toInt() ?? 0;
            isHost = msg['isHost'] == true;
          }
          onMessage(msg);
        } catch (_) {}
      },
      onDone: () {
        connected = false;
        if (!completer.isCompleted) {
          completer.completeError(Exception('Connection closed'));
        }
        onClose?.call();
      },
      onError: (e) {
        connected = false;
        if (!completer.isCompleted) completer.completeError(e);
        onClose?.call();
      },
    );

    return completer.future.timeout(const Duration(seconds: 5));
  }

  void send(Map<String, dynamic> payload) {
    if (_ws != null && connected) {
      _ws!.add(jsonEncode(payload));
    }
  }

  void createRoom(String name, Map<String, dynamic> settings) =>
      send({'type': 'create_room', 'name': name, 'settings': settings});

  void joinRoom(String code, String name) =>
      send({'type': 'join_room', 'code': code.toUpperCase(), 'name': name});

  void startGame(Map<String, dynamic> settings) =>
      send({'type': 'start_game', 'settings': settings});

  void sendInput(Map<String, dynamic> input) =>
      send({'type': 'input', 'input': input});

  void sendState(Map<String, dynamic> state) =>
      send({'type': 'state', 'state': state});

  void sendEvent(Map<String, dynamic> event) =>
      send({'type': 'event', 'event': event});

  void sendDraftStart(Map<String, dynamic> payload) =>
      send({'type': 'draft_start', ...payload});

  void sendClientPick(String cardId) =>
      send({'type': 'client_pick', 'cardId': cardId});

  void joinPublic(String roomId, String name) =>
      send({'type': 'join_public', 'roomId': roomId, 'name': name});

  void sendPubInput(Map<String, dynamic> input) =>
      send({'type': 'pub_input', 'input': input});

  void sendPubPick(String cardId) =>
      send({'type': 'pub_pick', 'cardId': cardId});

  void close() {
    connected = false;
    code = null;
    isHost = false;
    _ws?.close();
    _ws = null;
  }
}
