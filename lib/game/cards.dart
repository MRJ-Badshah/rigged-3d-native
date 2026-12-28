import 'dart:math';
import 'package:flutter/material.dart';

class CardCategory {
  final String label;
  final Color color;
  const CardCategory(this.label, this.color);
}

const Map<String, CardCategory> cardCategories = {
  'attack': CardCategory('ATTACK', Color(0xFFFF5A3C)),
  'defense': CardCategory('DEFENSE', Color(0xFF14B375)),
  'mobility': CardCategory('MOBILITY', Color(0xFF0EA5E9)),
  'element': CardCategory('ELEMENT', Color(0xFFF59E0B)),
  'trap': CardCategory('TRAP', Color(0xFF00897B)),
  'chaos': CardCategory('CHAOS', Color(0xFFD81B60)),
};

class PowerStats {
  double maxHp = 100;
  double speed = 9.8;
  double damage = 18;
  double fireRate = 3.1;
  double bulletSpeed = 24;
  double bulletScale = 1;
  int multishot = 1;
  int burst = 0;
  int pierce = 0;
  int bounces = 0;
  double bounceDmgBonus = 0;
  double knockback = 11;
  double knockbackResist = 0;
  double bodyScale = 1;
  double dashDist = 5.8;
  double dashCooldown = 1.8;
  int maxDashes = 1;
  int dashBlast = 0;
  int phaseCloak = 0;
  int frostTrail = 0;
  int flameWake = 0;
  int poisonCloud = 0;
  int orbitShields = 0;
  double aegisShield = 0;
  double regenHp = 0;
  double lifesteal = 0;
  int swapHealth = 0;
  int secondWind = 0;
  int gravityPull = 0;
  int repelField = 0;
  int splitShot = 0;
  int homing = 0;
  int chainSpark = 0;
  int shrinkRay = 0;
  int bumperBody = 0;
  int holoDecoy = 0;
  int mineLayer = 0;
  int turret = 0;
  int solarBeam = 0;
  int shockwaveShot = 0;
  int clusterBomb = 0;
  double thornReflect = 0;
  int timeSnare = 0;
  int berserk = 0;
  int meteor = 0;
  int jackpot = 0;
}

class PowerCard {
  final String id;
  final String name;
  final String category;
  final String rarity; // common | rare | mythic
  final Color color;
  final String desc;
  final List<String> tags;
  final IconData icon;
  final void Function(PowerStats s) apply;

  const PowerCard({
    required this.id,
    required this.name,
    required this.category,
    required this.rarity,
    required this.color,
    required this.desc,
    required this.tags,
    required this.icon,
    required this.apply,
  });
}

