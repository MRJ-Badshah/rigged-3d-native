import 'dart:math';
import 'package:flutter/material.dart';
import 'arenas.dart';
import 'cards.dart';

const List<Color> playerColors = [
  Color(0xFFFF5A3C), Color(0xFF2573F5), Color(0xFF14B375), Color(0xFFF4A623),
  Color(0xFFEC4899), Color(0xFF06B6D4), Color(0xFF84CC16), Color(0xFFF97316),
  Color(0xFFA855F7), Color(0xFFEAB308), Color(0xFF14B8A6), Color(0xFFEF4444),
];
const List<String> botColorNames = ['Coral', 'Cobalt', 'Mint', 'Amber'];

class BotEntity {
  String id;
  int slot;
  String name;
  Color color;
  bool isBot;
  String control; // 'local' | 'bot' | 'remote'
  List<String> cards;
  PowerStats stats;
  int wins = 0;
  int kills = 0;
  double hp = 100;
  double maxHp = 100;
  double aegis = 0;
  double aegisCd = 0;
  double regenTimer = 0;
  double x = 0, y = 0, z = 0;
  double vx = 0, vy = 0, vz = 0;
  double aimX = 0, aimZ = 1;
  bool alive = true;
  bool falling = false;
  double fireTimer = 0;
  int burstLeft = 0;
  double burstTimer = 0;
  int dashCharges = 1;
  double dashCd = 0;
  double dashActive = 0;
  double cloakTimer = 0;
  double slowTimer = 0;
  double shrinkTimer = 0;
  int shotCount = 0;
  int hitCount = 0;
  double hitFlash = 0;
  double recoil = 0;
  double walkPhase = 0;
  bool swapUsed = false;
  bool secondWindUsed = false;
  double iceDropTimer = 0;
  double invuln = 0;
  double shieldAngle = 0;
  double aiStrafeDir = 1;
  double aiStrafeTimer = 1;

  BotEntity({
    required this.id,
    required this.slot,
    required this.name,
    required this.color,
    required this.isBot,
    required this.control,
    List<String>? cards,
  })  : cards = cards != null ? List<String>.from(cards) : <String>[],
        stats = computeStats(cards ?? const []);
}

class BulletEntity {
  String ownerId;
  Color color;
  double x, z, vx, vz, scale, dmg, knockback;
  int bouncesLeft, pierceLeft, homing, chain;
  double bounceDmgBonus;
  bool splitShot, cluster, gravity, shrink, snare, poison, jackpot, bouncedOnce = false;
  double life;
  final Set<String> hitIds = {};

  BulletEntity({
    required this.ownerId,
    required this.color,
    required this.x,
    required this.z,
    required this.vx,
    required this.vz,
    this.scale = 1,
    this.dmg = 18,
    this.knockback = 11,
    this.bouncesLeft = 0,
    this.bounceDmgBonus = 0,
    this.pierceLeft = 0,
    this.homing = 0,
    this.chain = 0,
    this.splitShot = false,
    this.cluster = false,
    this.gravity = false,
    this.shrink = false,
    this.snare = false,
    this.poison = false,
    this.jackpot = false,
    this.life = 2.1,
  });
}

class ZoneEntity {
  String kind; // ice | fire | poison
  String ownerId;
  double x, z, r, life;
  ZoneEntity(this.kind, this.ownerId, this.x, this.z, this.r, this.life);
}

class MineEntity {
  String ownerId;
  Color color;
  double x, z, life, arm;
  MineEntity(this.ownerId, this.color, this.x, this.z, {this.life = 12, this.arm = 0.7});
}

class TurretEntity {
  String ownerId;
  Color color;
  double x, z, life, fireTimer, angle;
  TurretEntity(this.ownerId, this.color, this.x, this.z, {this.life = 6.5, this.fireTimer = 0.4, this.angle = 0});
}

class DecoyEntity {
  String ownerId;
  Color color;
  double x, z, life;
  DecoyEntity(this.ownerId, this.color, this.x, this.z, {this.life = 4.5});
}

class BarrelState {
  double x, z, r = 0.72, hp = 36;
  bool alive = true;
  BarrelState(this.x, this.z);
}

class ParticleFx {
  double x, y, z, vx, vy, vz, life, maxLife;
  Color color;
  ParticleFx(this.x, this.y, this.z, this.vx, this.vy, this.vz, this.life, this.color) : maxLife = life;
}

class ShockwaveFx {
  double x, z, radius, life, maxLife;
  Color color;
  ShockwaveFx(this.x, this.z, this.radius, this.life, this.color) : maxLife = life;
}

class BeamFx {
  double x1, z1, x2, z2, width, life, maxLife;
  Color color;
  BeamFx(this.x1, this.z1, this.x2, this.z2, this.width, this.life, this.color) : maxLife = life;
}

class MeteorFx {
  String ownerId;
  double x, y, z;
  MeteorFx(this.ownerId, this.x, this.z) : y = 16;
}

class FloatTextFx {
  double x, y, z, life, maxLife;
  String text;
  Color color;
  bool crit;
  FloatTextFx(this.x, this.y, this.z, this.text, this.color, {this.crit = false, this.life = 0.85}) : maxLife = life;
}

class RiggedNativeEngine extends ChangeNotifier {
  final Random _rng = Random();

  // Mode & phase
  String mode = 'demo'; // demo | solo | net_host | net_client | public_client
  String phase = 'menu'; // menu | countdown | playing | round_end | draft | gameover
  String timeOfDay = 'day';
  bool paused = false;

  // Settings
  int playerCount = 2;
  String selectedArena = 'rotate';
  int winsToWin = 5;
  String difficulty = 'normal';
  String playerName = 'You';
  double roundTimeSetting = 35;

  // Active match state
  ArenaDef arena = arenaDefs['courtyard']!;
  int arenaIndex = 0;
  int round = 1;
  double roundTimer = 35;
  double roundElapsed = 0;
  double phaseTimer = 0;
  double zoneRadius = 30;
  double spinnerAngle = 0;
  double time = 0;
  double shake = 0;
  double hitStop = 0;
  double camX = 0, camZ = 0, camZoom = 26;
  String? lastRoundWinnerId;
  String? localNetId;
  String pubLabel = 'MEGA CITADEL';
  BotEntity? matchWinner;

  // Stats
  int biggestHit = 0;
  double? fastestKo;

  // Banner
  String? bannerText;
  Color bannerColor = Colors.white;
  double bannerTimer = 0;

  // Draft callback
  void Function(BotEntity picker, List<PowerCard> choices, String subtitle)? onDraftStart;
  void Function(String msg)? onPublicDraftReady;
  void Function(Map<String, dynamic> state)? onHostState;
  void Function(Map<String, dynamic> evt)? onHostEvent;
  void Function(Map<String, dynamic> payload)? onHostDraft;
  void Function(Map<String, dynamic> input)? onClientInput;
  void Function(Map<String, dynamic> input)? onPubInput;

  // Entities
  final List<BotEntity> players = [];
  final List<BulletEntity> bullets = [];
  final List<ZoneEntity> zones = [];
  final List<MineEntity> mines = [];
  final List<TurretEntity> turrets = [];
  final List<DecoyEntity> decoys = [];
  final List<BarrelState> barrels = [];
  final List<ParticleFx> particles = [];
  final List<ShockwaveFx> shockwaves = [];
  final List<BeamFx> beams = [];
  final List<MeteorFx> meteors = [];
  final List<FloatTextFx> floats = [];
  final Set<String> pendingDraftIds = {};
  final Map<String, Map<String, dynamic>> remoteInputs = {};
  double _netSyncAccum = 0;
  double _pubInputAccum = 0;
  int _lastCountdownInt = 4;

  // Camera View ('arena' | 'tpp' | 'fpp') + dual-axis look rotation
  String cameraMode = 'arena';
  double viewYaw = pi;
  double viewPitch = 0;
  double _pointerDeltaX = 0;
  double _pointerDeltaY = 0;
  bool keyQ = false;
  bool keyE = false;
  bool bannerSticky = false;

  // Touch / Mouse inputs (keep desktop mouseFire strictly separate from phone right joystick touchAimActive!)
  double moveX = 0, moveY = 0;
  double aimX = 0, aimY = 0;
  bool aimActive = false;
  bool touchAimActive = false;
  bool mouseFire = false;
  bool dashQueued = false;

  RiggedNativeEngine() {
    startDemo();
  }

  BotEntity? get localPlayerEntity {
    if (mode == 'public_client' || mode == 'net_client') {
      return players.where((p) => p.id == localNetId).firstOrNull;
    }
    if (mode == 'net_host') {
      return players.where((p) => p.id == localNetId).firstOrNull ??
          players.where((p) => p.control == 'local').firstOrNull;
    }
    return players.where((p) => p.control == 'local').firstOrNull;
  }

