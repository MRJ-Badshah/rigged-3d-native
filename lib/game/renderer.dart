import 'dart:math';
import 'package:flutter/material.dart';
import 'arenas.dart';
import 'engine.dart';

class ArenaPainter extends CustomPainter {
  final RiggedNativeEngine engine;
  ArenaPainter(this.engine) : super(repaint: engine);

  @override
  void paint(Canvas canvas, Size size) {
    final preset = timePresets[engine.timeOfDay] ?? timePresets['day']!;
    final arena = engine.arena;

    // 1. Sky Gradient
    final skyRect = Offset.zero & size;
    canvas.drawRect(
      skyRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: preset.sky,
        ).createShader(skyRect),
    );

    if (preset.stars) {
      final starPaint = Paint()..color = Colors.white70;
      for (var i = 0; i < 42; i++) {
        final sx = ((i * 197.3) % size.width);
        final sy = ((i * 83.1) % (size.height * 0.45));
        canvas.drawCircle(Offset(sx, sy), (i % 3 == 0) ? 1.8 : 1.0, starPaint);
      }
    }

    // 2. Projection Transform (clean angled 3D isometric-perspective!)
    final fitX = size.width / (arena.isBig ? 28.0 : (arena.halfW * 2.28));
    final fitY = size.height / (arena.isBig ? 20.0 : (arena.halfD * 2.55));
    final scale = min(fitX, fitY);
    final shX = (sin(engine.time * 61) * engine.shake * 8);
    final shY = (cos(engine.time * 53) * engine.shake * 6);
    final origin = Offset(size.width * 0.5 + shX, size.height * 0.53 + shY);
    final camX = engine.camX;
    final camZ = engine.camZ;

    Offset p3(double x, double y, double z) {
      final dx = x - camX;
      final dz = z - camZ;
      final persp = 1.0 + dz * 0.012;
      return Offset(
        origin.dx + dx * scale * persp,
        origin.dy + (dz * 0.78 - y * 0.92) * scale * persp,
      );
    }

