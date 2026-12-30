import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui';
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

  // Touch joystick & open-screen look swipe tracking
  int? movePtr;
  Offset moveOrigin = Offset.zero;
  Offset moveKnob = Offset.zero;
  int? aimPtr;
  Offset aimOrigin = Offset.zero;
  Offset aimKnob = Offset.zero;
  int? lookPtr;
  Offset? lastLookPos;

  // Desktop keyboard + mouse + custom cursor / Win32 360° pointer lock state
  static const MethodChannel _cursorChannel = MethodChannel('rigged3d/cursor_lock');
  final Set<LogicalKeyboardKey> pressedKeys = {};
  final FocusNode focusNode = FocusNode();
  bool mouseDown = false;
  Offset? lastMousePos;
  final ValueNotifier<Offset?> _cursorPosN = ValueNotifier<Offset?>(null);
  bool nativeCursorLocked = false;
  bool _lastWantCursorLock = false;

  final nameCtrl = TextEditingController();
  final codeCtrl = TextEditingController();
  final serverCtrl = TextEditingController(text: defaultServerBase);

  Future<void> _setNativeCursorLock(bool wantLock) async {
    if (!Platform.isWindows) {
      nativeCursorLocked = false;
      return;
    }
    try {
      final res = await _cursorChannel.invokeMethod<bool>('setLock', wantLock);
      nativeCursorLocked = res == true;
    } on MissingPluginException {
      nativeCursorLocked = false;
    } on PlatformException {
      nativeCursorLocked = false;
    }
  }

  void _syncNativeCursorLock(bool wantLock) {
    if (!isDesktop) return;
    if (wantLock == _lastWantCursorLock) return;
    _lastWantCursorLock = wantLock;
    _setNativeCursorLock(wantLock);
  }

  @override
  void initState() {
    super.initState();
    engine = RiggedNativeEngine();
    if (isDesktop && Platform.isWindows) {
      _cursorChannel.setMethodCallHandler((call) async {
        if (call.method == 'onMouseDelta') {
          final args = call.arguments as Map<dynamic, dynamic>?;
          if (args != null) {
            final dx = (args['dx'] as num?)?.toDouble() ?? 0.0;
            final dy = (args['dy'] as num?)?.toDouble() ?? 0.0;
            if ((engine.phase == 'playing' || engine.phase == 'countdown') &&
                draftPicker == null &&
                !engine.paused &&
                modal == null) {
              engine.addLookDelta(dx, dy);
            }
          }
        } else if (call.method == 'onLockChanged') {
          nativeCursorLocked = call.arguments == true;
          _lastWantCursorLock = nativeCursorLocked;
        }
      });
    }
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
    _setNativeCursorLock(false);
    _cursorPosN.dispose();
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
    engine.keyQ = pressedKeys.contains(LogicalKeyboardKey.keyQ);
    engine.keyE = pressedKeys.contains(LogicalKeyboardKey.keyE);
  }

  void _updateDesktopAim(Offset pos, Size size) {
    if (engine.cameraMode == 'tpp' || engine.cameraMode == 'fpp') {
      if (nativeCursorLocked) {
        // Win32 WM_INPUT already delivers exact raw hardware (dx, dy) deltas!
        lastMousePos = null;
        return;
      }
      if (lastMousePos != null) {
        final dx = pos.dx - lastMousePos!.dx;
        final dy = pos.dy - lastMousePos!.dy;
        if (dx.abs() < 160 && dy.abs() < 160) {
          engine.addLookDelta(dx, dy);
        }
      }
      lastMousePos = pos;
      return;
    }
    lastMousePos = null;
    final hit = ArenaPainter.unprojectAim(engine, size, pos);
    if (hit == null) return;
    final me = engine.localPlayerEntity;
    final px = me != null ? me.x : 0.0;
    final pz = me != null ? me.z : 0.0;
    final dx = hit.dx - px;
    final dz = hit.dy - pz;
    final len = sqrt(dx * dx + dz * dz);
    if (len > 0.1) {
      engine.aimX = dx / len;
      engine.aimY = dz / len;
    }
  }

  Widget _buildCrosshair() {
    return IgnorePointer(
      child: Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(width: 2, height: 10, margin: const EdgeInsets.only(bottom: 16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(1), boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 2)])),
              Container(width: 2, height: 10, margin: const EdgeInsets.only(top: 16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(1), boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 2)])),
              Container(width: 10, height: 2, margin: const EdgeInsets.only(right: 16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(1), boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 2)])),
              Container(width: 10, height: 2, margin: const EdgeInsets.only(left: 16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(1), boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 2)])),
              Container(width: 4, height: 4, decoration: const BoxDecoration(color: Color(0xFFFF5A3C), shape: BoxShape.circle)),
            ],
          ),
        ),
      ),
    );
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
            } else if (key == LogicalKeyboardKey.keyC && engine.phase != 'menu') {
              setState(() => engine.toggleCameraMode());
              lastMousePos = null;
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
          cursor: isDesktop ? SystemMouseCursors.none : MouseCursor.defer,
          onExit: (_) {
            lastMousePos = null;
            _cursorPosN.value = null;
            if (isDesktop) {
              mouseDown = false;
              engine.mouseFire = false;
            }
          },
          onHover: (e) {
            if (isDesktop) _cursorPosN.value = e.localPosition;
            if (isDesktop && (engine.phase == 'playing' || engine.phase == 'countdown') && draftPicker == null && !engine.paused && modal == null) {
              _updateDesktopAim(e.localPosition, size);
            } else {
              lastMousePos = null;
            }
          },
          child: Listener(
            onPointerDown: (e) {
              if (isDesktop && e.kind == PointerDeviceKind.mouse) {
                _cursorPosN.value = e.localPosition;
                if ((engine.phase == 'playing' || engine.phase == 'countdown') && draftPicker == null && !engine.paused && modal == null) {
                  mouseDown = true;
                  if ((engine.cameraMode == 'tpp' || engine.cameraMode == 'fpp') && !nativeCursorLocked) {
                    _lastWantCursorLock = true;
                    _setNativeCursorLock(true);
                  }
                  _updateDesktopAim(e.localPosition, size);
                  if (engine.phase == 'playing') engine.mouseFire = true;
                }
              }
            },
            onPointerMove: (e) {
              if (isDesktop && e.kind == PointerDeviceKind.mouse) {
                _cursorPosN.value = e.localPosition;
                if ((engine.phase == 'playing' || engine.phase == 'countdown') && draftPicker == null && !engine.paused && modal == null) {
                  _updateDesktopAim(e.localPosition, size);
                }
              }
            },
            onPointerUp: (e) {
              if (isDesktop && e.kind == PointerDeviceKind.mouse) {
                mouseDown = false;
                engine.mouseFire = false;
              }
            },
            onPointerCancel: (e) {
              if (isDesktop && e.kind == PointerDeviceKind.mouse) {
                mouseDown = false;
                engine.mouseFire = false;
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Live 3D-Projected Native Arena Canvas (with open-screen touch swipe look in FPP/TPP!)
                Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) {
                    if (e.kind == PointerDeviceKind.touch &&
                        lookPtr == null &&
                        e.pointer != movePtr &&
                        e.pointer != aimPtr &&
                        engine.phase != 'menu' &&
                        draftPicker == null &&
                        !engine.paused &&
                        modal == null &&
                        (engine.cameraMode == 'tpp' || engine.cameraMode == 'fpp')) {
                      lookPtr = e.pointer;
                      lastLookPos = e.localPosition;
                    }
                  },
                  onPointerMove: (e) {
                    if (e.pointer == lookPtr && lastLookPos != null) {
                      final dx = e.localPosition.dx - lastLookPos!.dx;
                      final dy = e.localPosition.dy - lastLookPos!.dy;
                      lastLookPos = e.localPosition;
                      engine.addTouchLookDelta(dx, dy);
                    }
                  },
                  onPointerUp: (e) {
                    if (e.pointer == lookPtr) {
                      lookPtr = null;
                      lastLookPos = null;
                    }
                  },
                  onPointerCancel: (e) {
                    if (e.pointer == lookPtr) {
                      lookPtr = null;
                      lastLookPos = null;
                    }
                  },
                  child: CustomPaint(painter: ArenaPainter(engine), child: const SizedBox.expand()),
                ),

                // Animated State Layer (HUD, Touch Sticks, Overlays)
                AnimatedBuilder(
                  animation: engine,
                  builder: (_, __) {
                    final inGame = engine.phase != 'menu';
                    final isActiveMatch = (engine.phase == 'playing' || engine.phase == 'countdown') &&
                        draftPicker == null &&
                        !engine.paused &&
                        modal == null &&
                        engine.phase != 'gameover';
                    final isFpMode = engine.cameraMode == 'tpp' || engine.cameraMode == 'fpp';
                    final showCross = isActiveMatch && isFpMode;
                    _syncNativeCursorLock(isActiveMatch && isFpMode);
                    final showCustomCursor = isDesktop && !(isActiveMatch && isFpMode);
                    final useArenaReticle = isActiveMatch && engine.cameraMode == 'arena';
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        if (showCross) _buildCrosshair(),
                        if (inGame) _buildHud(),
                        if (!isDesktop && inGame && draftPicker == null && !engine.paused && engine.phase != 'gameover') _buildTouchControls(),
                        if (engine.bannerText != null && inGame) _buildBanner(),
                        if (engine.phase == 'menu' && modal == null) _buildTitleMenu(),
                        if (modal != null) _buildLobbyModal(),
                        if (draftPicker != null) _buildDraftOverlay(),
                        if (engine.paused) _buildPauseOverlay(),
                        if (engine.phase == 'gameover' && engine.matchWinner != null) _buildGameOver(),
                        _buildUtilityBar(inGame),
                        if (showCustomCursor)
                          IgnorePointer(
                            child: ValueListenableBuilder<Offset?>(
                              valueListenable: _cursorPosN,
                              builder: (_, pos, __) {
                                if (pos == null) return const SizedBox.shrink();
                                return CustomPaint(
                                  painter: _CustomCursorPainter(
                                    pos: pos,
                                    darkUi: darkUi,
                                    reticle: useArenaReticle,
                                    pressed: mouseDown,
                                  ),
                                );
                              },
                            ),
                          ),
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

  Widget _glassBox({
    required Widget child,
    double radius = 26,
    double blur = 14,
    Color? color,
    Color? borderColor,
    double borderWidth = 1.5,
    EdgeInsetsGeometry? padding,
    List<BoxShadow>? boxShadow,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: color ?? _panelBg,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: borderColor ?? _line, width: borderWidth),
            boxShadow: boxShadow,
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _buildUtilityBar(bool inGame) {
    return Positioned(
      top: 14,
      right: 14,
      child: Row(
        children: [
          _utilBtn(engine.cameraMode.toUpperCase(), () => setState(() {
            engine.toggleCameraMode();
            lastMousePos = null;
          }), mono: true),
          const SizedBox(width: 7),
          _utilBtn(engine.timeOfDay.toUpperCase(), _cycleTod, mono: true),
          const SizedBox(width: 7),
          _utilBtn(darkUi ? '☀' : '☾', () => setState(() => darkUi = !darkUi)),
          if (inGame && engine.canPause) ...[
            const SizedBox(width: 7),
            _utilBtn(engine.paused ? '▶' : '⏸', () => engine.togglePause()),
          ],
          if (inGame) ...[
            const SizedBox(width: 7),
            _utilBtn('≡', _returnToMenu),
          ],
        ],
      ),
    );
  }

  Widget _utilBtn(String label, VoidCallback onTap, {bool mono = false}) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            constraints: const BoxConstraints(minWidth: 40),
            height: 40,
            padding: EdgeInsets.symmetric(horizontal: mono ? 11 : 12),
            decoration: BoxDecoration(
              color: const Color(0xB810161F),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0x38FFFFFF), width: 1.4),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                color: const Color(0xFFFAF7F1),
                fontWeight: FontWeight.w800,
                fontSize: mono ? 10.5 : 15,
                letterSpacing: mono ? 0.9 : 0,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTitleMenu() {
    final screenW = MediaQuery.of(context).size.width;
    final compact = screenW < 640;
    final modeLabel = engine.playerCount == 2
        ? '1v1 Duel'
        : engine.playerCount == 3
            ? '3-Way FFA'
            : '4-Way Chaos';
    final arenaLabel = engine.selectedArena == 'rotate'
        ? 'Rotate All (8)'
        : (arenaDefs[engine.selectedArena]?.name ?? engine.selectedArena);
    final diffLabel = engine.difficulty == 'easy'
        ? 'Easy'
        : engine.difficulty == 'hard'
            ? 'Hard'
            : 'Normal';
    final todLabel = engine.timeOfDay[0].toUpperCase() + engine.timeOfDay.substring(1);

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x280A101A), Color(0x610A101A)],
        ),
      ),
      alignment: compact ? Alignment.center : Alignment.centerLeft,
      padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 36, vertical: 18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 410),
        child: _glassBox(
          radius: 26,
          blur: 18,
          color: darkUi ? const Color(0xDC10161F) : const Color(0xE8F9F6EF),
          borderColor: darkUi ? const Color(0x24FFFFFF) : const Color(0xD9FFFFFF),
          borderWidth: 1.5,
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
          boxShadow: const [
            BoxShadow(color: Color(0x550A1018), blurRadius: 48, offset: Offset(0, 22)),
          ],
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.asset('assets/logo.png', width: compact ? 44 : 52, height: compact ? 44 : 52, fit: BoxFit.cover),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'RIGGED',
                      style: TextStyle(
                        fontSize: compact ? 38 : 44,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -2.2,
                        color: _ink,
                        height: 0.94,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Transform.rotate(
                      angle: 0.07,
                      child: Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF5A3C),
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: const [
                            BoxShadow(color: Color(0xFFD94025), offset: Offset(0, 4)),
                          ],
                        ),
                        child: const Text(
                          '3D',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '38 stacking powers · 9 arenas · Every round loser drafts a power.',
                  style: TextStyle(
                    color: _inkSoft,
                    fontSize: 13,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 16),
                _menuBtn(
                  'Public Online',
                  'Big Map · Mega Citadel (${open12Count + duel6Count} online)',
                  const Color(0xFF2573F5),
                  Colors.white,
                  () {
                    _refreshHealth();
                    setState(() { modal = 'public'; lobbyError = null; });
                  },
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF0EA5E9), Color(0xFF2573F5)],
                  ),
                  lipColor: const Color(0xFF1649A8),
                ),
                const SizedBox(height: 12),
                _menuBtn(
                  'Play Solo',
                  'vs AI Bots',
                  const Color(0xFFFF5A3C),
                  Colors.white,
                  () => engine.startSolo(),
                  lipColor: const Color(0xFFD94025),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _ghostBtn(
                        'Create Room',
                        () => setState(() { modal = 'create'; lobbyError = null; }),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: _ghostBtn(
                        'Join Code',
                        () => setState(() { modal = 'join'; lobbyError = null; }),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.only(top: 12),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: _line)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _ruleChip('MODE', modeLabel, () {
                              setState(() => engine.playerCount = engine.playerCount >= 4 ? 2 : engine.playerCount + 1);
                            }),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: _ruleChip('ARENA', arenaLabel, () {
                              const opts = ['rotate', ...arenaList];
                              setState(() => engine.selectedArena = opts[(opts.indexOf(engine.selectedArena) + 1) % opts.length]);
                            }),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          Expanded(
                            child: _ruleChip('FIRST TO', '${engine.winsToWin} Wins', () {
                              const opts = [3, 5, 7];
                              setState(() => engine.winsToWin = opts[(opts.indexOf(engine.winsToWin) + 1) % opts.length]);
                            }),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: _ruleChip('SKY / TIME', todLabel, _cycleTod),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          Expanded(
                            child: _ruleChip('BOT AI', diffLabel, () {
                              const opts = ['easy', 'normal', 'hard'];
                              setState(() => engine.difficulty = opts[(opts.indexOf(engine.difficulty) + 1) % opts.length]);
                            }),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: _ruleChip('CAMERA', engine.cameraMode.toUpperCase(), () {
                              setState(() => engine.toggleCameraMode());
                            }),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _menuBtn(
    String title,
    String sub,
    Color bg,
    Color fg,
    VoidCallback onTap, {
    Gradient? gradient,
    Color? lipColor,
  }) {
    final lip = lipColor ?? Color.lerp(bg, Colors.black, 0.34)!;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 18),
        decoration: BoxDecoration(
          color: gradient == null ? bg : null,
          gradient: gradient,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(color: lip, offset: const Offset(0, 5)),
            BoxShadow(color: bg.withValues(alpha: 0.34), blurRadius: 20, offset: const Offset(0, 10)),
          ],
        ),
        child: Column(
          children: [
            Text(
              title,
              style: TextStyle(color: fg, fontSize: 15.5, fontWeight: FontWeight.w800, letterSpacing: -0.2),
            ),
            const SizedBox(height: 1),
            Text(
              sub,
              style: TextStyle(color: fg.withValues(alpha: 0.86), fontSize: 10.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ghostBtn(String title, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
        decoration: BoxDecoration(
          color: _chipBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _line, width: 1.5),
          boxShadow: const [BoxShadow(color: Color(0x1A0F1723), blurRadius: 10, offset: Offset(0, 4))],
        ),
        alignment: Alignment.center,
        child: Text(title, style: TextStyle(color: _ink, fontSize: 13.5, fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _ruleChip(String label, String val, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: _chipBg,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: _inkSoft,
                      fontSize: 9.2,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    val,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _ink, fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
            Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: _inkSoft),
          ],
        ),
      ),
    );
  }

  Widget _buildHud() {
    final isPub = engine.mode == 'public_client';
    final secs = engine.roundTimer.ceil();
    final cardsList = isPub ? engine.players.where((p) => p.id == engine.localNetId).toList() : engine.players;
    return Stack(
      children: [
        // Top-left frosted glass player cards
        Positioned(
          top: 14,
          left: 14,
          right: 210,
          child: Wrap(
            spacing: 8,
            runSpacing: 7,
            crossAxisAlignment: WrapCrossAlignment.start,
            children: cardsList.map((p) {
              final counts = <String, int>{};
              for (final cid in p.cards) {
                counts[cid] = (counts[cid] ?? 0) + 1;
              }
              final isLocalCard = (engine.mode == 'public_client' || engine.mode == 'net_client')
                  ? p.id == engine.localNetId
                  : p.control == 'local';
              final maxDashes = max(1, p.stats.maxDashes);
              final dashReady = p.dashCharges > 0;
              final dashCdMax = max(0.2, p.stats.dashCooldown);
              final dashPct = dashReady ? 1.0 : (p.dashCd / dashCdMax).clamp(0.0, 1.0);
              final dashLeft = max(0.0, dashCdMax - p.dashCd);
              final cardWidget = Opacity(
                opacity: p.alive ? 1.0 : 0.48,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                    child: Container(
                      width: 170,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xCC10161F),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: const Color(0x24FFFFFF)),
                        boxShadow: const [BoxShadow(color: Color(0x3D000000), blurRadius: 16, offset: Offset(0, 6))],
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
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(color: p.color, borderRadius: BorderRadius.circular(3.5)),
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        p.name,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: Color(0xFFFAF7F1), fontSize: 12.5, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isPub)
                                Text('${p.kills} KO', style: const TextStyle(color: Color(0xFFFFD166), fontSize: 10.5, fontWeight: FontWeight.w800))
                              else
                                Row(
                                  children: List.generate(
                                    engine.winsToWin,
                                    (i) => Container(
                                      width: 7,
                                      height: 7,
                                      margin: const EdgeInsets.only(left: 3),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: i < p.wins ? const Color(0xFFF4A623) : const Color(0x33FFFFFF),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: (p.hp / max(1, p.maxHp)).clamp(0.0, 1.0),
                              minHeight: 7,
                              backgroundColor: const Color(0x24FFFFFF),
                              valueColor: AlwaysStoppedAnimation(p.color),
                            ),
                          ),
                          if (counts.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: counts.entries.take(7).map((entry) {
                                final c = cardMap[entry.key];
                                if (c == null) return const SizedBox.shrink();
                                return Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Container(
                                      width: 21,
                                      height: 21,
                                      decoration: BoxDecoration(
                                        color: c.color.withValues(alpha: 0.35),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: c.color.withValues(alpha: 0.85)),
                                      ),
                                      child: Icon(c.icon, size: 12, color: Colors.white),
                                    ),
                                    if (entry.value > 1)
                                      Positioned(
                                        right: -4,
                                        bottom: -4,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 3),
                                          decoration: BoxDecoration(color: const Color(0xFFF4A623), borderRadius: BorderRadius.circular(99)),
                                          child: Text('${entry.value}', style: const TextStyle(color: Color(0xFF141C26), fontSize: 8.5, fontWeight: FontWeight.w900)),
                                        ),
                                      ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
              if (!isLocalCard) return cardWidget;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  cardWidget,
                  const SizedBox(height: 5),
                  Container(
                    width: 170,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: const Color(0xCC10161F),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: dashReady ? const Color(0x6638BDF8) : const Color(0x28FFFFFF)),
                    ),
                    child: Row(
                      children: [
                        const Text('⚡', style: TextStyle(fontSize: 9, color: Color(0xFF38BDF8))),
                        const SizedBox(width: 5),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: dashPct,
                              minHeight: 4,
                              backgroundColor: const Color(0x24FFFFFF),
                              valueColor: AlwaysStoppedAnimation(dashReady ? const Color(0xFF38BDF8) : const Color(0xFFF59E0B)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          dashReady ? 'READY' : '${dashLeft.toStringAsFixed(1)}s',
                          style: TextStyle(
                            color: dashReady ? const Color(0xFF7DD3FC) : const Color(0xFFFCD34D),
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Row(
                          children: List.generate(
                            maxDashes,
                            (i) => Container(
                              width: 5,
                              height: 5,
                              margin: const EdgeInsets.only(left: 2),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: i < p.dashCharges ? const Color(0xFF38BDF8) : const Color(0x33FFFFFF),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),

        // Top-center round pill & crisp timer
        Positioned(
          top: 14,
          left: 0,
          right: 0,
          child: Center(
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3.5),
                      decoration: BoxDecoration(color: const Color(0xC210161F), borderRadius: BorderRadius.circular(99)),
                      child: Text(
                        isPub ? 'PUBLIC  ·  ${engine.arena.name}' : 'R${engine.round}  ·  ${engine.arena.name}',
                        style: const TextStyle(color: Color(0xEBFAF7F1), fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.9),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isPub ? '${engine.players.length} LIVE' : '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}',
                  style: TextStyle(
                    color: (!isPub && secs <= 15) ? const Color(0xFFFF6B4A) : const Color(0xFFFAF7F1),
                    fontSize: 23,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                    shadows: const [Shadow(color: Color(0x99000000), blurRadius: 10, offset: Offset(0, 2))],
                  ),
                ),
              ],
            ),
          ),
        ),

        // Bottom-center desktop keyboard hint pill (exact Web style!)
        if (isDesktop && draftPicker == null && !engine.paused)
          Positioned(
            bottom: 14,
            left: 0,
            right: 0,
            child: Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(color: const Color(0xA610161F), borderRadius: BorderRadius.circular(99)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _keyHint('WASD', 'Move'),
                        const SizedBox(width: 12),
                        _keyHint('MOUSE', 'Aim / Shoot'),
                        const SizedBox(width: 12),
                        _keyHint('SPACE', 'Dash'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

        // Public Leaderboard + Radar Minimap (matching Web layout!)
        if (isPub) ...[
          Positioned(
            right: 14,
            top: 64,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Container(
                  width: 168,
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xC710161F),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0x24FFFFFF)),
                  ),
                  child: Column(
                    children: (List<BotEntity>.from(engine.players)..sort((a, b) => b.kills.compareTo(a.kills))).take(5).map((p) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Row(
                              children: [
                                Container(width: 7, height: 7, decoration: BoxDecoration(color: p.color, borderRadius: BorderRadius.circular(2))),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    p.name,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: p.id == engine.localNetId ? const Color(0xFFFFD166) : Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text('${p.kills}', style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    )).toList(),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 14,
            bottom: 14,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xD60E141D),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0x2EFFFFFF), width: 1.4),
                  ),
                  child: Column(
                    children: [
                      CustomPaint(painter: RadarPainter(engine), size: const Size(148, 106)),
                      const SizedBox(height: 3),
                      const Text('MEGA CITADEL', style: TextStyle(color: Color(0xA6FFFFFF), fontSize: 8.5, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _keyHint(String keyLabel, String action) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(5)),
          child: Text(keyLabel, style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(width: 5),
        Text(action, style: const TextStyle(color: Color(0xEBFAF7F1), fontSize: 11.5, fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _buildBanner() {
    return Positioned(
      top: 96,
      left: 0,
      right: 0,
      child: Center(
        child: Text(
          engine.bannerText!,
          style: TextStyle(
            color: engine.bannerColor,
            fontSize: 36,
            fontWeight: FontWeight.w900,
            letterSpacing: -1.4,
            shadows: const [
              Shadow(color: Color(0xD90A0E14), offset: Offset(0, 4)),
              Shadow(color: Color(0x88000000), blurRadius: 20, offset: Offset(0, 8)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTouchControls() {
    return Stack(
      children: [
        Positioned(
          left: 18,
          bottom: 20,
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
            child: ClipOval(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                child: Container(
                  width: 114,
                  height: 114,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0x5C10161F),
                    border: Border.all(color: const Color(0x66FFFFFF), width: 2),
                  ),
                  alignment: Alignment.center,
                  child: Transform.translate(
                    offset: moveKnob,
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xEBFAF7F1),
                        boxShadow: [BoxShadow(color: Color(0x4D000000), blurRadius: 12, offset: Offset(0, 4))],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 18,
          bottom: 20,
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
                engine.touchAimActive = false;
                engine.aimX = 0;
                engine.aimY = 0;
              }
            },
            onPointerCancel: (e) {
              if (e.pointer == aimPtr) {
                aimPtr = null;
                setState(() => aimKnob = Offset.zero);
                engine.aimActive = false;
                engine.touchAimActive = false;
                engine.aimX = 0;
                engine.aimY = 0;
              }
            },
            child: ClipOval(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                child: Container(
                  width: 114,
                  height: 114,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0x5C10161F),
                    border: Border.all(color: const Color(0x66FFFFFF), width: 2),
                  ),
                  alignment: Alignment.center,
                  child: Transform.translate(
                    offset: aimKnob,
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xEBFF5A3C),
                        boxShadow: [BoxShadow(color: Color(0x4D000000), blurRadius: 12, offset: Offset(0, 4))],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 148,
          bottom: 38,
          child: GestureDetector(
            onTapDown: (_) => engine.dashQueued = true,
            child: Container(
              width: 66,
              height: 66,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xE0FF5A3C),
                border: Border.all(color: const Color(0x8CFFFFFF), width: 2),
                boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 12, offset: Offset(0, 4))],
              ),
              alignment: Alignment.center,
              child: const Text('DASH', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: 0.5)),
            ),
          ),
        ),
      ],
    );
  }

  void _updateMoveStick(Offset pos) {
    const center = Offset(57, 57);
    var delta = pos - center;
    final d = delta.distance;
    const maxR = 34.0;
    if (d > maxR) delta = delta * (maxR / d);
    setState(() => moveKnob = delta);
    engine.moveX = delta.dx / maxR;
    engine.moveY = delta.dy / maxR;
  }

  void _updateAimStick(Offset pos) {
    const center = Offset(57, 57);
    var delta = pos - center;
    final d = delta.distance;
    const maxR = 34.0;
    if (d > maxR) delta = delta * (maxR / d);
    setState(() => aimKnob = delta);
    engine.aimX = delta.dx / maxR;
    engine.aimY = delta.dy / maxR;
    engine.aimActive = d > 6;
    engine.touchAimActive = d > 6;
  }

  Widget _buildLobbyModal() {
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
      child: Container(
        color: const Color(0xA30A1018),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(18),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: darkUi ? const Color(0xFF151D28) : const Color(0xFFFAF7F1),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: _line, width: 1.5),
              boxShadow: const [BoxShadow(color: Color(0x660A1018), blurRadius: 50, offset: Offset(0, 22))],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        modal == 'create'
                            ? 'Host Private Room'
                            : modal == 'join'
                                ? 'Join Private Room'
                                : modal == 'public'
                                    ? 'Public Online Arena'
                                    : 'Room $lobbyCode',
                        style: TextStyle(color: _ink, fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.5),
                      ),
                      GestureDetector(
                        onTap: () { net?.close(); setState(() => modal = null); },
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(color: _chipBg, borderRadius: BorderRadius.circular(11), border: Border.all(color: _line)),
                          alignment: Alignment.center,
                          child: Text('✕', style: TextStyle(color: _ink, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (modal == 'create' || modal == 'join' || modal == 'public') ...[
                    TextField(
                      controller: nameCtrl,
                      style: TextStyle(color: _ink, fontWeight: FontWeight.w700, fontSize: 15),
                      decoration: _inputDeco('Your player name (e.g. Aryan)'),
                    ),
                    const SizedBox(height: 9),
                    TextField(
                      controller: serverCtrl,
                      style: TextStyle(color: _inkSoft, fontSize: 12),
                      onChanged: (v) => serverUrl = v,
                      decoration: _inputDeco('Server URL (default online; or http://192.168.x.x:8080 for LAN)'),
                    ),
                    const SizedBox(height: 12),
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
                    }, lipColor: const Color(0xFFD94025)),
                  if (modal == 'join') ...[
                    TextField(
                      controller: codeCtrl,
                      textCapitalization: TextCapitalization.characters,
                      maxLength: 4,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _ink, fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 6),
                      decoration: _inputDeco('4-letter Room Code'),
                    ),
                    const SizedBox(height: 6),
                    _menuBtn('Join Room', 'Enter code & join host', const Color(0xFF2573F5), Colors.white, () async {
                      final n = nameCtrl.text.trim().isEmpty ? 'Player' : nameCtrl.text.trim();
                      final code = codeCtrl.text.trim().toUpperCase();
                      if (code.length < 4) { setState(() => lobbyError = 'Enter 4-letter code.'); return; }
                      try {
                        final c = _ensureNet();
                        await c.connect(serverCtrl.text);
                        c.joinRoom(code, n);
                      } catch (e) { setState(() => lobbyError = 'Could not connect: $e'); }
                    }, lipColor: const Color(0xFF1649A8)),
                  ],
                  if (modal == 'public') ...[
                    _pubRoomCard(
                      title: 'Open Mega Citadel',
                      subtitle: 'All players · Free-for-all chaos + AI fill',
                      cap: '$open12Count / 12',
                      onTap: () async {
                        final n = nameCtrl.text.trim().isEmpty ? 'Player' : nameCtrl.text.trim();
                        try {
                          final c = _ensureNet();
                          await c.connect(serverCtrl.text);
                          c.joinPublic('open12', n);
                        } catch (e) { setState(() => lobbyError = 'Could not connect: $e'); }
                      },
                    ),
                    const SizedBox(height: 9),
                    _pubRoomCard(
                      title: 'Limited Arena (Max 6)',
                      subtitle: 'Tighter public lobby · Mega Citadel map',
                      cap: '$duel6Count / 6',
                      badgeColor: const Color(0xFF14B375),
                      onTap: () async {
                        final n = nameCtrl.text.trim().isEmpty ? 'Player' : nameCtrl.text.trim();
                        try {
                          final c = _ensureNet();
                          await c.connect(serverCtrl.text);
                          c.joinPublic('duel6', n);
                        } catch (e) { setState(() => lobbyError = 'Could not connect: $e'); }
                      },
                    ),
                  ],
                  if (modal == 'room') ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(color: _chipBg, borderRadius: BorderRadius.circular(16)),
                      child: Column(
                        children: [
                          Text('ROOM CODE', style: TextStyle(color: _inkSoft, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
                          const SizedBox(height: 4),
                          Text(lobbyCode, style: TextStyle(color: _ink, fontSize: 36, fontWeight: FontWeight.w900, letterSpacing: 7)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...lobbyPlayers.map((p) => Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(color: _chipBg, borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text((p['name'] ?? '').toString(), style: TextStyle(color: _ink, fontWeight: FontWeight.w700)),
                          Text(p['isHost'] == true ? 'HOST' : 'READY', style: TextStyle(color: _inkSoft, fontSize: 11, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    )),
                    const SizedBox(height: 8),
                    Text(lobbyStatus, style: TextStyle(color: _inkSoft, fontSize: 12.5), textAlign: TextAlign.center),
                    if (net?.isHost == true) ...[
                      const SizedBox(height: 12),
                      _menuBtn('Start Match', 'Launch with ${lobbyPlayers.length} players', const Color(0xFFFF5A3C), Colors.white, () {
                        if (lobbyPlayers.length >= 2) {
                          net?.startGame({'winsToWin': engine.winsToWin, 'arena': engine.selectedArena, 'timeOfDay': engine.timeOfDay});
                        }
                      }, lipColor: const Color(0xFFD94025)),
                    ],
                  ],
                  if (lobbyError != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(color: const Color(0x20E53935), borderRadius: BorderRadius.circular(10)),
                      child: Text(lobbyError!, style: const TextStyle(color: Color(0xFFFF6B6B), fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _pubRoomCard({
    required String title,
    required String subtitle,
    required String cap,
    Color badgeColor = const Color(0xFF2573F5),
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: _chipBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _line, width: 1.5),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(color: _ink, fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(color: _inkSoft, fontSize: 12)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: badgeColor, borderRadius: BorderRadius.circular(99)),
              child: Text(cap, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDeco(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: _inkSoft.withValues(alpha: 0.72)),
    filled: true,
    fillColor: darkUi ? const Color(0xFF0F1620) : Colors.white,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _line, width: 1.8)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _line, width: 1.8)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFFF5A3C), width: 2)),
  );

  Widget _buildDraftOverlay() {
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 9, sigmaY: 9),
      child: Container(
        color: const Color(0xB80A1018),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(color: draftPicker!.color, borderRadius: BorderRadius.circular(99)),
                  child: Text(
                    draftPicker!.name.toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.1),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Pick a Comeback Power',
                  style: TextStyle(color: Color(0xFFFAF7F1), fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: -1.0),
                ),
                const SizedBox(height: 2),
                Text(
                  draftSubtitle,
                  style: const TextStyle(color: Color(0xCCFAF7F1), fontSize: 13, fontWeight: FontWeight.w500),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: draftChoices.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final c = entry.value;
                    final cat = cardCategories[c.category]!;
                    final isMythic = c.rarity == 'mythic';
                    final isRare = c.rarity == 'rare';
                    return Expanded(
                      child: GestureDetector(
                        onTap: () {
                          final fn = draftOnPick;
                          _closeDraft();
                          fn?.call(c.id);
                        },
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 7),
                          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                          decoration: BoxDecoration(
                            color: isMythic
                                ? null
                                : (darkUi ? const Color(0xFF1B2533) : const Color(0xFFFAF7F1)),
                            gradient: isMythic
                                ? LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: darkUi
                                        ? const [Color(0xFF272219), Color(0xFF1C2432)]
                                        : const [Color(0xFFFFFDF7), Color(0xFFFFF1D1)],
                                  )
                                : null,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: isMythic
                                  ? const Color(0xFFF4A623)
                                  : isRare
                                      ? const Color(0xFF2573F5)
                                      : _line,
                              width: 2,
                            ),
                            boxShadow: const [BoxShadow(color: Color(0x5C000000), blurRadius: 34, offset: Offset(0, 16))],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: Wrap(
                                      spacing: 5,
                                      runSpacing: 4,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                          decoration: BoxDecoration(color: cat.color, borderRadius: BorderRadius.circular(99)),
                                          child: Text(cat.label, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: isMythic
                                                ? const Color(0x40F4A623)
                                                : isRare
                                                    ? const Color(0x332573F5)
                                                    : _chipBg,
                                            borderRadius: BorderRadius.circular(99),
                                          ),
                                          child: Text(
                                            c.rarity.toUpperCase(),
                                            style: TextStyle(
                                              color: isMythic
                                                  ? (darkUi ? const Color(0xFFFBBF24) : const Color(0xFF9C6200))
                                                  : isRare
                                                      ? (darkUi ? const Color(0xFF60A5FA) : const Color(0xFF1A58C7))
                                                      : _inkSoft,
                                              fontSize: 9,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.6,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    width: 24,
                                    height: 24,
                                    decoration: BoxDecoration(color: _chipBg, borderRadius: BorderRadius.circular(7)),
                                    alignment: Alignment.center,
                                    child: Text('${idx + 1}', style: TextStyle(color: _ink, fontSize: 11, fontWeight: FontWeight.w800)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: c.color,
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: [BoxShadow(color: c.color.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 8))],
                                ),
                                child: Icon(c.icon, color: Colors.white, size: 26),
                              ),
                              const SizedBox(height: 10),
                              Text(c.name, style: TextStyle(color: _ink, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: -0.4)),
                              const SizedBox(height: 4),
                              Text(c.desc, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: _inkSoft, fontSize: 12.5, height: 1.38)),
                              if (c.tags.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 5,
                                  runSpacing: 5,
                                  children: c.tags.take(3).map((t) => Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(color: _chipBg, borderRadius: BorderRadius.circular(7)),
                                    child: Text(t, style: TextStyle(color: _ink, fontSize: 10, fontWeight: FontWeight.w700)),
                                  )).toList(),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: 380,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: draftProgress,
                      minHeight: 6,
                      backgroundColor: const Color(0x33FFFFFF),
                      valueColor: const AlwaysStoppedAnimation(Color(0xFFF4A623)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPauseOverlay() {
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
      child: Container(
        color: const Color(0xA30A1018),
        alignment: Alignment.center,
        child: Container(
          width: 340,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: darkUi ? const Color(0xFF151D28) : const Color(0xFFFAF7F1),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: _line, width: 1.5),
            boxShadow: const [BoxShadow(color: Color(0x660A1018), blurRadius: 50, offset: Offset(0, 22))],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: Text('Paused', style: TextStyle(color: _ink, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: -1.0))),
              const SizedBox(height: 4),
              Center(child: Text('Press Esc or P to resume', style: TextStyle(color: _inkSoft, fontSize: 12.5))),
              const SizedBox(height: 18),
              _menuBtn('Resume Match', 'Continue fighting', const Color(0xFFFF5A3C), Colors.white, () => engine.setPaused(false), lipColor: const Color(0xFFD94025)),
              const SizedBox(height: 10),
              _ghostBtn('Restart Match', () => engine.startSolo()),
              const SizedBox(height: 8),
              _ghostBtn('Main Menu', _returnToMenu),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGameOver() {
    final w = engine.matchWinner!;
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
      child: Container(
        color: const Color(0xA80A1018),
        alignment: Alignment.center,
        child: Container(
          width: 440,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: darkUi ? const Color(0xFF151D28) : const Color(0xFFFAF7F1),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: _line, width: 1.5),
            boxShadow: const [BoxShadow(color: Color(0x660A1018), blurRadius: 50, offset: Offset(0, 22))],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(color: const Color(0xFFF4A623), borderRadius: BorderRadius.circular(99)),
                  child: const Text('CHAMPION', style: TextStyle(color: Color(0xFF141C26), fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: 1.4)),
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: Text(
                  '${w.name} Wins!',
                  style: TextStyle(color: _ink, fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: -1.2),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: _statBox('${w.wins}', 'Rounds Won')),
                  const SizedBox(width: 10),
                  Expanded(child: _statBox('${w.cards.length}', 'Powers Drafted')),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _statBox('${engine.biggestHit}', 'Max Single Hit')),
                  const SizedBox(width: 10),
                  Expanded(child: _statBox(engine.arena.name, 'Final Arena')),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    flex: 13,
                    child: _menuBtn('Rematch', 'Play again', const Color(0xFFFF5A3C), Colors.white, () => engine.startSolo(), lipColor: const Color(0xFFD94025)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 10,
                    child: _ghostBtn('Main Menu', _returnToMenu),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statBox(String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(color: _chipBg, borderRadius: BorderRadius.circular(14)),
      child: Column(
        children: [
          Text(value, overflow: TextOverflow.ellipsis, style: TextStyle(color: _ink, fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: _inkSoft, fontSize: 11.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _CustomCursorPainter extends CustomPainter {
  final Offset pos;
  final bool darkUi;
  final bool reticle;
  final bool pressed;

  const _CustomCursorPainter({
    required this.pos,
    required this.darkUi,
    required this.reticle,
    required this.pressed,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (reticle) {
      final gap = pressed ? 3.5 : 5.5;
      final arm = pressed ? 7.0 : 8.5;
      final shadowPaint = Paint()
        ..color = Colors.black.withValues(alpha: 0.72)
        ..strokeWidth = 3.8
        ..strokeCap = StrokeCap.round;
      final tickPaint = Paint()
        ..color = Colors.white
        ..strokeWidth = 2.1
        ..strokeCap = StrokeCap.round;

      final lines = [
        [Offset(pos.dx, pos.dy - gap - arm), Offset(pos.dx, pos.dy - gap)],
        [Offset(pos.dx, pos.dy + gap), Offset(pos.dx, pos.dy + gap + arm)],
        [Offset(pos.dx - gap - arm, pos.dy), Offset(pos.dx - gap, pos.dy)],
        [Offset(pos.dx + gap, pos.dy), Offset(pos.dx + gap + arm, pos.dy)],
      ];
      for (final seg in lines) {
        canvas.drawLine(seg[0], seg[1], shadowPaint);
        canvas.drawLine(seg[0], seg[1], tickPaint);
      }
      canvas.drawCircle(
        pos,
        pressed ? 2.4 : 2.9,
        Paint()..color = const Color(0xFFFF5A3C),
      );
      canvas.drawCircle(
        pos,
        pressed ? 2.4 : 2.9,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
      return;
    }

    // Crisp geometric esports arrow pointer (Dark Mode: white fill, White Mode: obsidian fill + coral outline)
    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    if (pressed) canvas.scale(0.92);

    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(0, 21)
      ..lineTo(5.6, 15.8)
      ..lineTo(13.8, 15.8)
      ..close();

    canvas.drawPath(
      path.shift(const Offset(1.0, 1.8)),
      Paint()..color = Colors.black.withValues(alpha: darkUi ? 0.55 : 0.28),
    );
    canvas.drawPath(
      path,
      Paint()..color = darkUi ? const Color(0xFFFAF7F1) : const Color(0xFF141C26),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFFF5A3C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.65
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CustomCursorPainter oldDelegate) =>
      oldDelegate.pos != pos ||
      oldDelegate.darkUi != darkUi ||
      oldDelegate.reticle != reticle ||
      oldDelegate.pressed != pressed;
}