void _ricochet(PowerStats s) { s.bounces += 2; s.bounceDmgBonus += 0.2; }
void _twinshot(PowerStats s) { s.multishot += 1; }
void _burst(PowerStats s) { s.burst += 2; s.fireRate *= 0.85; }
void _pierce(PowerStats s) { s.pierce += 2; s.bulletSpeed *= 1.35; s.damage *= 1.15; }
void _titan(PowerStats s) { s.bulletScale += 0.55; s.damage *= 1.45; s.knockback *= 1.55; s.fireRate *= 0.84; }
void _shockwave(PowerStats s) { s.shockwaveShot += 1; }
void _split(PowerStats s) { s.splitShot += 1; }
void _homing(PowerStats s) { s.homing += 1; }
void _solar(PowerStats s) { s.solarBeam += 1; }
void _cluster(PowerStats s) { s.clusterBomb += 1; }
void _orbit(PowerStats s) { s.orbitShields += 2; }
void _aegis(PowerStats s) { s.aegisShield += 28; }
void _med(PowerStats s) { s.maxHp += 20; s.regenHp += 8; }
void _vamp(PowerStats s) { s.lifesteal += 0.30; }
void _giant(PowerStats s) { s.maxHp = (s.maxHp * 1.4).roundToDouble(); s.bodyScale *= 1.18; s.knockbackResist += 0.28; }
void _boots(PowerStats s) { s.bumperBody += 1; s.knockbackResist += 0.35; }
void _thorn(PowerStats s) { s.thornReflect += 0.35; }
void _second(PowerStats s) { s.secondWind += 1; }
void _blink(PowerStats s) { s.dashDist *= 1.45; s.dashCooldown *= 0.72; s.dashBlast += 1; }
void _doubleDash(PowerStats s) { s.maxDashes += 1; s.speed *= 1.14; }
void _cloak(PowerStats s) { s.phaseCloak += 1; }
void _overclock(PowerStats s) { s.fireRate *= 1.42; s.speed *= 1.18; }
void _frost(PowerStats s) { s.frostTrail += 1; }
void _flame(PowerStats s) { s.flameWake += 1; }
void _poison(PowerStats s) { s.poisonCloud += 1; }
void _chain(PowerStats s) { s.chainSpark += 1; }
void _snare(PowerStats s) { s.timeSnare += 1; }
void _decoy(PowerStats s) { s.holoDecoy += 1; }
void _mine(PowerStats s) { s.mineLayer += 1; }
void _turret(PowerStats s) { s.turret += 1; }
void _swap(PowerStats s) { s.swapHealth += 1; }
void _gravity(PowerStats s) { s.gravityPull += 1; }
void _repel(PowerStats s) { s.repelField += 1; }
void _glass(PowerStats s) { s.damage *= 1.7; s.bulletSpeed *= 1.18; s.maxHp = max(50, (s.maxHp * 0.8).roundToDouble()); }
void _berserk(PowerStats s) { s.berserk += 1; }
void _shrink(PowerStats s) { s.shrinkRay += 1; }
void _meteor(PowerStats s) { s.meteor += 1; }
void _jackpot(PowerStats s) { s.jackpot += 1; }

