import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'game/arenas.dart';
import 'game/cards.dart';
import 'game/engine.dart';
import 'game/network.dart';
import 'game/renderer.dart';

bool get isDesktop => Platform.isLinux || Platform.isWindows || Platform.isMacOS;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid || Platform.isIOS) {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }
  runApp(const RiggedNativeApp());
}

class RiggedNativeApp extends StatelessWidget {
  const RiggedNativeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RIGGED 3D',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'sans-serif', useMaterial3: true),
      home: const GameHome(),
    );
  }
}

class GameHome extends StatefulWidget {
  const GameHome({super.key});

  @override
  State<GameHome> createState() => _GameHomeState();
}

class _GameHomeState extends State<GameHome> with SingleTickerProviderStateMixin {
  late final RiggedNativeEngine engine;
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;

  bool darkUi = true;
  String serverUrl = defaultServerBase;
  String savedName = '';
  String? modal; // create | join | public | room
  String? lobbyError;
  String lobbyCode = '----';
  String lobbyStatus = 'Waiting…';
  List<Map<String, dynamic>> lobbyPlayers = [];
  int open12Count = 0;
  int duel6Count = 0;
  NativeRoomClient? net;

  // Draft state
  BotEntity? draftPicker;
  List<PowerCard> draftChoices = [];
  String draftSubtitle = '';
  void Function(String cardId)? draftOnPick;
  Timer? draftTimer;
  double draftProgress = 1.0;

  // Touch joystick tracking
  int? movePtr;
  Offset moveOrigin = Offset.zero;
  Offset moveKnob = Offset.zero;
  int? aimPtr;
  Offset aimOrigin = Offset.zero;
  Offset aimKnob = Offset.zero;

  // Desktop keyboard + mouse state
  final Set<LogicalKeyboardKey> pressedKeys = {};
  final FocusNode focusNode = FocusNode();
  bool mouseDown = false;

  final nameCtrl = TextEditingController();
  final codeCtrl = TextEditingController();
  final serverCtrl = TextEditingController(text: defaultServerBase);

  @override
  void initState() {
    super.initState();
    engine = RiggedNativeEngine();
    engine.onDraftStart = (picker, choices, sub) {
      _openDraft(picker, choices, sub, (cid) => engine.pickCard(picker.id, cid));
    };
    engine.onHostState = (st) => net?.sendState(st);
    engine.onHostEvent = (ev) => net?.sendEvent(ev);
    engine.onHostDraft = (p) => net?.sendDraftStart(p);
    engine.onClientInput = (inp) => net?.sendInput(inp);
    engine.onPubInput = (inp) => net?.sendPubInput(inp);

    _ticker = createTicker((elapsed) {
      final dt = _lastTick == Duration.zero ? 0.016 : (elapsed - _lastTick).inMicroseconds / 1e6;
      _lastTick = elapsed;
      engine.step(dt);
    })..start();

    _refreshHealth();
  }

  @override
  void dispose() {
    _ticker.dispose();
    draftTimer?.cancel();
    net?.close();
    nameCtrl.dispose();
    codeCtrl.dispose();
    serverCtrl.dispose();
    focusNode.dispose();
    super.dispose();
  }

  Future<void> _refreshHealth() async {
    final data = await NativeRoomClient.fetchHealth(serverUrl);
    if (!mounted || data == null) return;
    final rooms = data['publicRooms'] as List<dynamic>? ?? [];
    for (final r in rooms) {
      final m = r as Map<String, dynamic>;
      if (m['id'] == 'open12') open12Count = (m['players'] as num?)?.toInt() ?? 0;
      if (m['id'] == 'duel6') duel6Count = (m['players'] as num?)?.toInt() ?? 0;
    }
    if (mounted) setState(() {});
  }

  void _openDraft(BotEntity picker, List<PowerCard> choices, String sub, void Function(String) onPick) {
    draftTimer?.cancel();
    setState(() {
      draftPicker = picker;
      draftChoices = choices;
      draftSubtitle = sub;
      draftOnPick = onPick;
      draftProgress = 1.0;
    });
    var left = 15.0;
    draftTimer = Timer.periodic(const Duration(milliseconds: 100), (t) {
      left -= 0.1;
      if (!mounted) { t.cancel(); return; }
      setState(() => draftProgress = (left / 15.0).clamp(0.0, 1.0));
      if (left <= 0) {
        t.cancel();
        final pick = choices[Random().nextInt(choices.length)].id;
        final fn = draftOnPick;
        setState(() => draftPicker = null);
        fn?.call(pick);
      }
    });
  }