    void drawPoly(List<Offset> pts, Color color) {
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = color);
    }

    // 3. Under-slab 3D thickness
    final hw = arena.halfW, hd = arena.halfD;
    drawPoly([p3(-hw - 0.6, 0, hd + 0.6), p3(hw + 0.6, 0, hd + 0.6), p3(hw + 0.6, -2.2, hd + 0.6), p3(-hw - 0.6, -2.2, hd + 0.6)], _darken(arena.wall, 0.45));
    drawPoly([p3(-hw - 0.6, 0, -hd - 0.6), p3(hw + 0.6, 0, -hd - 0.6), p3(hw + 0.6, 0, hd + 0.6), p3(-hw - 0.6, 0, hd + 0.6)], arena.wall);

    // 4. Playable checkerboard tile floor
    final tilesX = (hw * 2 / 2.5).round();
    final tilesZ = (hd * 2 / 2.5).round();
    final tw = hw * 2 / tilesX, td = hd * 2 / tilesZ;
    final tileA = _tint(arena.floorA, preset.shadeFactor);
    final tileB = _tint(arena.floorB, preset.shadeFactor);
    for (var iz = 0; iz < tilesZ; iz++) {
      for (var ix = 0; ix < tilesX; ix++) {
        final x0 = -hw + ix * tw, z0 = -hd + iz * td;
        drawPoly([p3(x0, 0, z0), p3(x0 + tw, 0, z0), p3(x0 + tw, 0, z0 + td), p3(x0, 0, z0 + td)], (ix + iz).isEven ? tileA : tileB);
      }
    }

    // Center court ring
    final centerRingPts = <Offset>[];
    final rr = arena.isBig ? 5.0 : 2.8;
    for (var i = 0; i < 32; i++) {
      final a = (i / 32) * pi * 2;
      centerRingPts.add(p3(cos(a) * rr, 0.02, sin(a) * rr));
    }
    final crPath = Path()..addPolygon(centerRingPts, true);
    canvas.drawPath(crPath, Paint()..color = arena.accent.withValues(alpha: 0.45)..style = PaintingStyle.stroke..strokeWidth = 3.2);

    // Pits
    for (final pit in arena.pits) {
      drawPoly([
        p3(pit.x - pit.w / 2, 0.01, pit.z - pit.d / 2),
        p3(pit.x + pit.w / 2, 0.01, pit.z - pit.d / 2),
        p3(pit.x + pit.w / 2, 0.01, pit.z + pit.d / 2),
        p3(pit.x - pit.w / 2, 0.01, pit.z + pit.d / 2),
      ], const Color(0xFF0A111D));
      final rim = Path()..addPolygon([
        p3(pit.x - pit.w / 2, 0.03, pit.z - pit.d / 2),
        p3(pit.x + pit.w / 2, 0.03, pit.z - pit.d / 2),
        p3(pit.x + pit.w / 2, 0.03, pit.z + pit.d / 2),
        p3(pit.x - pit.w / 2, 0.03, pit.z + pit.d / 2),
      ], true);
      canvas.drawPath(rim, Paint()..color = const Color(0xFFFF5A3C)..style = PaintingStyle.stroke..strokeWidth = 2.6);
    }

    // Elemental floor zones
    for (final z in engine.zones) {
      final c = z.kind == 'fire'
          ? const Color(0x99FF6B2B)
          : z.kind == 'poison'
              ? const Color(0x7884CC16)
              : const Color(0x997DD3FC);
      final pts = <Offset>[];
      for (var i = 0; i < 16; i++) {
        final a = (i / 16) * pi * 2;
        pts.add(p3(z.x + cos(a) * z.r, 0.04, z.z + sin(a) * z.r));
      }
      drawPoly(pts, c);
    }

    // Sudden-Death shrinking hazard ring
    if (engine.roundTimer <= 16 && !arena.isBig && engine.phase == 'playing') {
      final zPts = <Offset>[];
      for (var i = 0; i < 40; i++) {
        final a = (i / 40) * pi * 2;
        zPts.add(p3(cos(a) * engine.zoneRadius, 0.06, sin(a) * engine.zoneRadius));
      }
      canvas.drawPath(
        Path()..addPolygon(zPts, true),
        Paint()..color = const Color(0xFFFF432A).withValues(alpha: 0.72 + sin(engine.time * 9) * 0.2)..style = PaintingStyle.stroke..strokeWidth = 4.0,
      );
    }

    // Shockwaves
    for (final sw in engine.shockwaves) {
      final t = 1 - sw.life / sw.maxLife;
      final r = 0.5 + t * sw.radius;
      final pts = <Offset>[];
      for (var i = 0; i < 24; i++) {
        final a = (i / 24) * pi * 2;
        pts.add(p3(sw.x + cos(a) * r, 0.14, sw.z + sin(a) * r));
      }
      canvas.drawPath(
        Path()..addPolygon(pts, true),
        Paint()..color = sw.color.withValues(alpha: (1 - t).clamp(0, 1) * 0.85)..style = PaintingStyle.stroke..strokeWidth = 3.5,
      );
    }

    // Hazard Border Rails
    const bt = 0.75;
    _drawBox3D(canvas, p3, 0, -hd - bt / 2, hw * 2 + bt * 2, bt, 1.0, arena.wall, const Color(0xFFF4A623));
    _drawBox3D(canvas, p3, -hw - bt / 2, 0, bt, hd * 2, 1.0, arena.wall, const Color(0xFFF4A623));
    _drawBox3D(canvas, p3, hw + bt / 2, 0, bt, hd * 2, 1.0, arena.wall, const Color(0xFFF4A623));

    // Depth-sorted drawable objects (walls, bumpers, barrels, mines, turrets, decoys, bots!)
    final drawList = <_DepthItem>[];

    for (final w in arena.walls) {
      drawList.add(_DepthItem(w.z + w.d * 0.5, () {
        // Soft ground shadow
        drawPoly([
          p3(w.x - w.w / 2 + 0.5, 0.02, w.z - w.d / 2 + 0.6),
          p3(w.x + w.w / 2 + 0.5, 0.02, w.z - w.d / 2 + 0.6),
          p3(w.x + w.w / 2 + 0.5, 0.02, w.z + w.d / 2 + 0.6),
          p3(w.x - w.w / 2 + 0.5, 0.02, w.z + w.d / 2 + 0.6),
        ], preset.shadowColor);
        _drawBox3D(canvas, p3, w.x, w.z, w.w, w.d, w.h, arena.wall, _tint(const Color(0xFFF7F3EB), preset.shadeFactor));
      }));
    }

    for (final bp in arena.bumpers) {
      drawList.add(_DepthItem(bp.z, () {
        final base = p3(bp.x, 0.02, bp.z);
        final top = p3(bp.x, 1.25, bp.z);
        final rPx = bp.r * scale;
        canvas.drawOval(Rect.fromCenter(center: base.translate(4, 5), width: rPx * 2.1, height: rPx * 1.55), Paint()..color = preset.shadowColor);
        canvas.drawOval(Rect.fromCenter(center: base, width: rPx * 2, height: rPx * 1.5), Paint()..color = const Color(0xFFD9820B));
        canvas.drawRect(Rect.fromLTRB(base.dx - rPx, top.dy, base.dx + rPx, base.dy), Paint()..color = const Color(0xFFF4A623));
        canvas.drawOval(Rect.fromCenter(center: top, width: rPx * 2, height: rPx * 1.5), Paint()..color = const Color(0xFFFFC145));
        canvas.drawOval(Rect.fromCenter(center: top, width: rPx * 1.35, height: rPx * 1.0), Paint()..color = const Color(0xFF1E2733));
      }));
    }

    for (final br in engine.barrels) {
      if (!br.alive) continue;
      drawList.add(_DepthItem(br.z, () {
        final base = p3(br.x, 0.02, br.z);
        final top = p3(br.x, 1.4, br.z);
        final rPx = br.r * scale;
        canvas.drawOval(Rect.fromCenter(center: base.translate(4, 5), width: rPx * 2.1, height: rPx * 1.4), Paint()..color = preset.shadowColor);
        canvas.drawOval(Rect.fromCenter(center: base, width: rPx * 2, height: rPx * 1.3), Paint()..color = const Color(0xFFB7241A));
        canvas.drawRect(Rect.fromLTRB(base.dx - rPx, top.dy, base.dx + rPx, base.dy), Paint()..color = const Color(0xFFD93829));
        canvas.drawRect(Rect.fromLTRB(base.dx - rPx, top.dy + (base.dy - top.dy) * 0.25, base.dx + rPx, top.dy + (base.dy - top.dy) * 0.38), Paint()..color = const Color(0xFFFFD166));
        canvas.drawOval(Rect.fromCenter(center: top, width: rPx * 2, height: rPx * 1.3), Paint()..color = const Color(0xFF262F3B));
      }));
    }

    for (final sp in arena.spinners) {
      drawList.add(_DepthItem(sp.z, () {
        final hl = sp.len / 2;
        final cx = cos(engine.spinnerAngle) * hl;
        final sz = sin(engine.spinnerAngle) * hl;
        canvas.drawLine(p3(sp.x - cx, 0.7, sp.z - sz), p3(sp.x + cx, 0.7, sp.z + sz), Paint()..color = const Color(0xFFFF5A3C)..strokeWidth = sp.width * scale..strokeCap = StrokeCap.round);
        canvas.drawCircle(p3(sp.x, 0.9, sp.z), 0.95 * scale, Paint()..color = const Color(0xFF1E2733));
      }));
    }

    for (final m in engine.mines) {
      drawList.add(_DepthItem(m.z, () {
        final pt = p3(m.x, 0.12, m.z);
        canvas.drawOval(Rect.fromCenter(center: pt, width: scale * 1.1, height: scale * 0.8), Paint()..color = const Color(0xFF27272A));
        if (sin(engine.time * 10) > 0) {
          canvas.drawCircle(pt.translate(0, -3), scale * 0.22, Paint()..color = m.color);
        }
      }));
    }

    for (final t in engine.turrets) {
      drawList.add(_DepthItem(t.z, () {
        final pt = p3(t.x, 0.45, t.z);
        canvas.drawCircle(pt, scale * 0.6, Paint()..color = const Color(0xFF1E293B));
        canvas.drawCircle(pt.translate(0, -4), scale * 0.42, Paint()..color = t.color);
        final tip = p3(t.x + sin(t.angle) * 1.0, 0.7, t.z + cos(t.angle) * 1.0);
        canvas.drawLine(pt.translate(0, -4), tip, Paint()..color = Colors.white..strokeWidth = 3.5);
      }));
    }

    for (final d in engine.decoys) {
      drawList.add(_DepthItem(d.z, () => _drawBot(canvas, p3, scale, d.x, 0, d.z, 0, 1, d.color, 1, false, 0, 0, 0, true, false, preset)));
    }

    for (final p in engine.players) {
      if (!p.alive) continue;
      final isLocal = (engine.mode == 'public_client' || engine.mode == 'net_client')
          ? p.id == engine.localNetId
          : p.control == 'local';
      drawList.add(_DepthItem(p.z, () {
        final s = p.stats.bodyScale * (p.shrinkTimer > 0 ? 0.65 : 1.0);
        _drawBot(
          canvas, p3, scale,
          p.x, p.y + (sin(p.walkPhase).abs() * 0.12), p.z,
          p.aimX, p.aimZ,
          p.hitFlash > 0 ? Colors.white : p.color,
          s, p.aegis > 0, p.stats.orbitShields, p.shieldAngle, p.recoil,
          p.cloakTimer > 0, isLocal, preset,
        );
      }));
    }

    drawList.sort((a, b) => a.z.compareTo(b.z));
    for (final item in drawList) {
      item.draw();
    }

    // Bottom hazard border rail drawn in front for crisp 3D depth
    _drawBox3D(canvas, p3, 0, hd + bt / 2, hw * 2 + bt * 2, bt, 1.0, arena.wall, const Color(0xFFF4A623));

    // Corner Stadium Floodlights
    for (final c in [[-hw - 0.5, -hd - 0.5], [hw + 0.5, -hd - 0.5], [-hw - 0.5, hd + 0.5], [hw + 0.5, hd + 0.5]]) {
      final base = p3(c[0], 0, c[1]);
      final top = p3(c[0], 4.4, c[1]);
      canvas.drawLine(base, top, Paint()..color = const Color(0xFF1E2733)..strokeWidth = 4.5);
      if (preset.lampAlpha > 0) {
        canvas.drawCircle(top, 38, Paint()..color = preset.lampGlow.withValues(alpha: preset.lampAlpha * 0.28));
      }
      canvas.drawCircle(top, 7, Paint()..color = preset.lampGlow);
    }

    // Beams & Lightning
    for (final b in engine.beams) {
      final alpha = (b.life / b.maxLife).clamp(0.0, 1.0);
      canvas.drawLine(p3(b.x1, 0.9, b.z1), p3(b.x2, 0.9, b.z2), Paint()..color = b.color.withValues(alpha: alpha)..strokeWidth = b.width * scale..strokeCap = StrokeCap.round);
    }

    // Bullets
    for (final b in engine.bullets) {
      final pt = p3(b.x, 0.95, b.z);
      final r = 0.34 * b.scale * scale;
      canvas.drawCircle(pt, r * 1.45, Paint()..color = b.color.withValues(alpha: 0.3));
      canvas.drawCircle(pt, r, Paint()..color = b.color);
      canvas.drawCircle(pt.translate(-r * 0.25, -r * 0.25), r * 0.38, Paint()..color = Colors.white70);
    }

    // Falling Meteors
    for (final m in engine.meteors) {
      final gPt = p3(m.x, 0.05, m.z);
      final mPt = p3(m.x, m.y, m.z);
      canvas.drawCircle(gPt, scale * 2.2, Paint()..color = const Color(0x55EA580C)..style = PaintingStyle.stroke..strokeWidth = 3);
      canvas.drawCircle(mPt, scale * 1.15, Paint()..color = const Color(0xFFFF6B2B));
    }

    // Particles
    for (final pt in engine.particles) {
      final pos = p3(pt.x, pt.y, pt.z);
      final s = max(1.5, (pt.life / pt.maxLife) * 0.28 * scale);
      canvas.drawRect(Rect.fromCenter(center: pos, width: s, height: s), Paint()..color = pt.color);
    }

    // Floating Damage / Event Text
    for (final f in engine.floats) {
      final pos = p3(f.x, f.y, f.z);
      final alpha = (f.life / f.maxLife).clamp(0.0, 1.0);
      final tp = TextPainter(
        text: TextSpan(
          text: f.text,
          style: TextStyle(
            color: f.color.withValues(alpha: alpha),
            fontSize: f.crit ? 19 : 14,
            fontWeight: FontWeight.w800,
            shadows: const [Shadow(color: Colors.black87, blurRadius: 4, offset: Offset(0, 1.5))],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    }
  }

  void _drawBox3D(Canvas canvas, Offset Function(double, double, double) p3, double x, double z, double w, double d, double h, Color side, Color top) {
    final x0 = x - w / 2, x1 = x + w / 2, z0 = z - d / 2, z1 = z + d / 2;
    final front = Path()..addPolygon([p3(x0, 0, z1), p3(x1, 0, z1), p3(x1, h, z1), p3(x0, h, z1)], true);
    canvas.drawPath(front, Paint()..color = _darken(side, 0.22));
    final cap = Path()..addPolygon([p3(x0, h, z0), p3(x1, h, z0), p3(x1, h, z1), p3(x0, h, z1)], true);
    canvas.drawPath(cap, Paint()..color = top);
    final edge = Path()..addPolygon([p3(x0, h, z0), p3(x1, h, z0), p3(x1, h, z1), p3(x0, h, z1)], true);
    canvas.drawPath(edge, Paint()..color = Colors.white24..style = PaintingStyle.stroke..strokeWidth = 1.0);
  }

  void _drawBot(
    Canvas canvas, Offset Function(double, double, double) p3, double scale,
    double x, double y, double z, double ax, double az, Color color,
    double size, bool aegis, int shields, double shieldAngle, double recoil,
    bool cloaked, bool isLocal, TimePreset preset,
  ) {
    final alpha = cloaked ? (isLocal ? 0.45 : 0.2) : 1.0;
    final base = p3(x, 0.03, z);
    final body = p3(x, y + 1.05 * size, z);
    final r = 0.68 * size * scale;

    // Ground ring & soft shadow
    canvas.drawOval(Rect.fromCenter(center: base.translate(3, 4), width: r * 2.1, height: r * 1.4), Paint()..color = preset.shadowColor);
    canvas.drawOval(
      Rect.fromCenter(center: base, width: r * 2.35, height: r * 1.65),
      Paint()..color = color.withValues(alpha: 0.72 * alpha)..style = PaintingStyle.stroke..strokeWidth = 2.6,
    );

    // Subtle aim sightline for local player
    if (isLocal) {
      canvas.drawLine(p3(x, 0.85, z), p3(x + ax * 6.5, 0.85, z + az * 6.5), Paint()..color = color.withValues(alpha: 0.36)..strokeWidth = 2.5);
    }

    // Gun arm + recoil
    final gunTip = p3(x + ax * (1.55 - recoil * 0.3) * size, y + 0.95 * size, z + az * (1.55 - recoil * 0.3) * size);
    canvas.drawLine(body, gunTip, Paint()..color = const Color(0xFF1E293B).withValues(alpha: alpha)..strokeWidth = 0.32 * scale * size..strokeCap = StrokeCap.round);
    if (recoil > 0.3) {
      canvas.drawCircle(gunTip, 0.34 * scale * recoil, Paint()..color = const Color(0xFFFFE57F));
    }

    // Smooth glossy capsule mech torso (NO triangle wireframe artifacts!)
    final torsoRect = Rect.fromCenter(center: body, width: r * 1.85, height: r * 2.15);
    canvas.drawRRect(
      RRect.fromRectAndRadius(torsoRect, Radius.circular(r * 0.9)),
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.4),
          radius: 1.0,
          colors: [_lighten(color, 0.25).withValues(alpha: alpha), color.withValues(alpha: alpha), _darken(color, 0.28).withValues(alpha: alpha)],
        ).createShader(torsoRect),
    );

    // Shoulder pads
    canvas.drawCircle(body.translate(-r * 0.95, 0), r * 0.32, Paint()..color = const Color(0xFFF7F4EC).withValues(alpha: alpha));
    canvas.drawCircle(body.translate(r * 0.95, 0), r * 0.32, Paint()..color = const Color(0xFFF7F4EC).withValues(alpha: alpha));

    // Visor & expressive eyes
    final visorCenter = body.translate(ax * r * 0.35, -r * 0.22 + az * r * 0.14);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: visorCenter, width: r * 1.18, height: r * 0.48), Radius.circular(r * 0.14)),
      Paint()..color = const Color(0xFF141C26).withValues(alpha: alpha),
    );
    canvas.drawCircle(visorCenter.translate(-r * 0.26, 0), r * 0.12, Paint()..color = Colors.white.withValues(alpha: alpha));
    canvas.drawCircle(visorCenter.translate(r * 0.26, 0), r * 0.12, Paint()..color = Colors.white.withValues(alpha: alpha));

    // Crest antenna
    final antTop = body.translate(0, -r * 1.35);
    canvas.drawLine(body.translate(0, -r * 0.95), antTop, Paint()..color = const Color(0xFF1B2430)..strokeWidth = 2.5);
    canvas.drawCircle(antTop, r * 0.18, Paint()..color = const Color(0xFFFFD166));

    // Smooth Aegis energy bubble (no wireframe!)
    if (aegis) {
      canvas.drawCircle(body, r * 1.5, Paint()..color = const Color(0x3610B981));
      canvas.drawCircle(body, r * 1.5, Paint()..color = const Color(0xAA10B981)..style = PaintingStyle.stroke..strokeWidth = 2.0);
    }

    // Orbiting Shields
    for (var i = 0; i < shields; i++) {
      final a = shieldAngle + (i / shields) * pi * 2;
      final sp = p3(x + cos(a) * 1.48 * size, y + 1.0 * size, z + sin(a) * 1.48 * size);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: sp, width: scale * 0.55, height: scale * 0.72), const Radius.circular(4)),
        Paint()..color = const Color(0xDD2DD4BF),
      );
    }
  }

  Color _darken(Color c, double amt) {
    final h = HSLColor.fromColor(c);
    return h.withLightness((h.lightness - amt).clamp(0.0, 1.0)).toColor();
  }

  Color _lighten(Color c, double amt) {
    final h = HSLColor.fromColor(c);
    return h.withLightness((h.lightness + amt).clamp(0.0, 1.0)).toColor();
  }

  Color _tint(Color c, double factor) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness((hsl.lightness * factor).clamp(0.08, 0.98)).toColor();
  }

  @override
  bool shouldRepaint(covariant ArenaPainter oldDelegate) => true;
}

class _DepthItem {
  final double z;
  final void Function() draw;
  _DepthItem(this.z, this.draw);
}

class RadarPainter extends CustomPainter {
  final RiggedNativeEngine engine;
  RadarPainter(this.engine) : super(repaint: engine);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)), Paint()..color = const Color(0xCC0D1520));
    final hw = engine.arena.halfW, hd = engine.arena.halfD;
    for (final p in engine.players) {
      if (!p.alive || (p.cloakTimer > 0 && p.id != engine.localNetId)) continue;
      final rx = ((p.x + hw) / (hw * 2)) * (size.width - 10) + 5;
      final rz = ((p.z + hd) / (hd * 2)) * (size.height - 10) + 5;
      final isMe = p.id == engine.localNetId;
      canvas.drawCircle(Offset(rx, rz), isMe ? 4.5 : 3.2, Paint()..color = p.color);
      if (isMe) canvas.drawCircle(Offset(rx, rz), 4.5, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 1.4);
    }
  }

  @override
  bool shouldRepaint(covariant RadarPainter oldDelegate) => true;
}