const List<PowerCard> allCards = [
  // ATTACK
  PowerCard(id: 'ricochet', name: 'Ricochet Mirror', category: 'attack', rarity: 'common', color: Color(0xFF2573F5), desc: 'Shots bounce off walls +2 times and gain +20% damage each bounce.', tags: ['+2 BOUNCES', '+20%/HIT'], icon: Icons.call_made, apply: _ricochet),
  PowerCard(id: 'twinshot', name: 'Twin Barrel', category: 'attack', rarity: 'rare', color: Color(0xFFFF5A3C), desc: 'Fire an extra angled projectile with every trigger pull.', tags: ['+1 SHOT', 'SPREAD'], icon: Icons.double_arrow, apply: _twinshot),
  PowerCard(id: 'burstvolley', name: 'Burst Volley', category: 'attack', rarity: 'rare', color: Color(0xFFF97316), desc: 'Rapidly unload a 3-round volley with every shot.', tags: ['3-ROUND', 'RAPID'], icon: Icons.more_horiz, apply: _burst),
  PowerCard(id: 'piercingrail', name: 'Piercing Rail', category: 'attack', rarity: 'rare', color: Color(0xFF64748B), desc: 'High-velocity slugs pierce straight through enemies and barrels.', tags: ['PIERCE', '+35% SPD'], icon: Icons.arrow_forward, apply: _pierce),
  PowerCard(id: 'titanround', name: 'Titan Cannon', category: 'attack', rarity: 'rare', color: Color(0xFFE65100), desc: 'Huge cannonball shots with +45% damage and massive knockback.', tags: ['+45% DMG', 'BIG KNOCK'], icon: Icons.brightness_1, apply: _titan),
  PowerCard(id: 'shockwavering', name: 'Pulse Wave', category: 'attack', rarity: 'common', color: Color(0xFF0284C7), desc: 'Every 4th shot unleashes a radial knockback shockwave around you.', tags: ['EVERY 4TH', 'AOE RING'], icon: Icons.wifi_tethering, apply: _shockwave),
  PowerCard(id: 'splitcore', name: 'Split Core', category: 'attack', rarity: 'rare', color: Color(0xFFEF6C00), desc: 'Shots split into 3 mini-shards on first bounce or impact.', tags: ['3 SHARDS', 'SPRAY'], icon: Icons.call_split, apply: _split),
  PowerCard(id: 'homing', name: 'Homing Pulse', category: 'attack', rarity: 'rare', color: Color(0xFF2573F5), desc: 'Projectiles gently curve toward the nearest rival mid-flight.', tags: ['AUTO-CURVE', 'TRACK'], icon: Icons.track_changes, apply: _homing),
  PowerCard(id: 'solarbeam', name: 'Solar Beam', category: 'attack', rarity: 'mythic', color: Color(0xFFF59E0B), desc: 'Every 3rd shot blasts an instant piercing laser through cover!', tags: ['PIERCE', 'EVERY 3RD'], icon: Icons.wb_sunny, apply: _solar),
  PowerCard(id: 'cluster', name: 'Cluster Nova', category: 'attack', rarity: 'rare', color: Color(0xFFE53935), desc: 'Projectiles burst into an explosive shockwave damaging nearby foes.', tags: ['AOE BOOM', 'BLAST'], icon: Icons.flare, apply: _cluster),
  // DEFENSE
  PowerCard(id: 'orbitshield', name: 'Orbit Shields', category: 'defense', rarity: 'rare', color: Color(0xFF14B375), desc: 'Summon +2 spinning 3D shields around you to block bullets.', tags: ['+2 SHIELDS', 'BLOCK'], icon: Icons.shield, apply: _orbit),
  PowerCard(id: 'shieldpulse', name: 'Aegis Barrier', category: 'defense', rarity: 'rare', color: Color(0xFF10B981), desc: 'Regenerating shield shell absorbs 28 damage every 8s.', tags: ['28 SHIELD', 'REGEN 8S'], icon: Icons.verified_user, apply: _aegis),
  PowerCard(id: 'meddrone', name: 'Med Drone', category: 'defense', rarity: 'common', color: Color(0xFF22C55E), desc: '+20 Max HP and heals +8 HP every 3.5 seconds.', tags: ['+20 HP', 'AUTO-HEAL'], icon: Icons.local_hospital, apply: _med),
  PowerCard(id: 'vampire', name: 'Vampire Core', category: 'defense', rarity: 'rare', color: Color(0xFFC62828), desc: 'Restore 30% of all damage dealt directly back as Health.', tags: ['+30% HEAL', 'LEECH'], icon: Icons.favorite, apply: _vamp),
  PowerCard(id: 'giantmode', name: 'Juggernaut', category: 'defense', rarity: 'common', color: Color(0xFF455A64), desc: '+40% Max HP, larger bot frame, and heavy dash ramming.', tags: ['+40% HP', 'HEAVY'], icon: Icons.security, apply: _giant),
  PowerCard(id: 'bouncyboots', name: 'Bumper Boots', category: 'defense', rarity: 'common', color: Color(0xFF14B375), desc: 'Enemies touching you bounce back and you resist knockback.', tags: ['REPEL', 'ANTI-FALL'], icon: Icons.vertical_align_top, apply: _boots),
  PowerCard(id: 'mirrorarmor', name: 'Thorn Plate', category: 'defense', rarity: 'common', color: Color(0xFF546E7A), desc: 'Reflects 35% of incoming damage straight back at the attacker.', tags: ['35% REFLECT', 'ARMOR'], icon: Icons.brightness_high, apply: _thorn),
  PowerCard(id: 'secondwind', name: 'Second Wind', category: 'defense', rarity: 'mythic', color: Color(0xFFF4A623), desc: 'Survive fatal damage once per round at 18% HP with a knockback burst.', tags: ['REVIVE', '1X/ROUND'], icon: Icons.autorenew, apply: _second),
  // MOBILITY
  PowerCard(id: 'blinkdash', name: 'Blink Blast', category: 'mobility', rarity: 'common', color: Color(0xFF00897B), desc: 'Dash goes farther, cools faster, and drops a shockwave.', tags: ['BLINK', 'SHOCKWAVE'], icon: Icons.bolt, apply: _blink),
  PowerCard(id: 'doubledash', name: 'Twin Thruster', category: 'mobility', rarity: 'rare', color: Color(0xFF0EA5E9), desc: 'Gain +1 extra dash charge and +14% base move speed.', tags: ['+1 CHARGE', '+14% SPD'], icon: Icons.fast_forward, apply: _doubleDash),
  PowerCard(id: 'phasecloak', name: 'Phase Cloak', category: 'mobility', rarity: 'rare', color: Color(0xFF38BDF8), desc: 'Dashing turns you ghostly transparent with a 1.8s speed burst.', tags: ['STEALTH', '+35% BURST'], icon: Icons.visibility_off, apply: _cloak),
  PowerCard(id: 'overclock', name: 'Overclock', category: 'mobility', rarity: 'common', color: Color(0xFFFF5A3C), desc: '+42% fire rate and +18% movement speed.', tags: ['+42% RATE', '+18% SPD'], icon: Icons.speed, apply: _overclock),
  // ELEMENT
  PowerCard(id: 'frosttrail', name: 'Frost Trail', category: 'element', rarity: 'common', color: Color(0xFF0EA5E9), desc: 'Moving leaves ice patches that chill and slow enemies.', tags: ['ICE FLOOR', '-40% SLOW'], icon: Icons.ac_unit, apply: _frost),
  PowerCard(id: 'flamewake', name: 'Flame Wake', category: 'element', rarity: 'rare', color: Color(0xFFF97316), desc: 'Dashing leaves scorching fire patches burning enemies.', tags: ['FIRE TRAIL', 'BURN DOT'], icon: Icons.local_fire_department, apply: _flame),
  PowerCard(id: 'poisoncloud', name: 'Toxic Mist', category: 'element', rarity: 'rare', color: Color(0xFF65A30D), desc: 'Hits release lingering acid clouds dealing damage over time.', tags: ['ACID CLOUD', 'POISON'], icon: Icons.cloud, apply: _poison),
  PowerCard(id: 'chainspark', name: 'Chain Spark', category: 'element', rarity: 'rare', color: Color(0xFF0288D1), desc: 'Hits arc live electricity to enemies within 7 meters.', tags: ['LIGHTNING', 'ARC DMG'], icon: Icons.flash_on, apply: _chain),
  PowerCard(id: 'timesnare', name: 'Time Snare', category: 'element', rarity: 'common', color: Color(0xFF1E88E5), desc: 'Hits slow the target by 45% for 1.8 seconds.', tags: ['SLOW HIT', 'CONTROL'], icon: Icons.hourglass_bottom, apply: _snare),
  // TRAP
  PowerCard(id: 'decoy', name: 'Holo Decoy', category: 'trap', rarity: 'rare', color: Color(0xFF0097A7), desc: 'Dashing leaves a glowing decoy that detonates if shot.', tags: ['CLONE', 'TRAP'], icon: Icons.people_outline, apply: _decoy),
  PowerCard(id: 'minelayer', name: 'Mine Layer', category: 'trap', rarity: 'common', color: Color(0xFFB45309), desc: 'Dashing drops a proximity mine that explodes on contact.', tags: ['PROX MINE', 'BLAST'], icon: Icons.adjust, apply: _mine),
  PowerCard(id: 'laserturret', name: 'Auto Turret', category: 'trap', rarity: 'mythic', color: Color(0xFF0D9488), desc: 'Dashing deploys a mini turret that auto-fires for 6.5s!', tags: ['SUMMON', 'AUTO-FIRE'], icon: Icons.gps_fixed, apply: _turret),
  // CHAOS
  PowerCard(id: 'swaphealth', name: 'Health Swap', category: 'chaos', rarity: 'mythic', color: Color(0xFFF4A623), desc: 'Once per round, below 30% HP swaps health with attacker!', tags: ['1X/ROUND', 'REVERSE'], icon: Icons.swap_horiz, apply: _swap),
  PowerCard(id: 'gravitypull', name: 'Gravity Well', category: 'chaos', rarity: 'rare', color: Color(0xFF3949AB), desc: 'Hits create a vortex pulse that yanks enemies inward.', tags: ['PULL', 'VORTEX'], icon: Icons.cyclone, apply: _gravity),
  PowerCard(id: 'magnetrepel', name: 'Deflect Field', category: 'chaos', rarity: 'rare', color: Color(0xFF0369A1), desc: 'Force field bends incoming enemy shots gently away.', tags: ['CURVE AWAY', 'FIELD'], icon: Icons.waves, apply: _repel),
  PowerCard(id: 'glasscannon', name: 'Glass Cannon', category: 'chaos', rarity: 'mythic', color: Color(0xFFD81B60), desc: '+70% damage and faster shots, but -20% maximum HP.', tags: ['+70% DMG', '-20% HP'], icon: Icons.diamond, apply: _glass),
  PowerCard(id: 'berserk', name: 'Berserk Core', category: 'chaos', rarity: 'rare', color: Color(0xFFBE123C), desc: 'Deal up to +80% bonus damage as your HP drops!', tags: ['LOW HP DMG', 'RAGE'], icon: Icons.whatshot, apply: _berserk),
  PowerCard(id: 'shrinkray', name: 'Shrink Ray', category: 'chaos', rarity: 'common', color: Color(0xFF00ACC1), desc: 'Hits shrink your opponent and cut their damage by 25%.', tags: ['SHRINK', '-25% DMG'], icon: Icons.compress, apply: _shrink),
  PowerCard(id: 'meteorstrike', name: 'Sky Meteor', category: 'chaos', rarity: 'mythic', color: Color(0xFFEA580C), desc: 'Every 5th hit drops a flaming sky meteor on the target!', tags: ['SKY DROP', 'MASSIVE AOE'], icon: Icons.public, apply: _meteor),
  PowerCard(id: 'jackpot', name: 'Jackpot Dice', category: 'chaos', rarity: 'mythic', color: Color(0xFFF4A623), desc: 'Every shot rolls 1x to 3x damage with golden crits!', tags: ['1X-3X DMG', 'CRIT'], icon: Icons.casino, apply: _jackpot),
];

