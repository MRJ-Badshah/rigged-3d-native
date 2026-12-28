import 'package:flutter/material.dart';

class ArenaWall {
  final double x, z, w, d, h;
  const ArenaWall(this.x, this.z, this.w, this.d, this.h);
}

class ArenaBumper {
  final double x, z, r;
  const ArenaBumper(this.x, this.z, this.r);
}

class ArenaPit {
  final double x, z, w, d;
  const ArenaPit(this.x, this.z, this.w, this.d);
}

class ArenaSpinner {
  final double x, z, len, width, speed, h;
  const ArenaSpinner(this.x, this.z, this.len, this.width, this.speed, this.h);
}

class ArenaPoint {
  final double x, z;
  const ArenaPoint(this.x, this.z);
}

class ArenaDef {
  final String id;
  final String name;
  final bool isBig;
  final double halfW;
  final double halfD;
  final Color accent;
  final Color wall;
  final Color floorA;
  final Color floorB;
  final List<ArenaPoint> spawns;
  final List<ArenaWall> walls;
  final List<ArenaBumper> bumpers;
  final List<ArenaPoint> barrels;
  final List<ArenaPit> pits;
  final List<ArenaSpinner> spinners;

  const ArenaDef({
    required this.id,
    required this.name,
    this.isBig = false,
    required this.halfW,
    required this.halfD,
    required this.accent,
    required this.wall,
    required this.floorA,
    required this.floorB,
    required this.spawns,
    required this.walls,
    required this.bumpers,
    required this.barrels,
    required this.pits,
    required this.spinners,
  });
}

class TimePreset {
  final String id;
  final String label;
  final List<Color> sky;
  final Color lampGlow;
  final double lampAlpha;
  final Color shadowColor;
  final bool stars;
  final double shadeFactor;

  const TimePreset({
    required this.id,
    required this.label,
    required this.sky,
    required this.lampGlow,
    required this.lampAlpha,
    required this.shadowColor,
    required this.stars,
    required this.shadeFactor,
  });
}

const Map<String, TimePreset> timePresets = {
  'day': TimePreset(
    id: 'day',
    label: 'DAY',
    sky: [Color(0xFF3A6EA5), Color(0xFF7EB2DD), Color(0xFFD9E6EC), Color(0xFFF5DCC2)],
    lampGlow: Color(0xFFFFF6D8),
    lampAlpha: 0.0,
    shadowColor: Color(0x48101824),
    stars: false,
    shadeFactor: 1.0,
  ),
  'evening': TimePreset(
    id: 'evening',
    label: 'EVENING',
    sky: [Color(0xFF232A4F), Color(0xFF6B426B), Color(0xFFD96B52), Color(0xFFF7A75B)],
    lampGlow: Color(0xFFFFAA55),
    lampAlpha: 0.42,
    shadowColor: Color(0x60201424),
    stars: false,
    shadeFactor: 0.86,
  ),
  'night': TimePreset(
    id: 'night',
    label: 'NIGHT',
    sky: [Color(0xFF050914), Color(0xFF0B1426), Color(0xFF13223B), Color(0xFF1B2F4D)],
    lampGlow: Color(0xFFA8D5FF),
    lampAlpha: 0.52,
    shadowColor: Color(0x70040810),
    stars: true,
    shadeFactor: 0.68,
  ),
};

const List<String> arenaList = [
  'courtyard',
  'crossfire',
  'bumperpit',
  'skybridge',
  'reactor',
  'pinball',
  'twinfort',
  'canyondrop',
];

const String publicArenaId = 'megacitadel';