  void setCameraMode(String next) {
    final valid = (next == 'tpp' || next == 'fpp') ? next : 'arena';
    final prev = cameraMode;
    cameraMode = valid;
    if ((valid == 'tpp' || valid == 'fpp') && prev == 'arena') {
      final me = localPlayerEntity;
      if (me != null && (me.aimX.abs() > 0.01 || me.aimZ.abs() > 0.01)) {
        viewYaw = atan2(me.aimX, me.aimZ);
      }
    }
    _pointerDeltaX = 0;
    _pointerDeltaY = 0;
    viewPitch = 0;
    notifyListeners();
  }

  String toggleCameraMode() {
    const order = ['arena', 'tpp', 'fpp'];
    final next = order[(order.indexOf(cameraMode) + 1) % order.length];
    setCameraMode(next);
    return next;
  }

  void addLookDelta(double dx, [double dy = 0]) {
    if (cameraMode != 'tpp' && cameraMode != 'fpp') return;
    _pointerDeltaX += dx;
    _pointerDeltaY += dy;
  }

  /// Open-screen thumb swipe on phone rotates camera faster & wider than the fine right joystick.
  void addTouchLookDelta(double dx, [double dy = 0]) {
    if (cameraMode != 'tpp' && cameraMode != 'fpp') return;
    final tx = dx.clamp(-140.0, 140.0);
    final ty = dy.clamp(-140.0, 140.0);
    viewYaw -= tx * 0.0085;
    final minP = cameraMode == 'tpp' ? -0.34 : -0.62;
    final maxP = cameraMode == 'tpp' ? 0.56 : 0.62;
    viewPitch = (viewPitch - ty * 0.0062).clamp(minP, maxP);
  }

  void _applyLookInput(double dt) {
    if (_pointerDeltaX.abs() > 0.01) {
      viewYaw -= _pointerDeltaX * 0.0046;
      _pointerDeltaX = 0;
    }
    if (_pointerDeltaY.abs() > 0.01) {
      final minP = cameraMode == 'tpp' ? -0.34 : -0.62;
      final maxP = cameraMode == 'tpp' ? 0.56 : 0.62;
      viewPitch = (viewPitch - _pointerDeltaY * 0.0034).clamp(minP, maxP);
      _pointerDeltaY = 0;
    }
    if (keyQ) viewYaw += 2.35 * dt;
    if (keyE) viewYaw -= 2.35 * dt;
  }

  bool get canPause =>
      (mode == 'solo') && (phase == 'countdown' || phase == 'playing' || phase == 'round_end');

  void setPaused(bool v) {
    if (v && !canPause) return;
    paused = v;
    if (v) {
      mouseFire = false;
      touchAimActive = false;
      aimActive = false;
    }
    notifyListeners();
  }

  void togglePause() => setPaused(!paused);

  void showBanner(String text, [Color color = const Color(0xFFFAF7F1), double dur = 1.4, bool sticky = false]) {
    bannerText = text;
    bannerColor = color;
    bannerSticky = sticky;
    bannerTimer = sticky ? 9999 : dur;
  }

  void _clearFx() {
    bullets.clear();
    zones.clear();
    mines.clear();
    turrets.clear();
    decoys.clear();
    particles.clear();
    shockwaves.clear();
    beams.clear();
    meteors.clear();
    floats.clear();
  }

  void _loadArena(String id) {
    arena = arenaDefs[id] ?? arenaDefs[arenaList[arenaIndex % arenaList.length]]!;
    barrels
      ..clear()
      ..addAll(arena.barrels.map((b) => BarrelState(b.x, b.z)));
    spinnerAngle = 0;
    zoneRadius = sqrt(arena.halfW * arena.halfW + arena.halfD * arena.halfD) + 1.5;
  }

  void _resetRoundEntities({bool keepDemo = false}) {
    _clearFx();
    for (final br in barrels) {
      br.alive = true;
      br.hp = 36;
    }
    for (var i = 0; i < players.length; i++) {
      final p = players[i];
      p.stats = computeStats(p.cards);
      p.maxHp = p.stats.maxHp;
      p.hp = p.maxHp;
      p.aegis = p.stats.aegisShield;
      p.aegisCd = 0;
      p.regenTimer = 0;
      final sp = arena.spawns[i % arena.spawns.length];
      p.x = sp.x;
      p.z = sp.z;
      p.y = 0;
      p.vx = 0;
      p.vy = 0;
      p.vz = 0;
      p.alive = true;
      p.falling = false;
      p.fireTimer = 0.25;
      p.burstLeft = 0;
      p.dashCharges = p.stats.maxDashes;
      p.dashCd = 0;
      p.dashActive = 0;
      p.cloakTimer = 0;
      p.slowTimer = 0;
      p.shrinkTimer = 0;
      p.shotCount = 0;
      p.hitCount = 0;
      p.hitFlash = 0;
      p.recoil = 0;
      p.invuln = 0;
      p.swapUsed = false;
      p.secondWindUsed = false;
    }
    zoneRadius = sqrt(arena.halfW * arena.halfW + arena.halfD * arena.halfD) + 1.5;
    roundTimer = keepDemo ? 40 : roundTimeSetting;
    roundElapsed = 0;
    _lastCountdownInt = 4;
    bannerSticky = false;
  }

  void startDemo() {
    paused = false;
    mode = 'demo';
    phase = 'menu';
    matchWinner = null;
    players.clear();
    _loadArena('courtyard');
    players.add(BotEntity(id: 'demo0', slot: 0, name: 'Coral', color: playerColors[0], isBot: true, control: 'bot', cards: ['ricochet', 'twinshot']));
    players.add(BotEntity(id: 'demo1', slot: 1, name: 'Cobalt', color: playerColors[1], isBot: true, control: 'bot', cards: ['orbitshield', 'flamewake']));
    _resetRoundEntities(keepDemo: true);
    notifyListeners();
  }

  void startSolo() {
    paused = false;
    mode = 'solo';
    round = 1;
    arenaIndex = 0;
    biggestHit = 0;
    fastestKo = null;
    matchWinner = null;
    players.clear();
    final count = playerCount.clamp(2, 4);
    for (var i = 0; i < count; i++) {
      players.add(BotEntity(
        id: 'p$i',
        slot: i,
        name: i == 0 ? playerName : 'Bot ${botColorNames[i]}',
        color: playerColors[i],
        isBot: i > 0,
        control: i == 0 ? 'local' : 'bot',
      ));
    }
    _beginRound();
  }

  void startNetworkGame({required bool isHost, required String localId, required List<dynamic> roster, Map<String, dynamic>? settings}) {
    paused = false;
    localNetId = localId;
    mode = isHost ? 'net_host' : 'net_client';
    round = 1;
    arenaIndex = 0;
    matchWinner = null;
    if (settings != null) {
      if (settings['winsToWin'] is num) winsToWin = (settings['winsToWin'] as num).toInt();
      if (settings['arena'] is String) selectedArena = settings['arena'];
      if (settings['timeOfDay'] is String) timeOfDay = settings['timeOfDay'];
    }
    players.clear();
    for (var i = 0; i < roster.length; i++) {
      final entry = roster[i] as Map<String, dynamic>;
      final slot = (entry['slot'] as num?)?.toInt() ?? i;
      players.add(BotEntity(
        id: entry['id'].toString(),
        slot: slot,
        name: (entry['name'] ?? botColorNames[slot % 4]).toString(),
        color: playerColors[slot % playerColors.length],
        isBot: false,
        control: entry['id'].toString() == localId ? 'local' : 'remote',
      ));
    }
    if (isHost) {
      _beginRound();
    } else {
      _loadArena(selectedArena == 'rotate' ? arenaList[0] : selectedArena);
      _resetRoundEntities();
      phase = 'countdown';
    }
    notifyListeners();
  }

  void startPublicGame({required String localId, required String label, required String arenaId}) {
    paused = false;
    localNetId = localId;
    mode = 'public_client';
    phase = 'playing';
    pubLabel = label;
    matchWinner = null;
    players.clear();
    _clearFx();
    _loadArena(arenaId);
    camX = 0;
    camZ = 0;
    showBanner('MEGA CITADEL', const Color(0xFF38BDF8));
    notifyListeners();
  }

  void _beginRound() {
    final id = selectedArena == 'rotate' ? arenaList[arenaIndex % arenaList.length] : selectedArena;
    _loadArena(id);
    _resetRoundEntities();
    phase = 'countdown';
    phaseTimer = 2.4;
    pendingDraftIds.clear();
    showBanner(arena.name);
    if (mode == 'net_host') {
      onHostEvent?.call({'kind': 'round_start', 'arenaId': id, 'round': round});
    }
    notifyListeners();
  }

  void pickCard(String playerId, String cardId) {
    final p = players.where((pl) => pl.id == playerId).firstOrNull;
    if (p == null || !cardMap.containsKey(cardId)) return;
    p.cards.add(cardId);
    pendingDraftIds.remove(playerId);
    if (pendingDraftIds.isEmpty) {
      arenaIndex += 1;
      round += 1;
      _beginRound();
    } else {
      showBanner('Waiting for losers…', const Color(0xFFFFD166));
    }
    notifyListeners();
  }

  // --- Network Incoming ---
  void setRemoteInput(String fromId, Map<String, dynamic> inp) {
    remoteInputs[fromId] = inp;
  }