final Map<String, PowerCard> cardMap = {for (final c in allCards) c.id: c};

PowerStats computeStats(List<String> cardIds) {
  final s = PowerStats();
  for (final id in cardIds) {
    cardMap[id]?.apply(s);
  }
  s.fireRate = min(s.fireRate, 10);
  s.speed = min(s.speed, 17);
  s.bodyScale = min(s.bodyScale, 1.55);
  s.bulletScale = min(s.bulletScale, 2.4);
  s.multishot = min(s.multishot, 6);
  s.burst = min(s.burst, 4);
  s.maxDashes = min(s.maxDashes, 3);
  s.orbitShields = min(s.orbitShields, 6);
  s.knockbackResist = min(s.knockbackResist, 0.78);
  s.lifesteal = min(s.lifesteal, 0.85);
  s.thornReflect = min(s.thornReflect, 0.75);
  return s;
}

List<PowerCard> rollDraftChoices({int count = 3, List<String> ownedIds = const []}) {
  final rng = Random();
  final pool = allCards.map((c) {
    var w = c.rarity == 'common' ? 1.05 : c.rarity == 'rare' ? 1.15 : 0.82;
    final copies = ownedIds.where((id) => id == c.id).length;
    if (copies > 0 && (c.id == 'swaphealth' || c.id == 'secondwind')) w *= 0.25;
    if (copies >= 2) w *= 0.38;
    return MapEntry(c, w);
  }).toList();

  final picked = <PowerCard>[];
  while (picked.length < count && pool.isNotEmpty) {
    final total = pool.fold<double>(0, (sum, e) => sum + e.value);
    var r = rng.nextDouble() * total;
    var idx = 0;
    for (var i = 0; i < pool.length; i++) {
      r -= pool[i].value;
      if (r <= 0) {
        idx = i;
        break;
      }
    }
    picked.add(pool[idx].key);
    pool.removeAt(idx);
  }
  return picked;
}