  void _closeDraft() {
    draftTimer?.cancel();
    setState(() => draftPicker = null);
  }

  NativeRoomClient _ensureNet() {
    net?.close();
    net = NativeRoomClient(
      onMessage: (msg) {
        if (!mounted) return;
        final type = msg['type'];
        if (type == 'error') {
          setState(() => lobbyError = msg['message']?.toString() ?? 'Error');
        } else if (type == 'pub_joined') {
          setState(() => modal = null);
          engine.startPublicGame(
            localId: msg['id'].toString(),
            label: (msg['label'] ?? 'MEGA CITADEL').toString(),
            arenaId: (msg['arenaId'] ?? 'megacitadel').toString(),
          );
        } else if (type == 'pub_state') {
          engine.applyPublicState(msg);
        } else if (type == 'pub_evt') {
          engine.handlePublicEvent(msg);
        } else if (type == 'pub_draft') {
          final choices = (msg['choices'] as List<dynamic>).map((id) => cardMap[id.toString()]).whereType<PowerCard>().toList();
          _openDraft(
            BotEntity(id: net!.id ?? '', slot: 0, name: 'Respawn', color: const Color(0xFF2573F5), isBot: false, control: 'local'),
            choices,
            (msg['label'] ?? 'Pick a power to respawn').toString(),
            (cid) => net?.sendPubPick(cid),
          );
        } else if (type == 'room_update') {
          setState(() {
            modal = 'room';
            lobbyCode = (msg['code'] ?? '----').toString();
            lobbyPlayers = (msg['players'] as List<dynamic>).cast<Map<String, dynamic>>();
            lobbyStatus = lobbyPlayers.length < 2 ? 'Share code to invite friends…' : '${lobbyPlayers.length} players ready!';
          });
        } else if (type == 'start_game') {
          setState(() => modal = null);
          engine.startNetworkGame(
            isHost: net!.isHost,
            localId: net!.id ?? '',
            roster: msg['players'] as List<dynamic>,
            settings: msg['settings'] as Map<String, dynamic>?,
          );
        } else if (type == 'remote_input') {
          engine.setRemoteInput(msg['from'].toString(), msg['input'] as Map<String, dynamic>);
        } else if (type == 'state') {
          engine.applyNetState(msg['state'] as Map<String, dynamic>);
        } else if (type == 'event') {
          engine.handleNetEvent(msg['event'] as Map<String, dynamic>);
        } else if (type == 'draft_start') {
          if (msg['pickerId'] == net!.id) {
            final choices = (msg['choices'] as List<dynamic>).map((id) => cardMap[id.toString()]).whereType<PowerCard>().toList();
            _openDraft(
              BotEntity(id: net!.id!, slot: 0, name: (msg['pickerName'] ?? 'You').toString(), color: const Color(0xFFFF5A3C), isBot: false, control: 'local'),
              choices,
              'Round lost — Pick a comeback power! (Winner cannot pick)',
              (cid) => net?.sendClientPick(cid),
            );
          }
        } else if (type == 'client_pick') {
          engine.pickCard(msg['from'].toString(), msg['cardId'].toString());
        }
      },
      onClose: () {
        if (!mounted) return;
        if (engine.mode != 'solo' && engine.mode != 'demo') {
          engine.showBanner('Disconnected', const Color(0xFFE53935));
        }
      },
    );
    return net!;
  }

  void _cycleTod() {
    const order = ['day', 'evening', 'night'];
    setState(() => engine.timeOfDay = order[(order.indexOf(engine.timeOfDay) + 1) % order.length]);
  }

  void _returnToMenu() {
    _closeDraft();
    net?.close();
    net = null;
    setState(() => modal = null);
    engine.startDemo();
    _refreshHealth();
  }

  Color get _panelBg => darkUi ? const Color(0xE010161F) : const Color(0xEBFAF7F1);
  Color get _ink => darkUi ? const Color(0xFFF1F5F9) : const Color(0xFF141C26);
  Color get _inkSoft => darkUi ? const Color(0xFF9FB0C4) : const Color(0xFF415063);
  Color get _chipBg => darkUi ? const Color(0x14FFFFFF) : const Color(0x12141C26);
  Color get _line => darkUi ? const Color(0x22FFFFFF) : const Color(0x22141C26);