const Map<String, ArenaDef> arenaDefs = {
  'courtyard': ArenaDef(
    id: 'courtyard', name: 'COURTYARD', halfW: 16, halfD: 12,
    accent: Color(0xFFFF5A3C), wall: Color(0xFF324152), floorA: Color(0xFFEBE4D6), floorB: Color(0xFFDFD6C4),
    spawns: [ArenaPoint(-12, -7.5), ArenaPoint(12, 7.5), ArenaPoint(12, -7.5), ArenaPoint(-12, 7.5)],
    walls: [ArenaWall(-6.5, -3.8, 2.2, 2.2, 2.1), ArenaWall(6.5, 3.8, 2.2, 2.2, 2.1), ArenaWall(6.5, -3.8, 2.2, 2.2, 2.1), ArenaWall(-6.5, 3.8, 2.2, 2.2, 2.1), ArenaWall(0, 0, 3.6, 1.4, 1.5)],
    bumpers: [],
    barrels: [ArenaPoint(0, -5.5), ArenaPoint(0, 5.5)],
    pits: [],
    spinners: [],
  ),
  'crossfire': ArenaDef(
    id: 'crossfire', name: 'CROSSFIRE', halfW: 16.5, halfD: 12.5,
    accent: Color(0xFF2573F5), wall: Color(0xFF283646), floorA: Color(0xFFDCE6EE), floorB: Color(0xFFCBD8E4),
    spawns: [ArenaPoint(-13, 0), ArenaPoint(13, 0), ArenaPoint(0, -9.2), ArenaPoint(0, 9.2)],
    walls: [ArenaWall(-6.2, -5.2, 4.0, 1.5, 2.0), ArenaWall(6.2, 5.2, 4.0, 1.5, 2.0), ArenaWall(6.2, -5.2, 4.0, 1.5, 2.0), ArenaWall(-6.2, 5.2, 4.0, 1.5, 2.0)],
    bumpers: [ArenaBumper(-10.5, -6.5, 1.15), ArenaBumper(10.5, 6.5, 1.15), ArenaBumper(10.5, -6.5, 1.15), ArenaBumper(-10.5, 6.5, 1.15)],
    barrels: [],
    pits: [],
    spinners: [ArenaSpinner(0, 0, 8.6, 0.75, 0.72, 1.4)],
  ),
  'bumperpit': ArenaDef(
    id: 'bumperpit', name: 'BUMPER PIT', halfW: 15.5, halfD: 12.5,
    accent: Color(0xFFF4A623), wall: Color(0xFF3C312B), floorA: Color(0xFFF2E8D8), floorB: Color(0xFFE6D8C0),
    spawns: [ArenaPoint(-12, -8), ArenaPoint(12, 8), ArenaPoint(12, -8), ArenaPoint(-12, 8)],
    walls: [ArenaWall(0, -6.5, 3.4, 1.4, 1.8), ArenaWall(0, 6.5, 3.4, 1.4, 1.8)],
    bumpers: [ArenaBumper(0, 0, 1.55), ArenaBumper(-6.2, -3.2, 1.15), ArenaBumper(6.2, 3.2, 1.15), ArenaBumper(6.2, -3.2, 1.15), ArenaBumper(-6.2, 3.2, 1.15)],
    barrels: [ArenaPoint(-10.5, 0), ArenaPoint(10.5, 0), ArenaPoint(0, -3.5), ArenaPoint(0, 3.5)],
    pits: [],
    spinners: [],
  ),
  'skybridge': ArenaDef(
    id: 'skybridge', name: 'SKY BRIDGE', halfW: 16.5, halfD: 12,
    accent: Color(0xFF14B375), wall: Color(0xFF263A35), floorA: Color(0xFFE4EBE6), floorB: Color(0xFFD1DFD5),
    spawns: [ArenaPoint(-12.8, -7.2), ArenaPoint(12.8, 7.2), ArenaPoint(12.8, -7.2), ArenaPoint(-12.8, 7.2)],
    walls: [ArenaWall(-8.8, 0, 1.8, 3.6, 2.1), ArenaWall(8.8, 0, 1.8, 3.6, 2.1), ArenaWall(0, 0, 2.2, 2.2, 1.8)],
    bumpers: [ArenaBumper(-4.4, 0, 0.95), ArenaBumper(4.4, 0, 0.95)],
    barrels: [ArenaPoint(0, -7.6), ArenaPoint(0, 7.6)],
    pits: [ArenaPit(-4.4, -5.4, 3.4, 3.2), ArenaPit(4.4, -5.4, 3.4, 3.2), ArenaPit(-4.4, 5.4, 3.4, 3.2), ArenaPit(4.4, 5.4, 3.4, 3.2)],
    spinners: [],
  ),
  'reactor': ArenaDef(
    id: 'reactor', name: 'REACTOR CORE', halfW: 17, halfD: 13,
    accent: Color(0xFF0EA5E9), wall: Color(0xFF1F2E3D), floorA: Color(0xFFE1E8EE), floorB: Color(0xFFCFDAE4),
    spawns: [ArenaPoint(-13.5, -8.5), ArenaPoint(13.5, 8.5), ArenaPoint(13.5, -8.5), ArenaPoint(-13.5, 8.5)],
    walls: [ArenaWall(-9.5, -4.5, 1.6, 4.2, 2.2), ArenaWall(9.5, 4.5, 1.6, 4.2, 2.2), ArenaWall(-9.5, 4.5, 1.6, 4.2, 2.2), ArenaWall(9.5, -4.5, 1.6, 4.2, 2.2), ArenaWall(0, -8.2, 4.6, 1.3, 1.8), ArenaWall(0, 8.2, 4.6, 1.3, 1.8)],
    bumpers: [ArenaBumper(0, 0, 2.1)],
    barrels: [ArenaPoint(-5.4, 0), ArenaPoint(5.4, 0)],
    pits: [],
    spinners: [ArenaSpinner(0, 0, 10.6, 0.72, -0.64, 1.35)],
  ),
  'pinball': ArenaDef(
    id: 'pinball', name: 'PINBALL ALLEY', halfW: 17, halfD: 12,
    accent: Color(0xFFE11D48), wall: Color(0xFF3B242C), floorA: Color(0xFFF5EAE0), floorB: Color(0xFFE9D8C9),
    spawns: [ArenaPoint(-13.8, -7.5), ArenaPoint(13.8, 7.5), ArenaPoint(13.8, -7.5), ArenaPoint(-13.8, 7.5)],
    walls: [ArenaWall(0, -9, 2.2, 2.2, 1.8), ArenaWall(0, 9, 2.2, 2.2, 1.8)],
    bumpers: [ArenaBumper(-8.5, -5.2, 1.25), ArenaBumper(-8.5, 5.2, 1.25), ArenaBumper(8.5, -5.2, 1.25), ArenaBumper(8.5, 5.2, 1.25), ArenaBumper(-3.5, 0, 1.35), ArenaBumper(3.5, 0, 1.35), ArenaBumper(0, -4.2, 1.0), ArenaBumper(0, 4.2, 1.0)],
    barrels: [ArenaPoint(-12, 0), ArenaPoint(12, 0), ArenaPoint(0, 0)],
    pits: [],
    spinners: [],
  ),
  'twinfort': ArenaDef(
    id: 'twinfort', name: 'TWIN FORTRESS', halfW: 17.5, halfD: 12.5,
    accent: Color(0xFFF59E0B), wall: Color(0xFF2E3440), floorA: Color(0xFFEAE5DA), floorB: Color(0xFFDCD5C7),
    spawns: [ArenaPoint(-14.2, 0), ArenaPoint(14.2, 0), ArenaPoint(-14.2, -8), ArenaPoint(14.2, 8)],
    walls: [ArenaWall(-9.5, -4.5, 1.6, 4.6, 2.3), ArenaWall(-9.5, 4.5, 1.6, 4.6, 2.3), ArenaWall(9.5, -4.5, 1.6, 4.6, 2.3), ArenaWall(9.5, 4.5, 1.6, 4.6, 2.3), ArenaWall(0, -6.2, 3.8, 1.5, 1.7), ArenaWall(0, 6.2, 3.8, 1.5, 1.7), ArenaWall(0, 0, 2.2, 2.2, 2.1)],
    bumpers: [],
    barrels: [ArenaPoint(-4.6, -2.8), ArenaPoint(4.6, 2.8), ArenaPoint(-4.6, 2.8), ArenaPoint(4.6, -2.8)],
    pits: [],
    spinners: [],
  ),
  'canyondrop': ArenaDef(
    id: 'canyondrop', name: 'CANYON DROP', halfW: 17.5, halfD: 12.5,
    accent: Color(0xFFDC2626), wall: Color(0xFF3C2E2A), floorA: Color(0xFFEBE4DC), floorB: Color(0xFFDDD2C6),
    spawns: [ArenaPoint(-14, -8.5), ArenaPoint(14, 8.5), ArenaPoint(14, -8.5), ArenaPoint(-14, 8.5)],
    walls: [ArenaWall(-6.8, 0, 2.2, 2.2, 2.0), ArenaWall(6.8, 0, 2.2, 2.2, 2.0), ArenaWall(0, -7.8, 3.2, 1.4, 1.8), ArenaWall(0, 7.8, 3.2, 1.4, 1.8)],
    bumpers: [ArenaBumper(0, 0, 1.3)],
    barrels: [ArenaPoint(-11, 0), ArenaPoint(11, 0)],
    pits: [ArenaPit(-5.5, -6.2, 3.4, 3.2), ArenaPit(5.5, 6.2, 3.4, 3.2), ArenaPit(5.5, -6.2, 3.4, 3.2), ArenaPit(-5.5, 6.2, 3.4, 3.2), ArenaPit(-11.5, -4.2, 2.6, 2.4), ArenaPit(11.5, 4.2, 2.6, 2.4)],
    spinners: [],
  ),
  'megacitadel': ArenaDef(
    id: 'megacitadel', name: 'MEGA CITADEL', isBig: true, halfW: 36, halfD: 26,
    accent: Color(0xFFFF5A3C), wall: Color(0xFF223040), floorA: Color(0xFFE6EAEF), floorB: Color(0xFFD5DDE6),
    spawns: [
      ArenaPoint(-29, -19), ArenaPoint(29, -19), ArenaPoint(-29, 19), ArenaPoint(29, 19),
      ArenaPoint(0, -21), ArenaPoint(0, 21), ArenaPoint(-30, 0), ArenaPoint(30, 0),
      ArenaPoint(-15, -18), ArenaPoint(15, 18), ArenaPoint(15, -18), ArenaPoint(-15, 18),
    ],
    walls: [
      ArenaWall(-20, -11, 5.2, 2.0, 2.4), ArenaWall(-20, -16, 2.0, 4.2, 2.4),
      ArenaWall(20, 11, 5.2, 2.0, 2.4), ArenaWall(20, 16, 2.0, 4.2, 2.4),
      ArenaWall(20, -11, 5.2, 2.0, 2.4), ArenaWall(20, -16, 2.0, 4.2, 2.4),
      ArenaWall(-20, 11, 5.2, 2.0, 2.4), ArenaWall(-20, 16, 2.0, 4.2, 2.4),
      ArenaWall(-11, -6, 3.0, 3.0, 2.6), ArenaWall(11, 6, 3.0, 3.0, 2.6),
      ArenaWall(11, -6, 3.0, 3.0, 2.6), ArenaWall(-11, 6, 3.0, 3.0, 2.6),
      ArenaWall(0, -14, 6.5, 1.8, 2.0), ArenaWall(0, 14, 6.5, 1.8, 2.0),
      ArenaWall(-24, 0, 2.0, 6.4, 2.2), ArenaWall(24, 0, 2.0, 6.4, 2.2),
    ],
    bumpers: [
      ArenaBumper(-6.2, 0, 1.4), ArenaBumper(6.2, 0, 1.4), ArenaBumper(0, -6.8, 1.4), ArenaBumper(0, 6.8, 1.4),
      ArenaBumper(-29, -10, 1.2), ArenaBumper(29, 10, 1.2), ArenaBumper(29, -10, 1.2), ArenaBumper(-29, 10, 1.2),
    ],
    barrels: [
      ArenaPoint(-15, 0), ArenaPoint(15, 0), ArenaPoint(0, -10.5), ArenaPoint(0, 10.5),
      ArenaPoint(-22, -19), ArenaPoint(22, 19), ArenaPoint(22, -19), ArenaPoint(-22, 19),
      ArenaPoint(-8, -13), ArenaPoint(8, 13), ArenaPoint(8, -13), ArenaPoint(-8, 13),
    ],
    pits: [ArenaPit(-16, -10, 2.8, 2.6), ArenaPit(16, 10, 2.8, 2.6)],
    spinners: [ArenaSpinner(0, 0, 11.2, 0.85, 0.58, 1.5)],
  ),
};