  void handleNetEvent(Map<String, dynamic> evt) {
    final kind = evt['kind'];
    if (kind == 'round_start') {
      round = (evt['round'] as num?)?.toInt() ?? round;
      _loadArena((evt['arenaId'] ?? 'courtyard').toString());
      _resetRoundEntities();
      phase = 'countdown';
    } else if (kind == 'banner') {
      showBanner((evt['text'] ?? '').toString(), _hexColor(evt['color']?.toString()));
    } else if (kind == 'float') {
      floats.add(FloatTextFx(
        (evt['x'] as num).toDouble(),
        (evt['y'] as num?)?.toDouble() ?? 2.2,
        (evt['z'] as num).toDouble(),
        (evt['text'] ?? '').toString(),
        _hexColor(evt['color']?.toString()),
        crit: evt['cls'] == 'crit',
      ));
    } else if (kind == 'gameover') {
      final w = evt['winner'] as Map<String, dynamic>?;
      if (w != null) {
        matchWinner = BotEntity(
          id: w['id'].toString(),
          slot: 0,
          name: (w['name'] ?? 'Winner').toString(),
          color: _hexColor(w['color']?.toString()),
          isBot: false,
          control: 'remote',
          cards: (w['cards'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
        )..wins = (w['wins'] as num?)?.toInt() ?? winsToWin;
      }
      phase = 'gameover';
      notifyListeners();
    }
  }

  void applyNetState(Map<String, dynamic> st) {
    if (mode != 'net_client') return;
    phase = (st['phase'] ?? 'playing').toString();
    roundTimer = (st['timer'] as num?)?.toDouble() ?? roundTimer;
    zoneRadius = (st['zoneRadius'] as num?)?.toDouble() ?? zoneRadius;
    spinnerAngle = (st['spinnerAngle'] as num?)?.toDouble() ?? spinnerAngle;

    final list = st['players'] as List<dynamic>? ?? [];
    for (final raw in list) {
      final sp = raw as Map<String, dynamic>;
      final p = players.where((pl) => pl.id == sp['id'].toString()).firstOrNull;
      if (p == null) continue;
      p.x += ((sp['x'] as num).toDouble() - p.x) * 0.55;
      p.z += ((sp['z'] as num).toDouble() - p.z) * 0.55;
      p.y = (sp['y'] as num?)?.toDouble() ?? 0;
      p.aimX = (sp['ax'] as num?)?.toDouble() ?? p.aimX;
      p.aimZ = (sp['az'] as num?)?.toDouble() ?? p.aimZ;
      p.hp = (sp['hp'] as num).toDouble();
      p.maxHp = (sp['mhp'] as num).toDouble();
      p.wins = (sp['w'] as num).toInt();
      p.alive = sp['al'] == true || sp['al'] == 1;
      if (sp['c'] is List) {
        p.cards = (sp['c'] as List).map((e) => e.toString()).toList();
        p.stats = computeStats(p.cards);
      }
    }

    bullets.clear();
    final bl = st['bullets'] as List<dynamic>? ?? [];
    for (final raw in bl) {
      final b = raw as Map<String, dynamic>;
      bullets.add(BulletEntity(
        ownerId: '',
        color: _hexColor(b['c']?.toString()),
        x: (b['x'] as num).toDouble(),
        z: (b['z'] as num).toDouble(),
        vx: 0,
        vz: 0,
        scale: (b['s'] as num?)?.toDouble() ?? 1,
      ));
    }
  }

  void applyPublicState(Map<String, dynamic> st) {
    if (mode != 'public_client') return;
    spinnerAngle = (st['sa'] as num?)?.toDouble() ?? 0;
    final brList = st['br'] as List<dynamic>?;
    if (brList != null) {
      for (var i = 0; i < barrels.length && i < brList.length; i++) {
        barrels[i].alive = brList[i] == 1;
      }
    }

    final seen = <String>{};
    final pl = st['pl'] as List<dynamic>? ?? [];
    for (final raw in pl) {
      final sp = raw as Map<String, dynamic>;
      final id = sp['id'].toString();
      seen.add(id);
      var p = players.where((e) => e.id == id).firstOrNull;
      if (p == null) {
        p = BotEntity(
          id: id,
          slot: (sp['s'] as num?)?.toInt() ?? 0,
          name: (sp['n'] ?? 'Player').toString(),
          color: _hexColor(sp['c']?.toString()),
          isBot: false,
          control: id == localNetId ? 'local' : 'remote',
        );
        p.x = (sp['x'] as num).toDouble();
        p.z = (sp['z'] as num).toDouble();
        players.add(p);
      }
      p.x += ((sp['x'] as num).toDouble() - p.x) * 0.45;
      p.z += ((sp['z'] as num).toDouble() - p.z) * 0.45;
      p.y = (sp['y'] as num?)?.toDouble() ?? 0;
      p.aimX = (sp['ax'] as num?)?.toDouble() ?? 0;
      p.aimZ = (sp['az'] as num?)?.toDouble() ?? 1;
      p.hp = (sp['hp'] as num).toDouble();
      p.maxHp = (sp['mhp'] as num).toDouble();
      p.aegis = (sp['aeg'] as num?)?.toDouble() ?? 0;
      p.alive = sp['al'] == 1;
      p.kills = (sp['k'] as num?)?.toInt() ?? 0;
      p.cloakTimer = sp['clk'] == 1 ? 1 : 0;
      p.slowTimer = sp['sl'] == 1 ? 1 : 0;
      p.shrinkTimer = sp['sh'] == 1 ? 1 : 0;
      if (sp['cd'] is List) {
        p.cards = (sp['cd'] as List).map((e) => e.toString()).toList();
        p.stats = computeStats(p.cards);
      }
    }
    players.removeWhere((p) => !seen.contains(p.id));

    bullets.clear();
    for (final raw in (st['bl'] as List<dynamic>? ?? [])) {
      final b = raw as List<dynamic>;
      bullets.add(BulletEntity(
        ownerId: '',
        color: _hexColor(b[2]?.toString()),
        x: (b[0] as num).toDouble(),
        z: (b[1] as num).toDouble(),
        vx: 0,
        vz: 0,
        scale: (b[3] as num?)?.toDouble() ?? 1,
      ));
    }

    mines.clear();
    for (final raw in (st['mn'] as List<dynamic>? ?? [])) {
      final m = raw as List<dynamic>;
      mines.add(MineEntity('', _hexColor(m[2]?.toString()), (m[0] as num).toDouble(), (m[1] as num).toDouble()));
    }

    turrets.clear();
    for (final raw in (st['tr'] as List<dynamic>? ?? [])) {
      final t = raw as List<dynamic>;
      turrets.add(TurretEntity('', _hexColor(t[2]?.toString()), (t[0] as num).toDouble(), (t[1] as num).toDouble(), angle: (t[3] as num).toDouble()));
    }

    zones.clear();
    for (final raw in (st['zn'] as List<dynamic>? ?? [])) {
      final z = raw as List<dynamic>;
      zones.add(ZoneEntity(z[0].toString(), '', (z[1] as num).toDouble(), (z[2] as num).toDouble(), (z[3] as num).toDouble(), 1));
    }
  }

  void handlePublicEvent(Map<String, dynamic> evt) {
    final kind = evt['kind'];
    if (kind == 'explode') {
      final x = (evt['x'] as num).toDouble();
      final z = (evt['z'] as num).toDouble();
      final r = (evt['r'] as num?)?.toDouble() ?? 4;
      final c = _hexColor(evt['color']?.toString());
      _spawnBurst(x, 0.9, z, c, 14, 11);
      shockwaves.add(ShockwaveFx(x, z, r, 0.34, c));
      shake = max(shake, 0.32);
    } else if (kind == 'float') {
      floats.add(FloatTextFx(
        (evt['x'] as num).toDouble(),
        2.2,
        (evt['z'] as num).toDouble(),
        (evt['text'] ?? '').toString(),
        _hexColor(evt['color']?.toString()),
        crit: evt['crit'] == true,
      ));
    } else if (kind == 'banner') {
      showBanner((evt['text'] ?? '').toString(), _hexColor(evt['color']?.toString()));
    }
  }

  // --- Main Fixed-ish Simulation Step ---
  void step(double rawDt) {
    if (paused) return;
    final dt = rawDt.clamp(0.0, 0.05);
    time += dt;

    if (bannerTimer > 0 && !bannerSticky) {
      bannerTimer -= dt;
      if (bannerTimer <= 0) bannerText = null;
    }

    if (hitStop > 0) {
      hitStop -= dt;
      notifyListeners();
      return;
    }

    if (mode == 'public_client') {
      if (cameraMode == 'tpp' || cameraMode == 'fpp') _applyLookInput(dt);
      _pubInputAccum += dt;
      if (_pubInputAccum >= 0.033) {
        final sendDt = _pubInputAccum;
        _pubInputAccum = 0;
        final dash = dashQueued;
        dashQueued = false;
        final me = localPlayerEntity;
        final inp = _gatherLocalInput(me, sendDt, skipLook: true);
        inp['dash'] = dash;
        onPubInput?.call(inp);
      }
      for (final p in players) {
        p.shieldAngle += dt * 3.1;
      }
      _updateFx(dt);
      _updateCamera(dt);
      notifyListeners();
      return;
    }

    if (mode == 'net_client') {
      if (cameraMode == 'tpp' || cameraMode == 'fpp') _applyLookInput(dt);
      final dash = dashQueued;
      dashQueued = false;
      final me = localPlayerEntity;
      final inp = _gatherLocalInput(me, dt, skipLook: true);
      inp['dash'] = dash;
      onClientInput?.call(inp);
      _updateFx(dt);
      _updateCamera(dt);
      notifyListeners();
      return;
    }

    _updatePhase(dt);
    if (phase == 'playing' || mode == 'demo') {
      _updateArenaMechanics(dt);
      _updatePlayers(dt);
      _updateBullets(dt);
      _updateMines(dt);
      _updateTurrets(dt);
      _updateDecoys(dt);
      _updateZones(dt);
      _updateMeteors(dt);
      if (mode != 'demo') _checkRoundEnd();
    } else if (phase == 'countdown') {
      if (cameraMode == 'tpp' || cameraMode == 'fpp') _applyLookInput(dt);
      _updateArenaMechanics(dt * 0.4);
      for (final p in players) {
        p.shieldAngle += dt * 2.2;
      }
    }

    _updateFx(dt);
    _updateCamera(dt);

    if (mode == 'net_host') {
      _netSyncAccum += dt;
      if (_netSyncAccum >= 0.055) {
        _netSyncAccum = 0;
        _broadcastNetState();
      }
    }

    notifyListeners();
  }

  void _updatePhase(double dt) {
    if (mode == 'demo') {
      if (players.where((p) => p.alive).length <= 1) {
        phaseTimer += dt;
        if (phaseTimer > 1.8) {
          phaseTimer = 0;
          arenaIndex += 1;
          _loadArena(arenaList[arenaIndex % arenaList.length]);
          _resetRoundEntities(keepDemo: true);
        }
      }
      return;
    }
    if (phase == 'countdown') {
      phaseTimer -= dt;
      final n = phaseTimer.ceil();
      if (n < _lastCountdownInt && n >= 1 && n <= 3) {
        _lastCountdownInt = n;
        showBanner('$n');
      }
      if (phaseTimer <= 0) {
        phase = 'playing';
        showBanner('FIGHT!', const Color(0xFFFF5A3C));
      }
    } else if (phase == 'round_end') {
      phaseTimer -= dt;
      if (phaseTimer <= 0) {
        final w = players.where((p) => p.wins >= winsToWin).firstOrNull;
        if (w != null) {
          matchWinner = w;
          phase = 'gameover';
          if (mode == 'net_host') {
            onHostEvent?.call({
              'kind': 'gameover',
              'winner': {'id': w.id, 'name': w.name, 'color': _toHex(w.color), 'wins': w.wins, 'cards': w.cards},
            });
          }
        } else {
          _triggerDraft();
        }
      }
    }
  }

  void _triggerDraft() {
    phase = 'draft';
    pendingDraftIds.clear();
    // ONLY losers pick a power card (NOT the round winner!)
    final losers = players.where((p) => p.id != lastRoundWinnerId).toList();
    final botLosers = losers.where((p) => p.isBot).toList();
    final humanLosers = losers.where((p) => !p.isBot).toList();

    String botMsg = '';
    for (final b in botLosers) {
      final choices = rollDraftChoices(count: 3, ownedIds: b.cards);
      choices.sort((a, c) {
        int score(PowerCard x) => x.rarity == 'mythic' ? 3 : x.rarity == 'rare' ? 2 : 1;
        return score(c).compareTo(score(a));
      });
      b.cards.add(choices.first.id);
      if (botMsg.isEmpty) botMsg = '${b.name} rigged ${choices.first.name}!';
    }

    if (humanLosers.isEmpty) {
      showBanner(botMsg.isEmpty ? 'Round Won! Loser rigging up…' : botMsg, const Color(0xFFFFD166));
      Future.delayed(const Duration(milliseconds: 1200), () {
        if (phase == 'draft') {
          arenaIndex += 1;
          round += 1;
          _beginRound();
        }
      });
      return;
    }

    if (mode == 'net_host') {
      for (final p in humanLosers) {
        pendingDraftIds.add(p.id);
      }
      if (lastRoundWinnerId == localNetId) {
        final names = humanLosers.map((p) => p.name).join(', ');
        showBanner('$names is selecting a power…', const Color(0xFFFFD166), 9999, true);
      }
      for (final p in humanLosers) {
        final choices = rollDraftChoices(count: 3, ownedIds: p.cards);
        if (p.id == localNetId) {
          onDraftStart?.call(p, choices, 'Round lost — Pick a comeback power! (Winner cannot pick)');
        } else {
          onHostDraft?.call({
            'pickerId': p.id, 'pickerName': p.name, 'pickerColor': _toHex(p.color),
            'isComeback': true, 'choices': choices.map((c) => c.id).toList(),
          });
        }
      }
      return;
    }

    final me = humanLosers.first;
    final choices = rollDraftChoices(count: 3, ownedIds: me.cards);
    pendingDraftIds.add(me.id);
    onDraftStart?.call(me, choices, 'Round lost — Pick a comeback power! (Winner cannot pick)');
  }

  void _updateArenaMechanics(double dt) {
    if (arena.spinners.isNotEmpty) {
      spinnerAngle += arena.spinners.first.speed * dt;
    }
    if (phase == 'playing') {
      roundTimer = max(0, roundTimer - dt);
      roundElapsed += dt;
    }
    if (roundTimer <= 16 && !arena.isBig) {
      zoneRadius = max(2.8, zoneRadius - dt * 1.25);
    }
  }

  Map<String, dynamic> _gatherLocalInput(BotEntity? p, double dt, {bool skipLook = false}) {
    final stepDt = dt.clamp(0.001, 0.05);
    double mx = moveX, mz = moveY;
    double ax = p?.aimX ?? 0.0;
    double az = p?.aimZ ?? 1.0;
    var fire = mouseFire || touchAimActive || aimActive;
    if (cameraMode == 'tpp' || cameraMode == 'fpp') {
      if (!skipLook) _applyLookInput(stepDt);
      if (touchAimActive) {
        // Phone right joystick ONLY = gentle/slow micro-rotation while firing (never runs on desktop mouse fire!)
        final rx = aimX;
        if (rx.abs() > 0.2) {
          final mag = (rx.abs() - 0.2) / 0.8;
          viewYaw -= rx.sign * pow(mag, 1.45).toDouble() * 1.15 * stepDt;
        }
        final ry = aimY;
        if (ry.abs() > 0.22) {
          final magY = (ry.abs() - 0.22) / 0.78;
          final minP = cameraMode == 'tpp' ? -0.34 : -0.62;
          final maxP = cameraMode == 'tpp' ? 0.56 : 0.62;
          viewPitch = (viewPitch - ry.sign * pow(magY, 1.35).toDouble() * 0.78 * stepDt).clamp(minP, maxP);
        }
        fire = true;
      }
      final fwdX = sin(viewYaw), fwdZ = cos(viewYaw);
      final rightX = -fwdZ, rightZ = fwdX;
      ax = fwdX;
      az = fwdZ;
      final forwardIn = -mz;
      final strafeIn = mx;
      mx = fwdX * forwardIn + rightX * strafeIn;
      mz = fwdZ * forwardIn + rightZ * strafeIn;
      final mlen = sqrt(mx * mx + mz * mz);
      if (mlen > 1.0) {
        mx /= mlen;
        mz /= mlen;
      }
    } else if (fire) {
      ax = aimX;
      az = aimY;
    }
    return {'mx': mx, 'mz': mz, 'ax': ax, 'az': az, 'fire': fire, 'dash': false};
  }

  Map<String, dynamic> _gatherInput(BotEntity p, double dt) {
    if (p.control == 'bot') return _botInput(p, dt);
    if (p.control == 'remote') {
      return remoteInputs[p.id] ?? {'mx': 0.0, 'mz': 0.0, 'ax': p.aimX, 'az': p.aimZ, 'fire': false, 'dash': false};
    }
    final dash = dashQueued;
    dashQueued = false;
    final inp = _gatherLocalInput(p, dt);
    inp['dash'] = dash;
    return inp;
  }

  bool _hasLineOfSight(double x1, double z1, double x2, double z2) {
    final dx = x2 - x1, dz = z2 - z1;
    final dist = sqrt(dx * dx + dz * dz);
    if (dist < 0.6) return true;
    final steps = max(4, (dist / 0.85).ceil());
    final sp = arena.spinners.isNotEmpty ? arena.spinners.first : null;
    final spCos = sp != null ? cos(-spinnerAngle) : 1.0;
    final spSin = sp != null ? sin(-spinnerAngle) : 0.0;
    for (var i = 1; i < steps; i++) {
      final t = i / steps;
      final sx = x1 + dx * t;
      final sz = z1 + dz * t;
      for (final w in arena.walls) {
        if ((sx - w.x).abs() < w.w * 0.5 + 0.15 && (sz - w.z).abs() < w.d * 0.5 + 0.15) {
          return false;
        }
      }
      if (sp != null) {
        final rx = sx - sp.x, rz = sz - sp.z;
        final lx = rx * spCos - rz * spSin;
        final lz = rx * spSin + rz * spCos;
        if (lx.abs() < sp.len * 0.5 + 0.15 && lz.abs() < sp.width * 0.5 + 0.15) {
          return false;
        }
      }
    }
    return true;
  }

  Map<String, dynamic> _botInput(BotEntity bot, double dt) {
    final target = _nearestEnemy(bot);
    if (target == null) return {'mx': 0.0, 'mz': 0.0, 'ax': 0.0, 'az': 1.0, 'fire': false, 'dash': false};
    final isEasy = difficulty == 'easy';
    final isHard = difficulty == 'hard';
    final diffScale = isEasy ? 0.36 : isHard ? 0.78 : 0.56;
    final moveScale = isEasy ? 0.56 : isHard ? 0.88 : 0.72;
    final dx = target.x - bot.x, dz = target.z - bot.z;
    final dist = sqrt(dx * dx + dz * dz).clamp(0.01, 999);
    final canSee = _hasLineOfSight(bot.x, bot.z, target.x, target.z);
    bot.aiStrafeTimer -= dt;
    if (bot.aiStrafeTimer <= 0) {
      bot.aiStrafeTimer = 1.0 + _rng.nextDouble() * 1.4;
      bot.aiStrafeDir = _rng.nextBool() ? 1 : -1;
    }
    double mx = 0, mz = 0;
    final nx = dx / dist, nz = dz / dist;
    if (dist > 10.5 || !canSee) {
      mx += nx * 0.78;
      mz += nz * 0.78;
    } else if (dist < 5.5) {
      mx -= nx * 0.7;
      mz -= nz * 0.7;
    }
    mx += -nz * bot.aiStrafeDir * 0.65;
    mz += nx * bot.aiStrafeDir * 0.65;
    final edgeDist = sqrt(bot.x * bot.x + bot.z * bot.z);
    if (edgeDist > zoneRadius - 2.6) {
      mx -= (bot.x / max(edgeDist, 0.1)) * 1.5;
      mz -= (bot.z / max(edgeDist, 0.1)) * 1.5;
    }
    mx *= moveScale;
    mz *= moveScale;
    bool dash = false;
    final dodgeChance = isEasy ? 0.012 : isHard ? 0.055 : 0.028;
    for (final b in bullets) {
      if (b.ownerId == bot.id) continue;
      final bdx = bot.x - b.x, bdz = bot.z - b.z;
      if (sqrt(bdx * bdx + bdz * bdz) < 3.4 && bdx * b.vx + bdz * b.vz > 0) {
        if (_rng.nextDouble() < dodgeChance) dash = true;
      }
    }
    for (final pit in arena.pits) {
      final pdx = bot.x - pit.x, pdz = bot.z - pit.z;
      if (pdx.abs() < pit.w * 0.68 && pdz.abs() < pit.d * 0.68) {
        mx += (pdx >= 0 ? 1 : -1) * 1.6;
        mz += (pdz >= 0 ? 1 : -1) * 1.6;
      }
    }
    final lead = diffScale * min(dist / bot.stats.bulletSpeed, 0.24);
    final jitter = isEasy ? 2.4 : isHard ? 0.65 : 1.35;
    final wantAx = target.x + target.vx * lead - bot.x + sin(time * 4.2 + bot.slot) * jitter;
    final wantAz = target.z + target.vz * lead - bot.z + cos(time * 3.6 + bot.slot) * jitter;
    // Smooth aim turn (never instant robotic snap!)
    final turnRate = isEasy ? 3.4 : isHard ? 7.2 : 5.1;
    final curA = atan2(bot.aimX, bot.aimZ);
    final tgtA = atan2(wantAx, wantAz);
    var adiff = tgtA - curA;
    while (adiff > pi) { adiff -= 2 * pi; }
    while (adiff < -pi) { adiff += 2 * pi; }
    final nextA = curA + adiff.clamp(-turnRate * dt, turnRate * dt);
    // Burst-and-pause cadence & NEVER blindly fire into walls!
    final cycle = isEasy ? 2.1 : isHard ? 1.5 : 1.8;
    final duty = isEasy ? 0.34 : isHard ? 0.62 : 0.46;
    final inBurst = ((time + bot.slot * 0.73) % cycle) / cycle < duty;
    return {
      'mx': mx, 'mz': mz,
      'ax': sin(nextA),
      'az': cos(nextA),
      'fire': canSee && dist < 21 && inBurst && adiff.abs() < 0.55,
      'dash': dash,
    };
  }

  BotEntity? _nearestEnemy(BotEntity p) {
    BotEntity? best;
    var bestD = double.infinity;
    for (final o in players) {
      if (o.id == p.id || !o.alive || o.cloakTimer > 0) continue;
      final d = sqrt((o.x - p.x) * (o.x - p.x) + (o.z - p.z) * (o.z - p.z));
      if (d < bestD) { bestD = d; best = o; }
    }
    return best;
  }

  void _updatePlayers(double dt) {
    for (final p in players) {
      if (!p.alive) continue;
      if (p.falling) {
        p.vy -= 28 * dt;
        p.y += p.vy * dt;
        if (p.y < -8) _killPlayer(p, null, 'RING OUT!');
        continue;
      }
      p.fireTimer = max(0, p.fireTimer - dt);
      p.dashActive = max(0, p.dashActive - dt);
      p.cloakTimer = max(0, p.cloakTimer - dt);
      p.slowTimer = max(0, p.slowTimer - dt);
      p.shrinkTimer = max(0, p.shrinkTimer - dt);
      p.hitFlash = max(0, p.hitFlash - dt);
      p.recoil = max(0, p.recoil - dt * 8);
      p.invuln = max(0, p.invuln - dt);

      if (p.dashCharges < p.stats.maxDashes) {
        p.dashCd += dt;
        if (p.dashCd >= p.stats.dashCooldown) { p.dashCd = 0; p.dashCharges += 1; }
      }
      if (p.stats.aegisShield > 0 && p.aegis < p.stats.aegisShield) {
        p.aegisCd += dt;
        if (p.aegisCd >= 8) { p.aegis = p.stats.aegisShield; p.aegisCd = 0; }
      }
      if (p.stats.regenHp > 0 && p.hp < p.maxHp) {
        p.regenTimer += dt;
        if (p.regenTimer >= 3.5) {
          p.regenTimer = 0;
          p.hp = min(p.maxHp, p.hp + p.stats.regenHp);
          floats.add(FloatTextFx(p.x, 2.3, p.z, '+${p.stats.regenHp.round()}', const Color(0xFF22C55E)));
        }
      }
      if (p.burstLeft > 0) {
        p.burstTimer -= dt;
        if (p.burstTimer <= 0) { p.burstLeft -= 1; p.burstTimer = 0.085; _fireVolley(p); }
      }

      final inp = _gatherInput(p, dt);
      var mx = (inp['mx'] as num?)?.toDouble() ?? 0;
      var mz = (inp['mz'] as num?)?.toDouble() ?? 0;
      final mlen = sqrt(mx * mx + mz * mz);
      if (mlen > 1) { mx /= mlen; mz /= mlen; }
      final ax = (inp['ax'] as num?)?.toDouble() ?? 0;
      final az = (inp['az'] as num?)?.toDouble() ?? 0;
      final alen = sqrt(ax * ax + az * az);
      if (alen > 0.05) { p.aimX = ax / alen; p.aimZ = az / alen; }

      var onIce = false;
      for (final z in zones) {
        if (z.ownerId == p.id) continue;
        if (sqrt((p.x - z.x) * (p.x - z.x) + (p.z - z.z) * (p.z - z.z)) < z.r) {
          if (z.kind == 'ice') onIce = true;
          if (z.kind == 'fire') p.hp -= 18 * dt;
          if (z.kind == 'poison') p.hp -= 13 * dt;
        }
      }
      if (p.hp <= 0) { _killPlayer(p, null, 'MELTED'); continue; }

      final speedMult = (p.slowTimer > 0 ? 0.55 : 1) * (onIce ? 0.58 : 1) * (p.cloakTimer > 0 ? 1.35 : 1);
      final accel = onIce ? 3.2 : 12.5;
      p.vx += (mx * p.stats.speed * speedMult - p.vx) * min(1, accel * dt);
      p.vz += (mz * p.stats.speed * speedMult - p.vz) * min(1, accel * dt);

      if (inp['dash'] == true && p.dashCharges > 0 && p.dashActive <= 0) {
        p.dashCharges -= 1;
        final dx = mlen > 0.1 ? mx : p.aimX, dz = mlen > 0.1 ? mz : p.aimZ;
        p.vx = dx * p.stats.dashDist * 3.1;
        p.vz = dz * p.stats.dashDist * 3.1;
        p.dashActive = 0.2;
        p.invuln = 0.18;
        _spawnBurst(p.x, 0.8, p.z, p.color, 7, 5);
        if (p.stats.phaseCloak > 0) p.cloakTimer = 1.8;
        if (p.stats.dashBlast > 0) _explode(p.x, p.z, 3.6, 16.0 * p.stats.dashBlast, 14, p.id, const Color(0xFF14B375));
        if (p.stats.holoDecoy > 0) decoys.add(DecoyEntity(p.id, p.color, p.x, p.z));
        if (p.stats.flameWake > 0 && zones.length < 40) zones.add(ZoneEntity('fire', p.id, p.x, p.z, 1.9, 3.6));
        if (p.stats.mineLayer > 0) mines.add(MineEntity(p.id, p.color, p.x, p.z));
        if (p.stats.turret > 0) turrets.add(TurretEntity(p.id, p.color, p.x, p.z));
      }

      if (p.stats.frostTrail > 0 && sqrt(p.vx * p.vx + p.vz * p.vz) > 2.2) {
        p.iceDropTimer -= dt;
        if (p.iceDropTimer <= 0 && zones.length < 40) {
          p.iceDropTimer = 0.28;
          zones.add(ZoneEntity('ice', p.id, p.x, p.z, 1.25, 4.0));
        }
      }

      p.x += p.vx * dt;
      p.z += p.vz * dt;
      final rad = 0.68 * p.stats.bodyScale * (p.shrinkTimer > 0 ? 0.65 : 1);
      _resolveArena(p, rad);

      for (final pit in arena.pits) {
        if ((p.x - pit.x).abs() < pit.w * 0.44 && (p.z - pit.z).abs() < pit.d * 0.44 && p.dashActive <= 0) {
          p.falling = true; p.vy = -1.5;
        }
      }
      if (phase == 'playing' && !arena.isBig && sqrt(p.x * p.x + p.z * p.z) > zoneRadius) {
        p.hp -= 16 * dt;
        if (p.hp <= 0) { _killPlayer(p, null, 'RING BURN'); continue; }
      }

      if (inp['fire'] == true && p.fireTimer <= 0) {
        p.fireTimer = 1 / p.stats.fireRate;
        p.shotCount += 1;
        if (p.stats.shockwaveShot > 0 && p.shotCount % 4 == 0) {
          _explode(p.x, p.z, 4.8, 22, 18, p.id, const Color(0xFF0284C7));
        }
        if (p.stats.solarBeam > 0 && p.shotCount % 3 == 0) {
          _fireSolar(p);
        } else {
          _fireVolley(p);
          if (p.stats.burst > 0) { p.burstLeft = p.stats.burst; p.burstTimer = 0.085; }
        }
      }

      final spd = (sqrt(p.vx * p.vx + p.vz * p.vz) / 10).clamp(0.0, 1.0);
      p.walkPhase += dt * (4 + spd * 10);
      p.shieldAngle += dt * 3.1;
    }
  }

  void _resolveArena(BotEntity p, double rad) {
    p.x = p.x.clamp(-arena.halfW + rad, arena.halfW - rad);
    p.z = p.z.clamp(-arena.halfD + rad, arena.halfD - rad);
    for (final w in arena.walls) {
      final hw = w.w / 2 + rad, hd = w.d / 2 + rad;
      final dx = p.x - w.x, dz = p.z - w.z;
      if (dx.abs() < hw && dz.abs() < hd) {
        final ox = hw - dx.abs(), oz = hd - dz.abs();
        if (ox < oz) { p.x += (dx >= 0 ? 1 : -1) * ox; p.vx *= 0.2; }
        else { p.z += (dz >= 0 ? 1 : -1) * oz; p.vz *= 0.2; }
      }
    }
    for (final bp in arena.bumpers) {
      final dx = p.x - bp.x, dz = p.z - bp.z, d = sqrt(dx * dx + dz * dz);
      if (d > 0.001 && d < bp.r + rad) {
        final nx = dx / d, nz = dz / d;
        p.x = bp.x + nx * (bp.r + rad); p.z = bp.z + nz * (bp.r + rad);
        p.vx = nx * 16; p.vz = nz * 16;
      }
    }
    for (final br in barrels) {
      if (!br.alive) continue;
      final dx = p.x - br.x, dz = p.z - br.z, d = sqrt(dx * dx + dz * dz);
      if (d > 0.001 && d < br.r + rad) {
        final nx = dx / d, nz = dz / d;
        p.x = br.x + nx * (br.r + rad); p.z = br.z + nz * (br.r + rad);
      }
    }
  }

  void _fireVolley(BotEntity p) {
    p.recoil = 1;
    final base = atan2(p.aimX, p.aimZ);
    final count = p.stats.multishot;
    final spread = count == 1 ? 0.0 : 0.14;
    final rage = p.stats.berserk > 0 ? 1 + (1 - p.hp / p.maxHp) * 0.8 : 1.0;
    for (var i = 0; i < count; i++) {
      final a = base + (i - (count - 1) / 2) * spread;
      final dist = 1.2 * p.stats.bodyScale;
      bullets.add(BulletEntity(
        ownerId: p.id, color: p.color,
        x: p.x + sin(a) * dist, z: p.z + cos(a) * dist,
        vx: sin(a) * p.stats.bulletSpeed, vz: cos(a) * p.stats.bulletSpeed,
        scale: p.stats.bulletScale,
        dmg: p.stats.damage * rage * (p.shrinkTimer > 0 ? 0.75 : 1),
        knockback: p.stats.knockback,
        bouncesLeft: p.stats.bounces, bounceDmgBonus: p.stats.bounceDmgBonus,
        pierceLeft: p.stats.pierce, homing: p.stats.homing, chain: p.stats.chainSpark,
        splitShot: p.stats.splitShot > 0, cluster: p.stats.clusterBomb > 0,
        gravity: p.stats.gravityPull > 0, shrink: p.stats.shrinkRay > 0,
        snare: p.stats.timeSnare > 0, poison: p.stats.poisonCloud > 0,
        jackpot: p.stats.jackpot > 0,
      ));
    }
  }

  void _fireSolar(BotEntity p) {
    const len = 32.0;
    beams.add(BeamFx(p.x, p.z, p.x + p.aimX * len, p.z + p.aimZ * len, 0.5 + p.stats.solarBeam * 0.15, 0.24, const Color(0xFFFFD166)));
    shake = max(shake, 0.3);
    for (final t in players) {
      if (t.id == p.id || !t.alive) continue;
      final vx = t.x - p.x, vz = t.z - p.z;
      final proj = vx * p.aimX + vz * p.aimZ;
      if (proj < 0 || proj > len) continue;
      if ((vx * -p.aimZ + vz * p.aimX).abs() < 1.15 * t.stats.bodyScale) {
        _damage(t, p, p.stats.damage * 1.45, p.aimX * 15, p.aimZ * 15, true);
      }
    }
  }

  void _updateBullets(double dt) {
    for (var i = bullets.length - 1; i >= 0; i--) {
      final b = bullets[i];
      b.life -= dt;
      if (b.life <= 0) { bullets.removeAt(i); continue; }

      for (final p in players) {
        if (p.id == b.ownerId || !p.alive) continue;
        final dx = p.x - b.x, dz = p.z - b.z, d = sqrt(dx * dx + dz * dz);
        if (p.stats.repelField > 0 && d < 3.5 && d > 0.2) {
          b.vx -= (dx / d) * 20 * dt; b.vz -= (dz / d) * 20 * dt;
        }
      }
      if (b.homing > 0) {
        BotEntity? best;
        var bd = 18.0;
        for (final p in players) {
          if (p.id == b.ownerId || !p.alive || p.cloakTimer > 0) continue;
          final d = sqrt((p.x - b.x) * (p.x - b.x) + (p.z - b.z) * (p.z - b.z));
          if (d < bd) { bd = d; best = p; }
        }
        if (best != null) {
          final spd = sqrt(b.vx * b.vx + b.vz * b.vz);
          final curA = atan2(b.vx, b.vz), tgtA = atan2(best.x - b.x, best.z - b.z);
          var diff = tgtA - curA;
          while (diff > pi) { diff -= 2 * pi; }
          while (diff < -pi) { diff += 2 * pi; }
          final turn = diff.clamp(-b.homing * 3.1 * dt, b.homing * 3.1 * dt);
          b.vx = sin(curA + turn) * spd; b.vz = cos(curA + turn) * spd;
        }
      }

      b.x += b.vx * dt; b.z += b.vz * dt;
      var remove = false, hitWall = false;

      if (b.x.abs() > arena.halfW - 0.25) {
        if (b.bouncesLeft > 0) { b.x = (b.x >= 0 ? 1 : -1) * (arena.halfW - 0.25); b.vx *= -1; hitWall = true; } else { remove = true; }
      }
      if (b.z.abs() > arena.halfD - 0.25) {
        if (b.bouncesLeft > 0) { b.z = (b.z >= 0 ? 1 : -1) * (arena.halfD - 0.25); b.vz *= -1; hitWall = true; } else { remove = true; }
      }
      if (!remove) {
        for (final w in arena.walls) {
          if ((b.x - w.x).abs() < w.w / 2 + 0.28 * b.scale && (b.z - w.z).abs() < w.d / 2 + 0.28 * b.scale) {
            if (b.bouncesLeft > 0) {
              final ox = w.w / 2 + 0.28 * b.scale - (b.x - w.x).abs();
              final oz = w.d / 2 + 0.28 * b.scale - (b.z - w.z).abs();
              if (ox < oz) b.vx *= -1; else b.vz *= -1;
              hitWall = true;
            } else { remove = true; }
            break;
          }
        }
      }
      if (!remove) {
        for (final bp in arena.bumpers) {
          final dx = b.x - bp.x, dz = b.z - bp.z, d = sqrt(dx * dx + dz * dz);
          if (d < bp.r + 0.28 * b.scale) {
            final nx = dx / max(d, 0.01), nz = dz / max(d, 0.01);
            final dot = b.vx * nx + b.vz * nz;
            b.vx -= 2 * dot * nx; b.vz -= 2 * dot * nz;
            b.x = bp.x + nx * (bp.r + 0.35 * b.scale); b.z = bp.z + nz * (bp.r + 0.35 * b.scale);
          }
        }
      }
      if (!remove && arena.spinners.isNotEmpty) {
        final sp = arena.spinners.first;
        final rx = b.x - sp.x, rz = b.z - sp.z;
        final cA = cos(-spinnerAngle), sA = sin(-spinnerAngle);
        final lx = rx * cA - rz * sA;
        final lz = rx * sA + rz * cA;
        final pad = 0.28 * b.scale;
        if (lx.abs() < sp.len * 0.5 + pad && lz.abs() < sp.width * 0.5 + pad) {
          if (b.bouncesLeft > 0) {
            final nx = -sin(spinnerAngle), nz = cos(spinnerAngle);
            final dot = b.vx * nx + b.vz * nz;
            b.vx -= 2 * dot * nx;
            b.vz -= 2 * dot * nz;
            final push = (lz >= 0 ? 1.0 : -1.0) * (sp.width * 0.5 + pad + 0.14);
            b.x = sp.x + lx * cos(spinnerAngle) - push * sin(spinnerAngle);
            b.z = sp.z + lx * sin(spinnerAngle) + push * cos(spinnerAngle);
            hitWall = true;
          } else {
            _spawnBurst(b.x, 0.95, b.z, b.color, 4, 4);
            remove = true;
          }
        }
      }
      if (hitWall) {
        b.bouncesLeft -= 1;
        b.dmg *= 1 + b.bounceDmgBonus;
        _spawnBurst(b.x, 0.9, b.z, b.color, 4, 4);
        if (b.splitShot && !b.bouncedOnce) { b.bouncedOnce = true; _spawnShards(b); }
      }
      if (!remove) {
        for (final br in barrels) {
          if (!br.alive) continue;
          if (sqrt((b.x - br.x) * (b.x - br.x) + (b.z - br.z) * (b.z - br.z)) < br.r + 0.3) {
            br.hp -= b.dmg;
            if (br.hp <= 0) { br.alive = false; _explode(br.x, br.z, 4.6, 46, 22, b.ownerId, const Color(0xFFFF5A3C)); }
            if (b.pierceLeft <= 0) { remove = true; break; }
          }
        }
      }
      if (!remove) {
        for (var di = decoys.length - 1; di >= 0; di--) {
          final dec = decoys[di];
          if (dec.ownerId == b.ownerId) continue;
          if (sqrt((b.x - dec.x) * (b.x - dec.x) + (b.z - dec.z) * (b.z - dec.z)) < 0.95) {
            _explode(dec.x, dec.z, 3.8, 34, 16, dec.ownerId, const Color(0xFF00ACC1));
            decoys.removeAt(di); remove = true; break;
          }
        }
      }
      if (!remove) {
        for (final p in players) {
          if (p.id == b.ownerId || !p.alive || p.falling || b.hitIds.contains(p.id)) continue;
          final dist = sqrt((b.x - p.x) * (b.x - p.x) + (b.z - p.z) * (b.z - p.z));
          if (p.stats.orbitShields > 0 && dist < 1.72 * p.stats.bodyScale && dist > 0.95 * p.stats.bodyScale) {
            floats.add(FloatTextFx(b.x, 1.8, b.z, 'BLOCK', const Color(0xFF2DD4BF)));
            _spawnBurst(b.x, 1.0, b.z, const Color(0xFF2DD4BF), 5, 5);
            remove = true; break;
          }
          if (dist < 0.72 * p.stats.bodyScale + 0.28 * b.scale) {
            b.hitIds.add(p.id);
            final att = players.where((e) => e.id == b.ownerId).firstOrNull;
            var dmg = b.dmg;
            var crit = false;
            if (b.jackpot) { final m = 1 + _rng.nextDouble() * 2; dmg *= m; crit = m > 2.15; }
            final spd = max(sqrt(b.vx * b.vx + b.vz * b.vz), 1.0);
            _damage(p, att, dmg, (b.vx / spd) * b.knockback, (b.vz / spd) * b.knockback, crit);
            if (att != null) {
              att.hitCount += 1;
              if (att.stats.meteor > 0 && att.hitCount % 5 == 0) meteors.add(MeteorFx(att.id, p.x, p.z));
            }
            if (b.shrink) p.shrinkTimer = 3.2;
            if (b.snare) p.slowTimer = 1.9;
            if (b.poison && zones.length < 40) zones.add(ZoneEntity('poison', b.ownerId, b.x, b.z, 2.3, 3.6));
            if (b.cluster) _explode(b.x, b.z, 3.1, 14, 9, b.ownerId, const Color(0xFFE53935));
            if (b.gravity) {
              shockwaves.add(ShockwaveFx(b.x, b.z, 5.2, 0.34, const Color(0xFF3949AB)));
              for (final other in players) {
                if (other.id == b.ownerId || !other.alive) continue;
                final gx = b.x - other.x, gz = b.z - other.z, gd = sqrt(gx * gx + gz * gz);
                if (gd < 6.5 && gd > 0.2) { other.vx += (gx / gd) * 14; other.vz += (gz / gd) * 14; }
              }
            }
            if (b.chain > 0) {
              for (final other in players) {
                if (other.id == p.id || (att != null && other.id == att.id) || !other.alive) continue;
                if (sqrt((other.x - p.x) * (other.x - p.x) + (other.z - p.z) * (other.z - p.z)) < 7.5) {
                  beams.add(BeamFx(p.x, p.z, other.x, other.z, 0.22, 0.2, const Color(0xFF7DD3FC)));
                  _damage(other, att, dmg * 0.45, 0, 0, false);
                }
              }
            }
            if (b.splitShot && !b.bouncedOnce) _spawnShards(b);
            if (b.pierceLeft > 0) b.pierceLeft--; else { remove = true; break; }
          }
        }
      }
      if (remove) bullets.removeAt(i);
    }
  }

  void _spawnShards(BulletEntity b) {
    final base = atan2(b.vx, b.vz);
    final spd = sqrt(b.vx * b.vx + b.vz * b.vz) * 0.85;
    for (final off in [-0.45, 0.0, 0.45]) {
      bullets.add(BulletEntity(
        ownerId: b.ownerId, color: const Color(0xFFFF9F1C),
        x: b.x, z: b.z, vx: sin(base + off) * spd, vz: cos(base + off) * spd,
        scale: max(0.55, b.scale * 0.6), dmg: b.dmg * 0.42, knockback: b.knockback * 0.4, life: 0.75,
      ));
    }
  }

  void _updateMines(double dt) {
    for (var i = mines.length - 1; i >= 0; i--) {
      final m = mines[i];
      m.life -= dt; m.arm = max(0, m.arm - dt);
      if (m.life <= 0) { mines.removeAt(i); continue; }
      if (m.arm > 0) continue;
      for (final p in players) {
        if (p.id == m.ownerId || !p.alive) continue;
        if (sqrt((p.x - m.x) * (p.x - m.x) + (p.z - m.z) * (p.z - m.z)) < 2.0) {
          _explode(m.x, m.z, 4.2, 34, 18, m.ownerId, const Color(0xFFF59E0B));
          mines.removeAt(i); break;
        }
      }
    }
  }

  void _updateTurrets(double dt) {
    for (var i = turrets.length - 1; i >= 0; i--) {
      final t = turrets[i];
      t.life -= dt; t.fireTimer -= dt;
      if (t.life <= 0) { turrets.removeAt(i); continue; }
      BotEntity? best; var bd = 14.0;
      for (final p in players) {
        if (p.id == t.ownerId || !p.alive || p.cloakTimer > 0) continue;
        final d = sqrt((p.x - t.x) * (p.x - t.x) + (p.z - t.z) * (p.z - t.z));
        if (d < bd) { bd = d; best = p; }
      }
      if (best != null) {
        t.angle = atan2(best.x - t.x, best.z - t.z);
        if (t.fireTimer <= 0) {
          t.fireTimer = 0.62;
          bullets.add(BulletEntity(
            ownerId: t.ownerId, color: t.color,
            x: t.x + sin(t.angle) * 0.9, z: t.z + cos(t.angle) * 0.9,
            vx: sin(t.angle) * 20, vz: cos(t.angle) * 20,
            scale: 0.72, dmg: 11, knockback: 5, life: 1.2,
          ));
        }
      }
    }
  }

  void _updateDecoys(double dt) {
    for (var i = decoys.length - 1; i >= 0; i--) {
      decoys[i].life -= dt;
      if (decoys[i].life <= 0) decoys.removeAt(i);
    }
  }

  void _updateZones(double dt) {
    for (var i = zones.length - 1; i >= 0; i--) {
      zones[i].life -= dt;
      if (zones[i].life <= 0) zones.removeAt(i);
    }
  }

  void _updateMeteors(double dt) {
    for (var i = meteors.length - 1; i >= 0; i--) {
      final m = meteors[i];
      m.y -= 32 * dt;
      if (m.y <= 0.6) {
        _explode(m.x, m.z, 4.8, 38, 22, m.ownerId, const Color(0xFFEA580C));
        meteors.removeAt(i);
      }
    }
  }

  void _explode(double x, double z, double r, double dmg, double knock, String ownerId, Color color) {
    shake = max(shake, 0.45);
    _spawnBurst(x, 0.9, z, color, 14, 11);
    shockwaves.add(ShockwaveFx(x, z, r, 0.34, color));
    final att = players.where((e) => e.id == ownerId).firstOrNull;
    for (final p in players) {
      if (!p.alive || p.falling) continue;
      if (p.id == ownerId && r < 4.5) continue;
      final dx = p.x - x, dz = p.z - z, d = sqrt(dx * dx + dz * dz);
      if (d < r) {
        final f = 1 - (d / r) * 0.5;
        _damage(p, att, dmg * f, (dx / max(d, 0.01)) * knock * f, (dz / max(d, 0.01)) * knock * f, false);
      }
    }
  }

  void _damage(BotEntity target, BotEntity? att, double rawDmg, double kx, double kz, bool crit) {
    if (!target.alive || target.invuln > 0) return;
    var dmg = max(1, rawDmg.round());
    if (target.aegis > 0) {
      final absorb = min(target.aegis, dmg.toDouble());
      target.aegis -= absorb;
      dmg -= absorb.round();
      if (dmg <= 0) {
        floats.add(FloatTextFx(target.x, 2.2, target.z, 'AEGIS', const Color(0xFF10B981)));
        return;
      }
    }
    target.hp -= dmg;
    target.hitFlash = 0.14;
    final res = 1 - target.stats.knockbackResist;
    target.vx += kx * res;
    target.vz += kz * res;
    if (att != null && att.slot == 0 && mode != 'demo' && dmg > biggestHit) biggestHit = dmg;
    _spawnBurst(target.x, 1.1, target.z, target.color, 6, 6);
    floats.add(FloatTextFx(target.x, 2.2, target.z, crit ? '$dmg!' : '-$dmg', crit ? const Color(0xFFFFD54F) : Colors.white, crit: crit));
    shake = max(shake, crit ? 0.3 : 0.14);

    if (att != null && att.alive && att.stats.lifesteal > 0) {
      final heal = (dmg * att.stats.lifesteal).round();
      if (heal > 0) att.hp = min(att.maxHp, att.hp + heal);
    }
    if (att != null && att.alive && target.stats.thornReflect > 0) {
      att.hp -= max(1, (dmg * target.stats.thornReflect).round());
      if (att.hp <= 0) _killPlayer(att, target, 'THORNS');
    }
    if (target.stats.swapHealth > 0 && !target.swapUsed && att != null && att.alive && target.hp > 0 && target.hp / target.maxHp < 0.3) {
      target.swapUsed = true;
      final myR = target.hp / target.maxHp, enR = att.hp / att.maxHp;
      target.hp = max(15, (target.maxHp * enR).roundToDouble());
      att.hp = max(15, (att.maxHp * myR).roundToDouble());
      showBanner('HEALTH SWAP!', const Color(0xFFF4A623));
      shockwaves.add(ShockwaveFx(target.x, target.z, 5.5, 0.36, const Color(0xFFF4A623)));
    }
    if (target.hp <= 0 && target.stats.secondWind > 0 && !target.secondWindUsed) {
      target.secondWindUsed = true;
      target.hp = max(1, (target.maxHp * 0.18).roundToDouble());
      target.invuln = 0.9;
      floats.add(FloatTextFx(target.x, 2.5, target.z, 'REVIVE!', const Color(0xFFFFD166), crit: true));
      shockwaves.add(ShockwaveFx(target.x, target.z, 6.0, 0.4, const Color(0xFFFFD166)));
      return;
    }
    if (target.hp <= 0) _killPlayer(target, att, 'KO!');
  }

  void _killPlayer(BotEntity target, BotEntity? att, String label) {
    if (!target.alive) return;
    target.alive = false; target.hp = 0;
    hitStop = 0.08; shake = 0.65;
    _spawnBurst(target.x, 1.1, target.z, target.color, 22, 13);
    shockwaves.add(ShockwaveFx(target.x, target.z, 4.6, 0.38, target.color));
    floats.add(FloatTextFx(target.x, 2.4, target.z, label, target.color, crit: true));
    if (mode != 'demo' && (fastestKo == null || roundElapsed < fastestKo!)) {
      fastestKo = double.parse(roundElapsed.toStringAsFixed(1));
    }
  }

  void _checkRoundEnd() {
    if (phase != 'playing') return;
    final alive = players.where((p) => p.alive).toList();
    if (alive.length <= 1 || roundTimer <= 0) {
      final winner = alive.isNotEmpty
          ? (List<BotEntity>.from(alive)..sort((a, b) => (b.hp / b.maxHp).compareTo(a.hp / a.maxHp))).first
          : players.first;
      winner.wins += 1;
      lastRoundWinnerId = winner.id;
      showBanner('${winner.name} wins R$round!', winner.color);
      phase = 'round_end';
      phaseTimer = 1.5;
    }
  }

  void _spawnBurst(double x, double y, double z, Color color, int count, double speed) {
    for (var i = 0; i < count; i++) {
      final a = _rng.nextDouble() * pi * 2;
      final s = speed * (0.4 + _rng.nextDouble() * 0.8);
      particles.add(ParticleFx(x, y, z, cos(a) * s, 3 + _rng.nextDouble() * 6, sin(a) * s, 0.35 + _rng.nextDouble() * 0.3, color));
    }
  }

  void _updateFx(double dt) {
    for (var i = particles.length - 1; i >= 0; i--) {
      final pt = particles[i];
      pt.life -= dt; pt.vy -= 18 * dt;
      pt.x += pt.vx * dt; pt.y = max(0.08, pt.y + pt.vy * dt); pt.z += pt.vz * dt;
      if (pt.life <= 0) particles.removeAt(i);
    }
    for (var i = shockwaves.length - 1; i >= 0; i--) {
      shockwaves[i].life -= dt;
      if (shockwaves[i].life <= 0) shockwaves.removeAt(i);
    }
    for (var i = beams.length - 1; i >= 0; i--) {
      beams[i].life -= dt;
      if (beams[i].life <= 0) beams.removeAt(i);
    }
    for (var i = floats.length - 1; i >= 0; i--) {
      final f = floats[i];
      f.life -= dt; f.y += 2.6 * dt;
      if (f.life <= 0) floats.removeAt(i);
    }
  }

  void _updateCamera(double dt) {
    shake = max(0, shake - dt * 2.4);
    if (mode == 'public_client') {
      final me = players.where((p) => p.id == localNetId).firstOrNull;
      final tx = me != null ? me.x.clamp(-arena.halfW + 10, arena.halfW - 10) : 0.0;
      final tz = me != null ? me.z.clamp(-arena.halfD + 8, arena.halfD - 8) : 0.0;
      camX += (tx - camX) * min(1, dt * 6);
      camZ += (tz - camZ) * min(1, dt * 6);
      camZoom = 22;
      return;
    }
    camX += (0 - camX) * min(1, dt * 4);
    camZ += (0 - camZ) * min(1, dt * 4);
    camZoom = 26;
  }

  void _broadcastNetState() {
    onHostState?.call({
      'phase': phase, 'timer': roundTimer, 'zoneRadius': zoneRadius, 'spinnerAngle': spinnerAngle,
      'players': players.map((p) => {
        'id': p.id, 'x': p.x, 'y': p.y, 'z': p.z, 'ax': p.aimX, 'az': p.aimZ,
        'hp': p.hp, 'mhp': p.maxHp, 'w': p.wins, 'al': p.alive, 'c': p.cards,
      }).toList(),
      'bullets': bullets.take(40).map((b) => {'x': b.x, 'z': b.z, 'c': _toHex(b.color), 's': b.scale}).toList(),
    });
  }

  Color _hexColor(String? hex) {
    if (hex == null || hex.isEmpty) return const Color(0xFFFFFFFF);
    final h = hex.replaceAll('#', '');
    if (h.length == 6) return Color(int.parse('FF$h', radix: 16));
    return const Color(0xFFFF5A3C);
  }

  String _toHex(Color c) {
    final v = c.toARGB32() & 0x00FFFFFF;
    return '#${v.toRadixString(16).padLeft(6, '0')}';
  }
}