  void _syncDesktopKeys() {
    double mx = 0, my = 0;
    if (pressedKeys.contains(LogicalKeyboardKey.keyA) || pressedKeys.contains(LogicalKeyboardKey.arrowLeft)) mx -= 1;
    if (pressedKeys.contains(LogicalKeyboardKey.keyD) || pressedKeys.contains(LogicalKeyboardKey.arrowRight)) mx += 1;
    if (pressedKeys.contains(LogicalKeyboardKey.keyW) || pressedKeys.contains(LogicalKeyboardKey.arrowUp)) my -= 1;
    if (pressedKeys.contains(LogicalKeyboardKey.keyS) || pressedKeys.contains(LogicalKeyboardKey.arrowDown)) my += 1;
    engine.moveX = mx;
    engine.moveY = my;
  }

  void _updateDesktopAim(Offset pos, Size size) {
    final arena = engine.arena;
    final fitX = size.width / (arena.isBig ? 28.0 : (arena.halfW * 2.28));
    final fitY = size.height / (arena.isBig ? 20.0 : (arena.halfD * 2.55));
    final scale = min(fitX, fitY);
    final me = engine.players.where((p) => (engine.mode == 'public_client' || engine.mode == 'net_client') ? p.id == engine.localNetId : p.control == 'local').firstOrNull;
    final bx = me != null ? me.x - engine.camX : 0.0;
    final bz = me != null ? me.z - engine.camZ : 0.0;
    final pScreen = Offset(size.width * 0.5 + bx * scale, size.height * 0.53 + bz * 0.78 * scale);
    final dx = pos.dx - pScreen.dx;
    final dy = (pos.dy - pScreen.dy) / 0.78;
    final len = sqrt(dx * dx + dy * dy);
    if (len > 4) {
      engine.aimX = dx / len;
      engine.aimY = dy / len;
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Scaffold(
      backgroundColor: const Color(0xFF101822),
      body: KeyboardListener(
        focusNode: focusNode,
        autofocus: true,
        onKeyEvent: (event) {
          if (modal != null) return;
          final key = event.logicalKey;
          if (event is KeyDownEvent) {
            pressedKeys.add(key);
            if ((key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.keyP) && engine.canPause) {
              engine.togglePause();
            } else if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.shiftLeft) {
              engine.dashQueued = true;
            } else if (draftPicker != null && draftOnPick != null) {
              if (key == LogicalKeyboardKey.digit1 && draftChoices.isNotEmpty) {
                final fn = draftOnPick!; final id = draftChoices[0].id; _closeDraft(); fn(id);
              } else if (key == LogicalKeyboardKey.digit2 && draftChoices.length > 1) {
                final fn = draftOnPick!; final id = draftChoices[1].id; _closeDraft(); fn(id);
              } else if (key == LogicalKeyboardKey.digit3 && draftChoices.length > 2) {
                final fn = draftOnPick!; final id = draftChoices[2].id; _closeDraft(); fn(id);
              }
            }
          } else if (event is KeyUpEvent) {
            pressedKeys.remove(key);
          }
          if (isDesktop) _syncDesktopKeys();
        },
        child: MouseRegion(
          onHover: (e) {
            if (isDesktop && engine.phase == 'playing') {
              _updateDesktopAim(e.localPosition, size);
            }
          },
          child: Listener(
            onPointerDown: (e) {
              if (isDesktop && engine.phase == 'playing' && draftPicker == null && !engine.paused && modal == null) {
                mouseDown = true;
                _updateDesktopAim(e.localPosition, size);
                engine.aimActive = true;
              }
            },
            onPointerMove: (e) {
              if (isDesktop && mouseDown && engine.phase == 'playing') {
                _updateDesktopAim(e.localPosition, size);
              }
            },
            onPointerUp: (_) {
              if (isDesktop) {
                mouseDown = false;
                engine.aimActive = false;
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Live 3D-Projected Native Arena Canvas
                CustomPaint(painter: ArenaPainter(engine), child: const SizedBox.expand()),

                // Animated State Layer (HUD, Touch Sticks, Overlays)
                AnimatedBuilder(
                  animation: engine,
                  builder: (_, __) {
                    final inGame = engine.phase != 'menu';
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        if (inGame) _buildHud(),
                        if (!isDesktop && inGame && draftPicker == null && !engine.paused && engine.phase != 'gameover') _buildTouchControls(),
                        if (engine.bannerText != null && inGame) _buildBanner(),
                        if (engine.phase == 'menu' && modal == null) _buildTitleMenu(),
                        if (modal != null) _buildLobbyModal(),
                        if (draftPicker != null) _buildDraftOverlay(),
                        if (engine.paused) _buildPauseOverlay(),
                        if (engine.phase == 'gameover' && engine.matchWinner != null) _buildGameOver(),
                        _buildUtilityBar(inGame),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUtilityBar(bool inGame) {
    return Positioned(
      top: 10,
      right: 12,
      child: Row(
        children: [
          _utilBtn(engine.timeOfDay.toUpperCase(), _cycleTod, mono: true),
          const SizedBox(width: 6),
          _utilBtn(darkUi ? '☀' : '🌙', () => setState(() => darkUi = !darkUi)),
          if (inGame && engine.canPause) ...[
            const SizedBox(width: 6),
            _utilBtn(engine.paused ? '▶' : '⏸', () => engine.togglePause()),
          ],
          if (inGame) ...[
            const SizedBox(width: 6),
            _utilBtn('≡', _returnToMenu),
          ],
        ],
      ),
    );
  }

  Widget _utilBtn(String label, VoidCallback onTap, {bool mono = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 36,
        padding: EdgeInsets.symmetric(horizontal: mono ? 10 : 11),
        decoration: BoxDecoration(
          color: const Color(0xBB10161F),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white24),
        ),
        alignment: Alignment.center,
        child: Text(label, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: mono ? 10 : 14)),
      ),
    );
  }

  Widget _buildTitleMenu() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Container(
          width: 340,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _panelBg,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _line, width: 1.4),
            boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 28, offset: Offset(0, 12))],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('RIGGED', style: TextStyle(fontSize: 38, fontWeight: FontWeight.w900, letterSpacing: -1.8, color: _ink, height: 0.95)),
                    const SizedBox(width: 6),
                    Container(
                      margin: const EdgeInsets.only(top: 2),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xFFFF5A3C), borderRadius: BorderRadius.circular(8)),
                      child: const Text('3D', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('Native Edition · 38 powers · 9 arenas · Loser drafts', style: TextStyle(color: _inkSoft, fontSize: 11.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                _menuBtn('Public Online', 'Mega Citadel · ${open12Count + duel6Count} online', const Color(0xFF2573F5), Colors.white, () {
                  _refreshHealth();
                  setState(() { modal = 'public'; lobbyError = null; });
                }),
                const SizedBox(height: 8),
                _menuBtn('Play Solo', 'vs Smart AI Bots', const Color(0xFFFF5A3C), Colors.white, () => engine.startSolo()),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: _ghostBtn('Create Room', () => setState(() { modal = 'create'; lobbyError = null; }))),
                    const SizedBox(width: 8),
                    Expanded(child: _ghostBtn('Join Code', () => setState(() { modal = 'join'; lobbyError = null; }))),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _rulePill('MODE', '${engine.playerCount}P', () {
                      setState(() => engine.playerCount = engine.playerCount >= 4 ? 2 : engine.playerCount + 1);
                    }),
                    _rulePill('MAP', engine.selectedArena.toUpperCase(), () {
                      const opts = ['rotate', ...arenaList];
                      setState(() => engine.selectedArena = opts[(opts.indexOf(engine.selectedArena) + 1) % opts.length]);
                    }),
                    _rulePill('WINS', '${engine.winsToWin}', () {
                      const opts = [3, 5, 7];
                      setState(() => engine.winsToWin = opts[(opts.indexOf(engine.winsToWin) + 1) % opts.length]);
                    }),
                    _rulePill('AI', engine.difficulty.toUpperCase(), () {
                      const opts = ['easy', 'normal', 'hard'];
                      setState(() => engine.difficulty = opts[(opts.indexOf(engine.difficulty) + 1) % opts.length]);
                    }),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _menuBtn(String title, String sub, Color bg, Color fg, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(13),
          boxShadow: [BoxShadow(color: bg.withValues(alpha: 0.4), blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: Column(
          children: [
            Text(title, style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w800)),
            Text(sub, style: TextStyle(color: fg.withValues(alpha: 0.85), fontSize: 10.5)),
          ],
        ),
      ),
    );
  }

  Widget _ghostBtn(String title, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(color: _chipBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: _line)),
        alignment: Alignment.center,
        child: Text(title, style: TextStyle(color: _ink, fontSize: 13, fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _rulePill(String label, String val, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: _chipBg, borderRadius: BorderRadius.circular(10), border: Border.all(color: _line)),
        child: Text('$label: $val', style: TextStyle(color: _ink, fontSize: 10.5, fontWeight: FontWeight.w800)),
      ),
    );
  }

  Widget _buildHud() {
    final isPub = engine.mode == 'public_client';
    final secs = engine.roundTimer.ceil();
    return Stack(
      children: [
        // Top-left player cards
        Positioned(
          top: 10,
          left: 12,
          right: 170,
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: (isPub ? engine.players.where((p) => p.id == engine.localNetId).toList() : engine.players).map((p) {
              return Container(
                width: 146,
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: Color(p.alive ? 0xCC10161F : 0x7710161F),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Row(
                            children: [
                              Container(width: 9, height: 9, decoration: BoxDecoration(color: p.color, borderRadius: BorderRadius.circular(3))),
                              const SizedBox(width: 5),
                              Flexible(child: Text(p.name, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700))),
                            ],
                          ),
                        ),
                        if (isPub)
                          Text('${p.kills} KO', style: const TextStyle(color: Color(0xFFFFD166), fontSize: 10, fontWeight: FontWeight.w800))
                        else
                          Row(
                            children: List.generate(engine.winsToWin, (i) => Container(
                              width: 6, height: 6, margin: const EdgeInsets.only(left: 2),
                              decoration: BoxDecoration(shape: BoxShape.circle, color: i < p.wins ? const Color(0xFFF4A623) : Colors.white24),
                            )),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: (p.hp / max(1, p.maxHp)).clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: Colors.white12,
                        valueColor: AlwaysStoppedAnimation(p.color),
                      ),
                    ),
                    if (p.cards.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 3,
                        children: p.cards.toSet().take(6).map((cid) {
                          final c = cardMap[cid];
                          if (c == null) return const SizedBox.shrink();
                          return Container(
                            width: 16, height: 16,
                            decoration: BoxDecoration(color: c.color.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(4), border: Border.all(color: c.color)),
                            child: Icon(c.icon, size: 10, color: Colors.white),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              );
            }).toList(),
          ),
        ),

        // Top-center round pill & timer
        Positioned(
          top: 10,
          left: 0,
          right: 0,
          child: Center(
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: const Color(0xBB10161F), borderRadius: BorderRadius.circular(99)),
                  child: Text(
                    isPub ? 'PUBLIC · ${engine.arena.name}' : 'R${engine.round} · ${engine.arena.name}',
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.8),
                  ),
                ),
                Text(
                  isPub ? '${engine.players.length} LIVE' : '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}',
                  style: TextStyle(color: (!isPub && secs <= 15) ? const Color(0xFFFF6B4A) : Colors.white, fontSize: 20, fontWeight: FontWeight.w900, shadows: const [Shadow(color: Colors.black54, blurRadius: 8)]),
                ),
              ],
            ),
          ),
        ),

        // Public Radar Minimap
        if (isPub)
          Positioned(
            right: 12,
            top: 56,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(color: const Color(0xCC0E141D), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white24)),
                  child: CustomPaint(painter: RadarPainter(engine), size: const Size(116, 84)),
                ),
                const SizedBox(height: 4),
                Container(
                  width: 124,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: const Color(0xCC10161F), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white12)),
                  child: Column(
                    children: (List<BotEntity>.from(engine.players)..sort((a, b) => b.kills.compareTo(a.kills))).take(4).map((p) => Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(child: Text(p.name, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.id == engine.localNetId ? const Color(0xFFFFD166) : Colors.white, fontSize: 10, fontWeight: FontWeight.w700))),
                        Text('${p.kills}', style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800)),
                      ],
                    )).toList(),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildBanner() {
    return Positioned(
      top: 92,
      left: 0,
      right: 0,
      child: Center(
        child: Text(
          engine.bannerText!,
          style: TextStyle(
            color: engine.bannerColor,
            fontSize: 32,
            fontWeight: FontWeight.w900,
            letterSpacing: -1,
            shadows: const [Shadow(color: Colors.black87, blurRadius: 8, offset: Offset(0, 3))],
          ),
        ),
      ),
    );
  }

  Widget _buildTouchControls() {
    return Stack(
      children: [
        // Left Move Joystick
        Positioned(
          left: 18,
          bottom: 18,
          child: Listener(
            onPointerDown: (e) {
              movePtr = e.pointer;
              moveOrigin = e.localPosition;
              _updateMoveStick(e.localPosition);
            },
            onPointerMove: (e) { if (e.pointer == movePtr) _updateMoveStick(e.localPosition); },
            onPointerUp: (e) {
              if (e.pointer == movePtr) {
                movePtr = null;
                setState(() => moveKnob = Offset.zero);
                engine.moveX = 0; engine.moveY = 0;
              }
            },
            onPointerCancel: (e) {
              if (e.pointer == movePtr) {
                movePtr = null;
                setState(() => moveKnob = Offset.zero);
                engine.moveX = 0; engine.moveY = 0;
              }
            },
            child: Container(
              width: 120, height: 120,
              decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0x4410161F), border: Border.all(color: Colors.white38, width: 2)),
              alignment: Alignment.center,
              child: Transform.translate(
                offset: moveKnob,
                child: Container(width: 48, height: 48, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xDDFAF7F1))),
              ),
            ),
          ),
        ),
        // Right Aim & Auto-Fire Joystick
        Positioned(
          right: 18,
          bottom: 18,
          child: Listener(
            onPointerDown: (e) {
              aimPtr = e.pointer;
              aimOrigin = e.localPosition;
              _updateAimStick(e.localPosition);
            },
            onPointerMove: (e) { if (e.pointer == aimPtr) _updateAimStick(e.localPosition); },
            onPointerUp: (e) {
              if (e.pointer == aimPtr) {
                aimPtr = null;
                setState(() => aimKnob = Offset.zero);
                engine.aimActive = false;
              }
            },
            onPointerCancel: (e) {
              if (e.pointer == aimPtr) {
                aimPtr = null;
                setState(() => aimKnob = Offset.zero);
                engine.aimActive = false;
              }
            },
            child: Container(
              width: 120, height: 120,
              decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0x4410161F), border: Border.all(color: Colors.white38, width: 2)),
              alignment: Alignment.center,
              child: Transform.translate(
                offset: aimKnob,
                child: Container(width: 48, height: 48, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xDDFF5A3C))),
              ),
            ),
          ),
        ),
        // Dash Button
        Positioned(
          right: 150,
          bottom: 34,
          child: GestureDetector(
            onTapDown: (_) => engine.dashQueued = true,
            child: Container(
              width: 64, height: 64,
              decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xEEFF5A3C), border: Border.all(color: Colors.white70, width: 2), boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 8)]),
              alignment: Alignment.center,
              child: const Text('DASH', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
            ),
          ),
        ),
      ],
    );
  }

  void _updateMoveStick(Offset pos) {
    final center = const Offset(60, 60);
    var delta = pos - center;
    final d = delta.distance;
    const maxR = 36.0;
    if (d > maxR) delta = delta * (maxR / d);
    setState(() => moveKnob = delta);
    engine.moveX = delta.dx / maxR;
    engine.moveY = delta.dy / maxR;
  }

  void _updateAimStick(Offset pos) {
    final center = const Offset(60, 60);
    var delta = pos - center;
    final d = delta.distance;
    const maxR = 36.0;
    if (d > maxR) delta = delta * (maxR / d);
    setState(() => aimKnob = delta);
    engine.aimX = delta.dx / maxR;
    engine.aimY = delta.dy / maxR;
    engine.aimActive = d > 6;
  }

  Widget _buildLobbyModal() {
    return Container(
      color: const Color(0xAA0A1018),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      child: Container(
        width: 460,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: _panelBg, borderRadius: BorderRadius.circular(22), border: Border.all(color: _line)),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    modal == 'create' ? 'Host Private Room' : modal == 'join' ? 'Join Private Room' : modal == 'public' ? 'Public Online Arena' : 'Room $lobbyCode',
                    style: TextStyle(color: _ink, fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  _utilBtn('✕', () { net?.close(); setState(() => modal = null); }),
                ],
              ),
              const SizedBox(height: 12),
              if (modal == 'create' || modal == 'join' || modal == 'public') ...[
                TextField(
                  controller: nameCtrl,
                  style: TextStyle(color: _ink, fontWeight: FontWeight.w700),
                  decoration: _inputDeco('Your player name'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: serverCtrl,
                  style: TextStyle(color: _inkSoft, fontSize: 12),
                  onChanged: (v) => serverUrl = v,
                  decoration: _inputDeco('Server (default online; or http://192.168.x.x:8080 for LAN)'),
                ),
                const SizedBox(height: 10),
              ],
              if (modal == 'create')
                _menuBtn('Create Private Room', 'Up to 4 players · 4-letter code', const Color(0xFFFF5A3C), Colors.white, () async {
                  final n = nameCtrl.text.trim().isEmpty ? 'Host' : nameCtrl.text.trim();
                  savedName = n;
                  engine.playerName = n;
                  try {
                    final c = _ensureNet();
                    await c.connect(serverCtrl.text);
                    c.createRoom(n, {'winsToWin': engine.winsToWin, 'arena': engine.selectedArena, 'timeOfDay': engine.timeOfDay});
                  } catch (e) { setState(() => lobbyError = 'Could not connect to server: $e'); }
                }),
              if (modal == 'join') ...[
                TextField(
                  controller: codeCtrl,
                  textCapitalization: TextCapitalization.characters,
                  maxLength: 4,
                  style: TextStyle(color: _ink, fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 6),
                  decoration: _inputDeco('4-letter Room Code'),
                ),
                _menuBtn('Join Room', 'Enter code & join host', const Color(0xFF2573F5), Colors.white, () async {
                  final n = nameCtrl.text.trim().isEmpty ? 'Player' : nameCtrl.text.trim();
                  final code = codeCtrl.text.trim().toUpperCase();
                  if (code.length < 4) { setState(() => lobbyError = 'Enter 4-letter code.'); return; }
                  try {
                    final c = _ensureNet();
                    await c.connect(serverCtrl.text);
                    c.joinRoom(code, n);
                  } catch (e) { setState(() => lobbyError = 'Could not connect: $e'); }
                }),
              ],
              if (modal == 'public') ...[
                _menuBtn('Open Mega Citadel (Up to 12)', 'Live right now: $open12Count / 12 · Big Map', const Color(0xFF2573F5), Colors.white, () async {
                  final n = nameCtrl.text.trim().isEmpty ? 'Player' : nameCtrl.text.trim();
                  try {
                    final c = _ensureNet();
                    await c.connect(serverCtrl.text);
                    c.joinPublic('open12', n);
                  } catch (e) { setState(() => lobbyError = 'Could not connect: $e'); }
                }),
                const SizedBox(height: 8),
                _menuBtn('Limited Arena (Max 6)', 'Live right now: $duel6Count / 6 · Big Map', const Color(0xFF14B375), Colors.white, () async {
                  final n = nameCtrl.text.trim().isEmpty ? 'Player' : nameCtrl.text.trim();
                  try {
                    final c = _ensureNet();
                    await c.connect(serverCtrl.text);
                    c.joinPublic('duel6', n);
                  } catch (e) { setState(() => lobbyError = 'Could not connect: $e'); }
                }),
              ],
              if (modal == 'room') ...[
                Center(child: Text(lobbyCode, style: TextStyle(color: _ink, fontSize: 36, fontWeight: FontWeight.w900, letterSpacing: 8))),
                const SizedBox(height: 8),
                ...lobbyPlayers.map((p) => Container(
                  margin: const EdgeInsets.only(bottom: 5),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: _chipBg, borderRadius: BorderRadius.circular(10)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text((p['name'] ?? '').toString(), style: TextStyle(color: _ink, fontWeight: FontWeight.w700)),
                      Text(p['isHost'] == true ? 'HOST' : 'READY', style: TextStyle(color: _inkSoft, fontSize: 11)),
                    ],
                  ),
                )),
                const SizedBox(height: 8),
                Text(lobbyStatus, style: TextStyle(color: _inkSoft, fontSize: 12), textAlign: TextAlign.center),
                if (net?.isHost == true) ...[
                  const SizedBox(height: 8),
                  _menuBtn('Start Match', 'Launch with ${lobbyPlayers.length} players', const Color(0xFFFF5A3C), Colors.white, () {
                    if (lobbyPlayers.length >= 2) {
                      net?.startGame({'winsToWin': engine.winsToWin, 'arena': engine.selectedArena, 'timeOfDay': engine.timeOfDay});
                    }
                  }),
                ],
              ],
              if (lobbyError != null) ...[
                const SizedBox(height: 8),
                Text(lobbyError!, style: const TextStyle(color: Color(0xFFFF6B6B), fontSize: 12, fontWeight: FontWeight.w600)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDeco(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: _inkSoft.withValues(alpha: 0.7)),
    filled: true,
    fillColor: _chipBg,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _line)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _line)),
  );

  Widget _buildDraftOverlay() {
    return Container(
      color: const Color(0xCC0A1018),
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: draftPicker!.color, borderRadius: BorderRadius.circular(99)),
            child: Text(draftPicker!.name.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(height: 6),
          Text(draftSubtitle, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800), textAlign: TextAlign.center),
          const SizedBox(height: 14),
          Row(
            children: draftChoices.map((c) {
              final cat = cardCategories[c.category]!;
              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    final fn = draftOnPick;
                    _closeDraft();
                    fn?.call(c.id);
                  },
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: darkUi ? const Color(0xFF1B2533) : const Color(0xFFFAF7F1),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: c.rarity == 'mythic' ? const Color(0xFFF4A623) : c.rarity == 'rare' ? const Color(0xFF2573F5) : _line,
                        width: 2,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: cat.color, borderRadius: BorderRadius.circular(99)), child: Text(cat.label, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900))),
                            Text(c.rarity.toUpperCase(), style: TextStyle(color: c.rarity == 'mythic' ? const Color(0xFFFBBF24) : _inkSoft, fontSize: 9, fontWeight: FontWeight.w800)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(width: 40, height: 40, decoration: BoxDecoration(color: c.color, borderRadius: BorderRadius.circular(12)), child: Icon(c.icon, color: Colors.white, size: 22)),
                        const SizedBox(height: 8),
                        Text(c.name, style: TextStyle(color: _ink, fontSize: 15, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        Text(c.desc, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: _inkSoft, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 300,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(value: draftProgress, minHeight: 6, backgroundColor: Colors.white24, valueColor: const AlwaysStoppedAnimation(Color(0xFFF4A623))),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPauseOverlay() {
    return Container(
      color: const Color(0xAA0A1018),
      alignment: Alignment.center,
      child: Container(
        width: 300,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: _panelBg, borderRadius: BorderRadius.circular(22), border: Border.all(color: _line)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: Text('GAME PAUSED', style: TextStyle(color: _ink, fontSize: 22, fontWeight: FontWeight.w900))),
            const SizedBox(height: 14),
            _menuBtn('Resume Match', 'Continue fighting', const Color(0xFFFF5A3C), Colors.white, () => engine.setPaused(false)),
            const SizedBox(height: 8),
            _ghostBtn('Restart Match', () => engine.startSolo()),
            const SizedBox(height: 8),
            _ghostBtn('Main Menu', _returnToMenu),
          ],
        ),
      ),
    );
  }

  Widget _buildGameOver() {
    final w = engine.matchWinner!;
    return Container(
      color: const Color(0xBB0A1018),
      alignment: Alignment.center,
      child: Container(
        width: 340,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: _panelBg, borderRadius: BorderRadius.circular(22), border: Border.all(color: _line)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), decoration: BoxDecoration(color: w.color, borderRadius: BorderRadius.circular(99)), child: const Text('CHAMPION', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)))),
            const SizedBox(height: 8),
            Center(child: Text('${w.name} Wins!', style: TextStyle(color: _ink, fontSize: 28, fontWeight: FontWeight.w900))),
            const SizedBox(height: 12),
            Text('Rounds: ${w.wins} · Powers: ${w.cards.length} · Max Hit: ${engine.biggestHit}', textAlign: TextAlign.center, style: TextStyle(color: _inkSoft, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            _menuBtn('Rematch', 'Play again', const Color(0xFFFF5A3C), Colors.white, () => engine.startSolo()),
            const SizedBox(height: 8),
            _ghostBtn('Main Menu', _returnToMenu),
          ],
        ),
      ),
    );
  }
}
