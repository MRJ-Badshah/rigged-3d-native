import 'dart:math';
import 'package:flutter/material.dart';
import 'arenas.dart';
import 'engine.dart';

class _Vec3 {
  final double x, y, z;
  const _Vec3(this.x, this.y, this.z);

  _Vec3 operator +(_Vec3 o) => _Vec3(x + o.x, y + o.y, z + o.z);
  _Vec3 operator -(_Vec3 o) => _Vec3(x - o.x, y - o.y, z - o.z);
  _Vec3 operator *(double s) => _Vec3(x * s, y * s, z * s);

  double dot(_Vec3 o) => x * o.x + y * o.y + z * o.z;
  _Vec3 cross(_Vec3 o) =>
      _Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get len => sqrt(x * x + y * y + z * z);
  _Vec3 norm() {
    final l = len;
    return l > 1e-6 ? _Vec3(x / l, y / l, z / l) : const _Vec3(0, 1, 0);
  }
}

class _Cam3D {
  final _Vec3 pos;
  final _Vec3 right;
  final _Vec3 up;
  final _Vec3 fwd;
  final double focal;
  final double cx, cy;

  final double nearPlane;

  _Cam3D({
    required this.pos,
    required _Vec3 target,
    required double width,
    required double height,
    double fovDeg = 45,
    this.nearPlane = 0.8,
  })  : fwd = (target - pos).norm(),
        right = (target - pos).norm().cross(const _Vec3(0, 1, 0)).norm(),
        up = (target - pos)
            .norm()
            .cross(const _Vec3(0, 1, 0))
            .norm()
            .cross((target - pos).norm())
            .norm(),
        focal = (height * 0.5) / tan(fovDeg * pi / 360.0),
        cx = width * 0.5,
        cy = height * 0.5;

  /// Returns (screenX, screenY, cameraDepth) or null if behind near plane.
  ({double x, double y, double z})? project(_Vec3 p) {
    final rel = p - pos;
    final depth = rel.dot(fwd);
    if (depth < nearPlane) return null;
    final rx = rel.dot(right);
    final ry = rel.dot(up);
    final k = focal / depth;
    return (x: cx + rx * k, y: cy - ry * k, z: depth);
  }

  /// Intersects a screen pixel with the horizontal plane y = planeY.
  _Vec3? unprojectToPlane(double sx, double sy, double planeY) {
    final dx = (sx - cx) / focal;
    final dy = -(sy - cy) / focal;
    final dir = (fwd + right * dx + up * dy).norm();
    if (dir.y.abs() < 1e-4) return null;
    final t = (planeY - pos.y) / dir.y;
    if (t <= 0) return null;
    return pos + dir * t;
  }

  static _Cam3D forEngine(RiggedNativeEngine engine, Size size) {
    final shakeX = sin(engine.time * 61) * engine.shake * 0.9;
    final shakeY = cos(engine.time * 53) * engine.shake * 0.6;
    if (engine.mode == 'demo' || engine.phase == 'menu') {
      final a = engine.time * 0.20;
      return _Cam3D(
        pos: _Vec3(sin(a) * 33.5 + shakeX, 20.5 + shakeY, cos(a) * 33.5),
        target: const _Vec3(0, 0.4, 0),
        width: size.width,
        height: size.height,
        fovDeg: 40,
      );
    }

    final me = engine.localPlayerEntity;
    if (me != null && me.alive && engine.cameraMode == 'fpp') {
      final fwdX = sin(engine.viewYaw), fwdZ = cos(engine.viewYaw);
      final cosP = cos(engine.viewPitch), sinP = sin(engine.viewPitch);
      return _Cam3D(
        pos: _Vec3(
          me.x + fwdX * 0.25 + shakeX * 0.18,
          me.y + 1.52 + shakeY * 0.15,
          me.z + fwdZ * 0.25,
        ),
        target: _Vec3(
          me.x + fwdX * cosP * 14,
          me.y + 1.48 + sinP * 14,
          me.z + fwdZ * cosP * 14,
        ),
        width: size.width,
        height: size.height,
        fovDeg: 62,
        nearPlane: 0.18,
      );
    }

    if (me != null && me.alive && engine.cameraMode == 'tpp') {
      final fwdX = sin(engine.viewYaw), fwdZ = cos(engine.viewYaw);
      final rightX = -fwdZ, rightZ = fwdX;
      final orbitPitch = engine.viewPitch.clamp(-0.34, 0.56);
      final backDist = cos(orbitPitch * 0.7) * 7.0;
      final offX = -fwdX * backDist + rightX * 1.1;
      final offZ = -fwdZ * backDist + rightZ * 1.1;
      final maxX = max(2.0, engine.arena.halfW - 0.65);
      final maxZ = max(2.0, engine.arena.halfD - 0.65);
      var tMax = 1.0;
      if (offX > 0.001) {
        tMax = min(tMax, (maxX - me.x) / offX);
      } else if (offX < -0.001) {
        tMax = min(tMax, (-maxX - me.x) / offX);
      }
      if (offZ > 0.001) {
        tMax = min(tMax, (maxZ - me.z) / offZ);
      } else if (offZ < -0.001) {
        tMax = min(tMax, (-maxZ - me.z) / offZ);
      }
      tMax = tMax.clamp(0.25, 1.0);
      final wallLift = (1 - tMax) * 1.65;
      final camY = max(1.15, 2.95 - sin(orbitPitch) * 4.8 + wallLift);
      final lookDist = cos(orbitPitch) * 9.5;
      final lookY = max(0.35, 1.25 + sin(orbitPitch) * 6.5);
      return _Cam3D(
        pos: _Vec3(
          me.x + offX * tMax + shakeX * 0.45,
          me.y + camY + shakeY * 0.35,
          me.z + offZ * tMax,
        ),
        target: _Vec3(
          me.x + fwdX * lookDist + rightX * 0.45,
          me.y + lookY,
          me.z + fwdZ * lookDist + rightZ * 0.45,
        ),
        width: size.width,
        height: size.height,
        fovDeg: 52,
        nearPlane: 0.2,
      );
    }

    if (engine.mode == 'public_client') {
      return _Cam3D(
        pos: _Vec3(engine.camX + shakeX, 23.0 + shakeY, engine.camZ + 22.5),
        target: _Vec3(engine.camX, 0.3, engine.camZ),
        width: size.width,
        height: size.height,
        fovDeg: 42,
      );
    }
    final aspect = size.width / max(1, size.height);
    final distScale = aspect < 1.35 ? 1.24 : 1.0;
    return _Cam3D(
      pos: _Vec3(
        engine.camX * 0.30 + shakeX,
        27.8 * distScale + shakeY,
        engine.camZ * 0.30 + 30.4 * distScale,
      ),
      target: _Vec3(engine.camX * 0.16, 0.2, engine.camZ * 0.16),
      width: size.width,
      height: size.height,
      fovDeg: 40,
    );
  }
}

class _DrawCmd {
  final double depth;
  final void Function(Canvas canvas) draw;
  _DrawCmd(this.depth, this.draw);
}

class ArenaPainter extends CustomPainter {
  final RiggedNativeEngine engine;
  ArenaPainter(this.engine) : super(repaint: engine);

  static _Vec3 _sunDirFor(String tod) {
    if (tod == 'evening') return const _Vec3(-0.78, 0.44, 0.44).norm();
    if (tod == 'night') return const _Vec3(0.45, 0.78, -0.42).norm();
    return const _Vec3(0.48, 0.78, 0.40).norm();
  }

  static Color _shadeColor(
    Color base,
    _Vec3 normal,
    _Vec3 sunDir,
    TimePreset preset, {
    double emit = 0.0,
    double specPow = 0.0,
  }) {
    final ndl = max(0.0, normal.dot(sunDir));
    final hemi = 0.5 + 0.5 * normal.y;
    // Calibrated to Web Three.js exposure so matte stone tiles & dark walls stay rich.
    final ambBase = preset.id == 'night'
        ? 0.28
        : preset.id == 'evening'
            ? 0.36
            : 0.38;
    final sunStrength = preset.id == 'night'
        ? 0.48
        : preset.id == 'evening'
            ? 0.64
            : 0.50;
    final skyFill = (normal.x < 0 ? 0.08 : 0.0) + hemi * 0.14;
    var light = ambBase + skyFill + ndl * sunStrength + emit;
    if (specPow > 0 && ndl > 0.65) {
      light += pow((ndl - 0.65) / 0.35, 2.0) * specPow;
    }

    if (preset.id == 'evening') {
      return Color.from(
        alpha: base.a,
        red: (base.r * light * 1.07).clamp(0.0, 1.0),
        green: (base.g * light * 0.91).clamp(0.0, 1.0),
        blue: (base.b * light * 0.82).clamp(0.0, 1.0),
      );
    }
    if (preset.id == 'night') {
      return Color.from(
        alpha: base.a,
        red: (base.r * light * 0.84).clamp(0.0, 1.0),
        green: (base.g * light * 0.94).clamp(0.0, 1.0),
        blue: (base.b * light * 1.16).clamp(0.0, 1.0),
      );
    }
    return Color.from(
      alpha: base.a,
      red: (base.r * light).clamp(0.0, 1.0),
      green: (base.g * light).clamp(0.0, 1.0),
      blue: (base.b * light).clamp(0.0, 1.0),
    );
  }

  /// Exact 3D mouse unprojection matching the active perspective camera.
  static Offset? unprojectAim(
      RiggedNativeEngine engine, Size size, Offset screenPos) {
    final cam = _Cam3D.forEngine(engine, size);
    final hit = cam.unprojectToPlane(screenPos.dx, screenPos.dy, 0.95);
    if (hit == null) return null;
    return Offset(hit.x, hit.z);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final preset = timePresets[engine.timeOfDay] ?? timePresets['day']!;
    final arena = engine.arena;
    final cam = _Cam3D.forEngine(engine, size);
    final sunDir = _sunDirFor(engine.timeOfDay);

    // 1. Atmospheric Sky Gradient + Horizon Glow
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
      final sp = Paint()..color = Colors.white70;
      for (var i = 0; i < 72; i++) {
        final sx = (i * 197.3) % size.width;
        final sy = (i * 83.1) % (size.height * 0.56);
        final twinkle = 0.65 + 0.35 * sin(engine.time * 2.1 + i * 1.7);
        sp.color = Colors.white.withValues(alpha: twinkle * 0.85);
        canvas.drawCircle(Offset(sx, sy), (i % 4 == 0) ? 1.8 : 1.0, sp);
      }
    }

    // Soft distant horizon mist band for atmospheric perspective depth
    final mistColor = preset.id == 'night'
        ? const Color(0x55243A5E)
        : preset.id == 'evening'
            ? const Color(0x66FF9E64)
            : const Color(0x55FFFFFF);
    canvas.drawRect(
      Rect.fromLTWH(0, size.height * 0.34, size.width, size.height * 0.36),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [const Color(0x00FFFFFF), mistColor, const Color(0x00FFFFFF)],
        ).createShader(
          Rect.fromLTWH(0, size.height * 0.34, size.width, size.height * 0.36),
        ),
    );

    // Sun / moon halo disc in sky
    final haloPos = Offset(
      preset.id == 'evening' ? size.width * 0.22 : size.width * 0.78,
      preset.id == 'evening' ? size.height * 0.28 : size.height * 0.15,
    );
    final haloR = preset.id == 'evening' ? 108.0 : 58.0;
    canvas.drawCircle(
      haloPos,
      haloR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            preset.id == 'night'
                ? const Color(0x99CFE4FF)
                : preset.id == 'evening'
                    ? const Color(0xAAFFBE76)
                    : const Color(0x77FFF8E1),
            const Color(0x00FFFFFF),
          ],
        ).createShader(Rect.fromCircle(center: haloPos, radius: haloR)),
    );

    final bgCmds = <_DrawCmd>[];
    final worldCmds = <_DrawCmd>[];

    void addQuad(
      List<_DrawCmd> list,
      _Vec3 v0,
      _Vec3 v1,
      _Vec3 v2,
      _Vec3 v3,
      Color color, {
      bool cull = true,
      double depthBias = 0,
      double strokeWidth = 0.65,
      Color? edgeColor,
      bool unlit = false,
      double emit = 0.0,
      double specPow = 0.0,
    }) {
      final n = (v1 - v0).cross(v2 - v0).norm();
      final center = (v0 + v1 + v2 + v3) * 0.25;
      if (cull && n.dot(cam.pos - center) <= 0) return;

      final p0 = cam.project(v0);
      final p1 = cam.project(v1);
      final p2 = cam.project(v2);
      final p3 = cam.project(v3);
      if (p0 == null || p1 == null || p2 == null || p3 == null) return;

      final shaded = unlit
          ? color
          : _shadeColor(color, n, sunDir, preset, emit: emit, specPow: specPow);
      final avgZ = (p0.z + p1.z + p2.z + p3.z) * 0.25 + depthBias;
      final path = Path()
        ..moveTo(p0.x, p0.y)
        ..lineTo(p1.x, p1.y)
        ..lineTo(p2.x, p2.y)
        ..lineTo(p3.x, p3.y)
        ..close();

      list.add(_DrawCmd(avgZ, (c) {
        c.drawPath(path, Paint()..color = shaded);
        if (edgeColor != null) {
          c.drawPath(
            path,
            Paint()
              ..color = edgeColor
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeWidth
              ..strokeJoin = StrokeJoin.round,
          );
        } else if (strokeWidth > 0) {
          c.drawPath(
            path,
            Paint()
              ..color = shaded
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeWidth
              ..strokeJoin = StrokeJoin.round,
          );
        }
      }));
    }

    void addBox(
      List<_DrawCmd> list,
      double cx,
      double y0,
      double cz,
      double w,
      double h,
      double d,
      Color baseColor, {
      Color? topColor,
      Color? stripColor,
      Color? edgeColor,
      double emit = 0.0,
      double depthBias = 0.0,
      bool drawTop = true,
      bool drawFront = true,
      bool drawBack = true,
      bool drawLeft = true,
      bool drawRight = true,
      bool drawBottom = false,
      double strokeWidth = 0.65,
    }) {
      final hx = w * 0.5, hz = d * 0.5;
      final a = _Vec3(cx - hx, y0, cz - hz);
      final b = _Vec3(cx + hx, y0, cz - hz);
      final c = _Vec3(cx + hx, y0, cz + hz);
      final dd = _Vec3(cx - hx, y0, cz + hz);
      final e = _Vec3(cx - hx, y0 + h, cz - hz);
      final f = _Vec3(cx + hx, y0 + h, cz - hz);
      final g = _Vec3(cx + hx, y0 + h, cz + hz);
      final hh = _Vec3(cx - hx, y0 + h, cz + hz);

      if (drawTop && cam.pos.y > y0 + h) {
        addQuad(list, hh, g, f, e, topColor ?? baseColor,
            depthBias: depthBias,
            emit: emit,
            edgeColor: edgeColor,
            strokeWidth: strokeWidth);
      }
      if (drawBottom && cam.pos.y < y0) {
        addQuad(list, a, b, c, dd, baseColor,
            depthBias: depthBias,
            emit: emit,
            edgeColor: edgeColor,
            strokeWidth: strokeWidth);
      }
      if (drawFront) {
        addQuad(list, dd, c, g, hh, baseColor,
            depthBias: depthBias,
            emit: emit,
            edgeColor: edgeColor,
            strokeWidth: strokeWidth);
      }
      if (drawBack) {
        addQuad(list, b, a, e, f, baseColor,
            depthBias: depthBias,
            emit: emit,
            edgeColor: edgeColor,
            strokeWidth: strokeWidth);
      }
      if (drawRight) {
        addQuad(list, c, b, f, g, baseColor,
            depthBias: depthBias,
            emit: emit,
            edgeColor: edgeColor,
            strokeWidth: strokeWidth);
      }
      if (drawLeft) {
        addQuad(list, a, dd, hh, e, baseColor,
            depthBias: depthBias,
            emit: emit,
            edgeColor: edgeColor,
            strokeWidth: strokeWidth);
      }

      if (stripColor != null) {
        final sy0 = y0 + 0.14, sy1 = y0 + 0.30, o = 0.04;
        final se = preset.id == 'night' ? 0.65 : 0.22;
        final sb = depthBias - 0.85;
        if (drawFront) {
          addQuad(
            list,
            _Vec3(cx - hx - o, sy0, cz + hz + o),
            _Vec3(cx + hx + o, sy0, cz + hz + o),
            _Vec3(cx + hx + o, sy1, cz + hz + o),
            _Vec3(cx - hx - o, sy1, cz + hz + o),
            stripColor,
            emit: se,
            depthBias: sb,
            strokeWidth: 0.4,
          );
        }
        if (drawBack) {
          addQuad(
            list,
            _Vec3(cx + hx + o, sy0, cz - hz - o),
            _Vec3(cx - hx - o, sy0, cz - hz - o),
            _Vec3(cx - hx - o, sy1, cz - hz - o),
            _Vec3(cx + hx + o, sy1, cz - hz - o),
            stripColor,
            emit: se,
            depthBias: sb,
            strokeWidth: 0.4,
          );
        }
        if (drawRight) {
          addQuad(
            list,
            _Vec3(cx + hx + o, sy0, cz + hz + o),
            _Vec3(cx + hx + o, sy0, cz - hz - o),
            _Vec3(cx + hx + o, sy1, cz - hz - o),
            _Vec3(cx + hx + o, sy1, cz + hz + o),
            stripColor,
            emit: se,
            depthBias: sb,
            strokeWidth: 0.4,
          );
        }
        if (drawLeft) {
          addQuad(
            list,
            _Vec3(cx - hx - o, sy0, cz - hz - o),
            _Vec3(cx - hx - o, sy0, cz + hz + o),
            _Vec3(cx - hx - o, sy1, cz + hz + o),
            _Vec3(cx - hx - o, sy1, cz - hz - o),
            stripColor,
            emit: se,
            depthBias: sb,
            strokeWidth: 0.4,
          );
        }
      }
    }

    /// Subdivides long walls into smaller 3D chunks with only exposed outer faces
    /// for rock-solid Painter's depth sorting against bots and bullets.
    void addWallSubdivided(
      List<_DrawCmd> list,
      double cx,
      double y0,
      double cz,
      double w,
      double h,
      double d,
      Color baseColor, {
      Color? topColor,
      Color? altTopColor,
      Color? stripColor,
      Color? edgeColor,
      double maxSeg = 3.8,
      double emit = 0.0,
    }) {
      final nx = max(1, (w / maxSeg).ceil());
      final nz = max(1, (d / maxSeg).ceil());
      final sw = w / nx, sd = d / nz;
      final xStart = cx - w * 0.5, zStart = cz - d * 0.5;
      for (var iz = 0; iz < nz; iz++) {
        for (var ix = 0; ix < nx; ix++) {
          final sx = xStart + (ix + 0.5) * sw;
          final sz = zStart + (iz + 0.5) * sd;
          final tc = (altTopColor != null && (ix + iz).isOdd)
              ? altTopColor
              : topColor;
          addBox(
            list,
            sx,
            y0,
            sz,
            sw,
            h,
            sd,
            baseColor,
            topColor: tc,
            stripColor: stripColor,
            edgeColor: edgeColor,
            emit: emit,
            drawLeft: ix == 0,
            drawRight: ix == nx - 1,
            drawBack: iz == 0,
            drawFront: iz == nz - 1,
            strokeWidth: 0.7,
          );
        }
      }
    }

    void addRotatedBox(
      List<_DrawCmd> list,
      double cx,
      double y0,
      double cz,
      double len,
      double h,
      double wid,
      double yaw,
      Color color, {
      Color? topColor,
      double emit = 0.0,
      double strokeWidth = 0.65,
    }) {
      final cosY = cos(yaw), sinY = sin(yaw);
      _Vec3 loc(double lx, double ly, double lz) => _Vec3(
            cx + lx * cosY - lz * sinY,
            y0 + ly,
            cz + lx * sinY + lz * cosY,
          );
      final hl = len * 0.5, hw = wid * 0.5;
      final a = loc(-hl, 0, -hw),
          b = loc(hl, 0, -hw),
          c = loc(hl, 0, hw),
          d = loc(-hl, 0, hw);
      final e = loc(-hl, h, -hw),
          f = loc(hl, h, -hw),
          g = loc(hl, h, hw),
          hh = loc(-hl, h, hw);
      addQuad(list, hh, g, f, e, topColor ?? color,
          emit: emit, strokeWidth: strokeWidth);
      addQuad(list, d, c, g, hh, color, emit: emit, strokeWidth: strokeWidth);
      addQuad(list, b, a, e, f, color, emit: emit, strokeWidth: strokeWidth);
      addQuad(list, c, b, f, g, color, emit: emit, strokeWidth: strokeWidth);
      addQuad(list, a, d, hh, e, color, emit: emit, strokeWidth: strokeWidth);
    }

    /// Outward-facing, properly backface-culled 3D cylinder (fixed winding!).
    void addCylinder(
      List<_DrawCmd> list,
      double cx,
      double y0,
      double cz,
      double r,
      double h,
      Color sideColor, {
      Color? topColor,
      Color? bandColor,
      int segs = 14,
      double emit = 0.0,
      double specPow = 0.14,
      bool drawTop = true,
    }) {
      final step = (pi * 2) / segs;
      for (var i = 0; i < segs; i++) {
        final a0 = i * step, a1 = (i + 1) * step;
        final x0 = cx + cos(a0) * r, z0 = cz + sin(a0) * r;
        final x1 = cx + cos(a1) * r, z1 = cz + sin(a1) * r;
        // Outward winding: (x1,y0,z1) -> (x0,y0,z0) -> (x0,y1,z0) -> (x1,y1,z1)
        addQuad(
          list,
          _Vec3(x1, y0, z1),
          _Vec3(x0, y0, z0),
          _Vec3(x0, y0 + h, z0),
          _Vec3(x1, y0 + h, z1),
          sideColor,
          emit: emit,
          strokeWidth: 0.9,
          specPow: specPow,
        );
        if (bandColor != null) {
          final br = r + 0.03;
          final bx0 = cx + cos(a0) * br, bz0 = cz + sin(a0) * br;
          final bx1 = cx + cos(a1) * br, bz1 = cz + sin(a1) * br;
          final by0 = y0 + h * 0.24, by1 = y0 + h * 0.36;
          final by2 = y0 + h * 0.68, by3 = y0 + h * 0.80;
          addQuad(
            list,
            _Vec3(bx1, by0, bz1),
            _Vec3(bx0, by0, bz0),
            _Vec3(bx0, by1, bz0),
            _Vec3(bx1, by1, bz1),
            bandColor,
            depthBias: -0.02,
            strokeWidth: 0.7,
          );
          addQuad(
            list,
            _Vec3(bx1, by2, bz1),
            _Vec3(bx0, by2, bz0),
            _Vec3(bx0, by3, bz0),
            _Vec3(bx1, by3, bz1),
            bandColor,
            depthBias: -0.02,
            strokeWidth: 0.7,
          );
        }
      }
      if (!drawTop || cam.pos.y <= y0 + h) return;
      final pts = <({double x, double y, double z})>[];
      var sumZ = 0.0;
      for (var i = 0; i < segs; i++) {
        final a = i * step;
        final p = cam.project(_Vec3(cx + cos(a) * r, y0 + h, cz + sin(a) * r));
        if (p == null) return;
        pts.add(p);
        sumZ += p.z;
      }
      final tc = _shadeColor(
        topColor ?? sideColor,
        const _Vec3(0, 1, 0),
        sunDir,
        preset,
        emit: emit,
        specPow: specPow,
      );
      final path = Path()..moveTo(pts.first.x, pts.first.y);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].x, pts[i].y);
      }
      path.close();
      list.add(_DrawCmd(sumZ / segs - 0.02, (c) {
        c.drawPath(path, Paint()..color = tc);
        c.drawPath(
          path,
          Paint()
            ..color = tc
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.65,
        );
      }));
    }

    /// Smooth outward-facing 3D hemisphere dome with sealed apex cap.
    void addDome(
      List<_DrawCmd> list,
      double cx,
      double yBase,
      double cz,
      double r,
      double h,
      Color color, {
      int segs = 12,
      int rings = 3,
      double emit = 0.0,
      double specPow = 0.24,
      double depthBias = -0.05,
    }) {
      final stepA = (pi * 2) / segs;
      for (var ir = 0; ir < rings; ir++) {
        final e0 = (ir / rings) * (pi * 0.44);
        final e1 = ((ir + 1) / rings) * (pi * 0.44);
        final r0 = cos(e0) * r, y0 = yBase + sin(e0) * h;
        final r1 = cos(e1) * r, y1 = yBase + sin(e1) * h;
        for (var i = 0; i < segs; i++) {
          final a0 = i * stepA, a1 = (i + 1) * stepA;
          final p00 = _Vec3(cx + cos(a0) * r0, y0, cz + sin(a0) * r0);
          final p10 = _Vec3(cx + cos(a1) * r0, y0, cz + sin(a1) * r0);
          final p11 = _Vec3(cx + cos(a1) * r1, y1, cz + sin(a1) * r1);
          final p01 = _Vec3(cx + cos(a0) * r1, y1, cz + sin(a0) * r1);
          addQuad(list, p10, p00, p01, p11, color,
              emit: emit,
              specPow: specPow,
              strokeWidth: 0.9,
              depthBias: depthBias - ir * 0.02);
        }
      }
      // Sealed top apex cap
      final topE = pi * 0.44;
      final topR = cos(topE) * r;
      final topY = yBase + sin(topE) * h;
      final pts = <({double x, double y, double z})>[];
      var sumZ = 0.0;
      for (var i = 0; i < segs; i++) {
        final a = i * stepA;
        final p = cam.project(_Vec3(cx + cos(a) * topR, topY, cz + sin(a) * topR));
        if (p == null) return;
        pts.add(p);
        sumZ += p.z;
      }
      final tc = _shadeColor(
        color,
        const _Vec3(0, 1, 0),
        sunDir,
        preset,
        emit: emit,
        specPow: specPow,
      );
      final path = Path()..moveTo(pts.first.x, pts.first.y);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].x, pts[i].y);
      }
      path.close();
      list.add(_DrawCmd(sumZ / segs + depthBias - rings * 0.02 - 0.02, (c) {
        c.drawPath(path, Paint()..color = tc);
        c.drawPath(
          path,
          Paint()
            ..color = tc
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.7,
        );
      }));
    }

    // 2. Distant Floating 3D Sky Monolith Pylons (clean matte Web style)
    final pylonColor = preset.id == 'night'
        ? const Color(0xFF1A2840)
        : preset.id == 'evening'
            ? const Color(0xFF5D4351)
            : const Color(0xFFCDE0EE);
    final sd = arena.isBig ? 1.85 : 1.0;
    final pylons = [
      [-26.0, -14.0, -20.0, 4.4, 23.0],
      [28.0, -15.0, -22.0, 5.2, 27.0],
      [-29.0, -18.0, 16.0, 4.8, 20.0],
      [27.0, -13.0, 19.0, 3.8, 18.0],
      [0.0, -18.0, -32.0, 10.0, 17.0],
    ];
    for (final py in pylons) {
      addBox(
        bgCmds,
        py[0] * sd,
        py[1],
        py[2] * sd,
        py[3] * sd,
        py[4],
        py[3] * sd,
        pylonColor,
        topColor: pylonColor,
      );
    }
    bgCmds.sort((a, b) => b.depth.compareTo(a.depth));
    for (final cmd in bgCmds) {
      cmd.draw(canvas);
    }

    // 3. Thick Floating Architectural Arena Slab & Under-Deck
    final hw = arena.halfW, hd = arena.halfD;
    final slabCmds = <_DrawCmd>[];
    addBox(
      slabCmds,
      0,
      -4.6,
      0,
      hw * 2 - 2.4,
      2.1,
      hd * 2 - 2.4,
      const Color(0xFF101822),
    );
    addBox(
      slabCmds,
      0,
      -2.55,
      0,
      hw * 2 + 1.5,
      2.55,
      hd * 2 + 1.5,
      arena.wall,
      topColor: arena.floorA,
    );
    slabCmds.sort((a, b) => b.depth.compareTo(a.depth));
    for (final cmd in slabCmds) {
      cmd.draw(canvas);
    }

    // 4. Playable Perspective Checkerboard Tile Floor (soft matte Web look)
    final txCount = max(8, (hw * 2 / 2.6).round());
    final tzCount = max(6, (hd * 2 / 2.6).round());
    final tw = (hw * 2) / txCount, td = (hd * 2) / tzCount;
    final fa = _shadeColor(arena.floorA, const _Vec3(0, 1, 0), sunDir, preset);
    final fb = _shadeColor(arena.floorB, const _Vec3(0, 1, 0), sunDir, preset);
    final gridLinePaint = Paint()
      ..color = Colors.black.withValues(alpha: preset.id == 'night' ? 0.08 : 0.035)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;
    final tileFill = Paint();
    for (var iz = 0; iz < tzCount; iz++) {
      for (var ix = 0; ix < txCount; ix++) {
        final x0 = -hw + ix * tw, z0 = -hd + iz * td;
        final p0 = cam.project(_Vec3(x0, 0, z0));
        final p1 = cam.project(_Vec3(x0 + tw, 0, z0));
        final p2 = cam.project(_Vec3(x0 + tw, 0, z0 + td));
        final p3 = cam.project(_Vec3(x0, 0, z0 + td));
        if (p0 == null || p1 == null || p2 == null || p3 == null) continue;
        final path = Path()
          ..moveTo(p0.x, p0.y)
          ..lineTo(p1.x, p1.y)
          ..lineTo(p2.x, p2.y)
          ..lineTo(p3.x, p3.y)
          ..close();
        tileFill.color = (ix + iz).isEven ? fa : fb;
        canvas.drawPath(path, tileFill);
        canvas.drawPath(path, gridLinePaint);
      }
    }

    // Center glowing court ring & crosshairs
    final crPts = <Offset>[];
    final rr = arena.isBig ? 5.2 : 2.9;
    for (var i = 0; i < 36; i++) {
      final a = (i / 36) * pi * 2;
      final p = cam.project(_Vec3(cos(a) * rr, 0.02, sin(a) * rr));
      if (p != null) crPts.add(Offset(p.x, p.y));
    }
    if (crPts.length > 2) {
      canvas.drawPath(
        Path()..addPolygon(crPts, true),
        Paint()
          ..color = arena.accent.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2,
      );
    }

    // Open Drop-Off Pits (with inner side walls for real 3D hole depth!)
    for (final pit in arena.pits) {
      final x0 = pit.x - pit.w / 2, x1 = pit.x + pit.w / 2;
      final z0 = pit.z - pit.d / 2, z1 = pit.z + pit.d / 2;
      final pTop = [
        cam.project(_Vec3(x0, 0.015, z0)),
        cam.project(_Vec3(x1, 0.015, z0)),
        cam.project(_Vec3(x1, 0.015, z1)),
        cam.project(_Vec3(x0, 0.015, z1)),
      ];
      if (pTop.every((e) => e != null)) {
        final poly = Path()
          ..addPolygon(pTop.map((e) => Offset(e!.x, e.y)).toList(), true);
        canvas.drawPath(poly, Paint()..color = const Color(0xFF070D18));
        // Inner vertical drop rim
        final backBotL = cam.project(_Vec3(x0, -2.0, z0));
        final backBotR = cam.project(_Vec3(x1, -2.0, z0));
        if (backBotL != null && backBotR != null) {
          canvas.drawPath(
            Path()
              ..addPolygon([
                Offset(pTop[0]!.x, pTop[0]!.y),
                Offset(pTop[1]!.x, pTop[1]!.y),
                Offset(backBotR.x, backBotR.y),
                Offset(backBotL.x, backBotL.y),
              ], true),
            Paint()..color = const Color(0xFF152032),
          );
        }
        canvas.drawPath(
          poly,
          Paint()
            ..color = const Color(0xFFFF5A3C)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6,
        );
      }
    }

    // Elemental Floor Zones
    for (final z in engine.zones) {
      final c = z.kind == 'fire'
          ? const Color(0x99FF6B2B)
          : z.kind == 'poison'
              ? const Color(0x7884CC16)
              : const Color(0x997DD3FC);
      final pts = <Offset>[];
      for (var i = 0; i < 16; i++) {
        final a = (i / 16) * pi * 2;
        final p =
            cam.project(_Vec3(z.x + cos(a) * z.r, 0.04, z.z + sin(a) * z.r));
        if (p != null) pts.add(Offset(p.x, p.y));
      }
      if (pts.length > 2) {
        canvas.drawPath(Path()..addPolygon(pts, true), Paint()..color = c);
      }
    }

    // Shrinking Sudden-Death Ring
    if (engine.roundTimer <= 16 && !arena.isBig && engine.phase == 'playing') {
      final zPts = <Offset>[];
      for (var i = 0; i < 40; i++) {
        final a = (i / 40) * pi * 2;
        final p = cam.project(_Vec3(
            cos(a) * engine.zoneRadius, 0.08, sin(a) * engine.zoneRadius));
        if (p != null) zPts.add(Offset(p.x, p.y));
      }
      if (zPts.length > 2) {
        canvas.drawPath(
          Path()..addPolygon(zPts, true),
          Paint()
            ..color = const Color(0xFFFF432A)
                .withValues(alpha: 0.72 + sin(engine.time * 9) * 0.2)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4.0,
        );
      }
    }

    // Shockwave Rings
    for (final sw in engine.shockwaves) {
      final t = 1 - sw.life / sw.maxLife;
      final r = 0.5 + t * sw.radius;
      final pts = <Offset>[];
      for (var i = 0; i < 24; i++) {
        final a = (i / 24) * pi * 2;
        final p = cam
            .project(_Vec3(sw.x + cos(a) * r, 0.14, sw.z + sin(a) * r));
        if (p != null) pts.add(Offset(p.x, p.y));
      }
      if (pts.length > 2) {
        canvas.drawPath(
          Path()..addPolygon(pts, true),
          Paint()
            ..color = sw.color.withValues(alpha: (1 - t).clamp(0, 1) * 0.85)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.5,
        );
      }
    }

    // Real Directional Floor Shadows (cast opposite sunDir)
    final shOffX = -sunDir.x * 1.5;
    final shOffZ = -sunDir.z * 1.5;
    final shadowPaint = Paint()..color = preset.shadowColor;
    void drawShadowPoly(List<_Vec3> worldPts) {
      final pts = worldPts.map(cam.project).toList();
      if (pts.every((e) => e != null)) {
        canvas.drawPath(
          Path()
            ..addPolygon(pts.map((e) => Offset(e!.x, e.y)).toList(), true),
          shadowPaint,
        );
      }
    }

    for (final w in arena.walls) {
      final ox = shOffX * w.h * 0.6, oz = shOffZ * w.h * 0.6;
      drawShadowPoly([
        _Vec3(w.x - w.w / 2 + ox, 0.016, w.z - w.d / 2 + oz),
        _Vec3(w.x + w.w / 2 + ox, 0.016, w.z - w.d / 2 + oz),
        _Vec3(w.x + w.w / 2 + ox, 0.016, w.z + w.d / 2 + oz),
        _Vec3(w.x - w.w / 2 + ox, 0.016, w.z + w.d / 2 + oz),
      ]);
    }
    void drawFloorDiscShadow(double cx, double cz, double r, double hScale) {
      final ox = cx + shOffX * hScale * 0.48;
      final oz = cz + shOffZ * hScale * 0.48;
      final pts = <Offset>[];
      for (var i = 0; i < 14; i++) {
        final a = (i / 14) * pi * 2;
        final p =
            cam.project(_Vec3(ox + cos(a) * r, 0.02, oz + sin(a) * r));
        if (p != null) pts.add(Offset(p.x, p.y));
      }
      if (pts.length > 2) {
        canvas.drawPath(Path()..addPolygon(pts, true), shadowPaint);
      }
    }

    for (final bp in arena.bumpers) {
      drawFloorDiscShadow(bp.x, bp.z, bp.r * 1.08, 1.4);
    }
    for (final br in engine.barrels) {
      if (br.alive) drawFloorDiscShadow(br.x, br.z, br.r * 1.12, 1.5);
    }

    // 5. All 3D Objects submitted into unified depth buffer (far -> near)
    // Continuous amber hazard rails with Web-matched diagonal dark stripes!
    const bt = 0.88;
    const amber = Color(0xFFF4A623);
    const stripeDark = Color(0xFF1E2733);
    const railH = 1.1;

    void addHazardRailX(double zCenter, double totalW) {
      addWallSubdivided(
        worldCmds,
        0,
        0,
        zCenter,
        totalW,
        railH,
        bt,
        arena.wall,
        topColor: amber,
        maxSeg: 4.5,
      );
      // Perspective-projected diagonal charcoal stripes along the rail top
      final z0 = zCenter - bt * 0.49;
      final z1 = zCenter + bt * 0.49;
      final startX = -totalW * 0.5;
      final endX = totalW * 0.5;
      for (var sx = startX; sx < endX; sx += 1.45) {
        final a0 = sx.clamp(startX, endX);
        final a1 = (sx + 0.62).clamp(startX, endX);
        final b0 = (sx + 0.45).clamp(startX, endX);
        final b1 = (sx + 1.07).clamp(startX, endX);
        if (a1 - a0 < 0.05 || b1 - b0 < 0.05) continue;
        addQuad(
          worldCmds,
          _Vec3(b0, railH + 0.015, z1),
          _Vec3(b1, railH + 0.015, z1),
          _Vec3(a1, railH + 0.015, z0),
          _Vec3(a0, railH + 0.015, z0),
          stripeDark,
          depthBias: -0.05,
          strokeWidth: 0.4,
        );
      }
    }

    void addHazardRailZ(double xCenter, double totalD) {
      addWallSubdivided(
        worldCmds,
        xCenter,
        0,
        0,
        bt,
        railH,
        totalD,
        arena.wall,
        topColor: amber,
        maxSeg: 4.5,
      );
      final x0 = xCenter - bt * 0.49;
      final x1 = xCenter + bt * 0.49;
      final startZ = -totalD * 0.5;
      final endZ = totalD * 0.5;
      for (var sz = startZ; sz < endZ; sz += 1.45) {
        final a0 = sz.clamp(startZ, endZ);
        final a1 = (sz + 0.62).clamp(startZ, endZ);
        final b0 = (sz + 0.45).clamp(startZ, endZ);
        final b1 = (sz + 1.07).clamp(startZ, endZ);
        if (a1 - a0 < 0.05 || b1 - b0 < 0.05) continue;
        addQuad(
          worldCmds,
          _Vec3(x0, railH + 0.015, b1),
          _Vec3(x1, railH + 0.015, a1),
          _Vec3(x1, railH + 0.015, a0),
          _Vec3(x0, railH + 0.015, b0),
          stripeDark,
          depthBias: -0.05,
          strokeWidth: 0.4,
        );
      }
    }

    addHazardRailX(-hd - bt / 2, hw * 2 + bt * 2);
    addHazardRailX(hd + bt / 2, hw * 2 + bt * 2);
    addHazardRailZ(-hw - bt / 2, hd * 2);
    addHazardRailZ(hw + bt / 2, hd * 2);

    // Corner stadium floodlight poles + warm matte cream lamps
    for (final c in [
      [-hw - 0.55, -hd - 0.55],
      [hw + 0.55, -hd - 0.55],
      [-hw - 0.55, hd + 0.55],
      [hw + 0.55, hd + 0.55],
    ]) {
      addCylinder(worldCmds, c[0], 0, c[1], 0.22, 5.2, const Color(0xFF1A2330),
          segs: 10);
      addBox(worldCmds, c[0], 5.1, c[1], 1.15, 0.55, 0.9,
          const Color(0xFF283444),
          topColor: preset.id == 'day' ? const Color(0xFFF5F0E6) : preset.lampGlow,
          emit: preset.lampAlpha > 0 ? 0.9 : 0.14);
      if (preset.lampAlpha > 0) {
        final gp = cam.project(_Vec3(c[0], 5.25, c[1]));
        if (gp != null) {
          worldCmds.add(_DrawCmd(gp.z - 0.5, (cv) {
            cv.drawCircle(
              Offset(gp.x, gp.y),
              68,
              Paint()
                ..shader = RadialGradient(
                  colors: [
                    preset.lampGlow.withValues(alpha: preset.lampAlpha * 0.65),
                    const Color(0x00000000),
                  ],
                ).createShader(
                    Rect.fromCircle(center: Offset(gp.x, gp.y), radius: 68)),
            );
          }));
        }
      }
    }

    // Sleek monolithic interior 3D cover walls (zero top-cap seam splits!)
    for (final w in arena.walls) {
      addBox(
        worldCmds,
        w.x,
        0,
        w.z,
        w.w,
        w.h,
        w.d,
        arena.wall,
        topColor: const Color(0xFFEBE6DC),
        stripColor: arena.accent,
        strokeWidth: 0.7,
      );
    }

    // 3D Pinball Bumpers (seamless cylinders + rounded dome caps!)
    for (final bp in arena.bumpers) {
      addCylinder(
        worldCmds,
        bp.x,
        0,
        bp.z,
        bp.r,
        1.14,
        const Color(0xFFF4A623),
        bandColor: const Color(0xFF1E2733),
        segs: 16,
        emit: preset.id == 'night' ? 0.35 : 0.08,
        drawTop: false,
      );
      addDome(
        worldCmds,
        bp.x,
        1.14,
        bp.z,
        bp.r,
        0.52,
        const Color(0xFF1E2733),
        segs: 16,
        rings: 3,
      );
    }

    // 3D Explosive Red & Gold Barrels
    for (final br in engine.barrels) {
      if (!br.alive) continue;
      addCylinder(
        worldCmds,
        br.x,
        0,
        br.z,
        br.r,
        1.48,
        const Color(0xFFD93829),
        topColor: const Color(0xFF262F3B),
        bandColor: const Color(0xFFFFD166),
        segs: 14,
      );
    }

    // 3D Rotating Spinner Beam (base -> orange bar -> upper collar -> dome!)
    for (final sp in arena.spinners) {
      addCylinder(
        worldCmds,
        sp.x,
        0,
        sp.z,
        0.96,
        sp.h * 0.38,
        const Color(0xFF1E2733),
        topColor: const Color(0xFF334155),
        segs: 12,
      );
      addRotatedBox(
        worldCmds,
        sp.x,
        sp.h * 0.38,
        sp.z,
        sp.len,
        sp.h * 0.52,
        sp.width,
        engine.spinnerAngle,
        const Color(0xFFFF5A3C),
        topColor: const Color(0xFFFF8668),
        emit: preset.id == 'night' ? 0.38 : 0.1,
      );
      addCylinder(
        worldCmds,
        sp.x,
        sp.h * 0.9,
        sp.z,
        0.92,
        0.34,
        const Color(0xFF1E2733),
        segs: 12,
        drawTop: false,
      );
      addDome(
        worldCmds,
        sp.x,
        sp.h * 0.9 + 0.34,
        sp.z,
        0.92,
        0.46,
        const Color(0xFFFF5A3C),
        segs: 12,
        rings: 3,
        emit: preset.id == 'night' ? 0.3 : 0.05,
      );
    }

    // 3D Mines & Turrets
    for (final m in engine.mines) {
      addCylinder(worldCmds, m.x, 0, m.z, 0.58, 0.26, const Color(0xFF27272A),
          topColor: const Color(0xFF3F3F46), segs: 10);
      if (sin(engine.time * 10) > 0) {
        addBox(worldCmds, m.x, 0.26, m.z, 0.28, 0.22, 0.28, m.color, emit: 0.9);
      }
    }
    for (final t in engine.turrets) {
      addCylinder(worldCmds, t.x, 0, t.z, 0.65, 0.56, const Color(0xFF1E293B),
          segs: 12);
      addRotatedBox(worldCmds, t.x, 0.56, t.z, 0.66, 0.48, 0.66, -t.angle,
          t.color,
          emit: 0.2);
      addRotatedBox(
          worldCmds,
          t.x + sin(t.angle) * 0.64,
          0.72,
          t.z + cos(t.angle) * 0.64,
          0.16,
          0.16,
          0.82,
          -t.angle,
          const Color(0xFFF1F5F9));
    }

    // 3D Volumetric Mech Bots (ZERO wireframe/triangle lines!)
    void addBot3D(
      double bx,
      double by,
      double bz,
      double ax,
      double az,
      Color col,
      double s,
      bool aegis,
      int shields,
      double shieldAngle,
      double recoil,
      bool cloaked,
      bool isLocal,
      double walkPhase,
      double? hpFrac,
    ) {
      final alpha = cloaked ? (isLocal ? 0.46 : 0.18) : 1.0;
      final bc = col.withValues(alpha: alpha);
      final dark = const Color(0xFF1B2430).withValues(alpha: alpha);
      final cream = const Color(0xFFF7F4EC).withValues(alpha: alpha);
      final yaw = atan2(ax, az);
      final cosY = cos(yaw), sinY = sin(yaw);
      _Vec3 loc(double lx, double ly, double lz) => _Vec3(
            bx + lx * cosY + lz * sinY,
            by + ly,
            bz - lx * sinY + lz * cosY,
          );

      drawFloorDiscShadow(bx, bz, 0.92 * s, 1.9 * s);

      // Ground team ring
      final ringPts = <Offset>[];
      for (var i = 0; i < 20; i++) {
        final a = (i / 20) * pi * 2;
        final p = cam.project(
            _Vec3(bx + cos(a) * 1.08 * s, 0.04, bz + sin(a) * 1.08 * s));
        if (p != null) ringPts.add(Offset(p.x, p.y));
      }
      if (ringPts.length > 2) {
        canvas.drawPath(
          Path()..addPolygon(ringPts, true),
          Paint()
            ..color = col.withValues(alpha: 0.78 * alpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.8,
        );
      }

      // Subtle local 3D floor aim sightline
      if (isLocal) {
        final pStart = cam.project(_Vec3(bx, 0.85, bz));
        final pEnd = cam.project(_Vec3(bx + ax * 6.8, 0.85, bz + az * 6.8));
        if (pStart != null && pEnd != null) {
          canvas.drawLine(
            Offset(pStart.x, pStart.y),
            Offset(pEnd.x, pEnd.y),
            Paint()
              ..color = col.withValues(alpha: 0.36)
              ..strokeWidth = 2.6,
          );
        }
      }

      final bob = sin(walkPhase).abs() * 0.14;
      // 3D Feet
      final stride = sin(walkPhase) * 0.24 * s;
      final f1 = loc(-0.3 * s, 0, stride);
      final f2 = loc(0.3 * s, 0, -stride);
      addRotatedBox(
          worldCmds, f1.x, by, f1.z, 0.36 * s, 0.3 * s, 0.56 * s, -yaw, dark);
      addRotatedBox(
          worldCmds, f2.x, by, f2.z, 0.36 * s, 0.3 * s, 0.56 * s, -yaw, dark);

      // Chunky 3D Torso Cylinder + Rounded Dome Head (smooth volumetric!)
      addCylinder(worldCmds, bx, by + bob + 0.24 * s, bz, 0.64 * s, 1.05 * s,
          bc,
          segs: 12, specPow: 0.2, drawTop: false);
      addDome(worldCmds, bx, by + bob + 1.29 * s, bz, 0.64 * s, 0.44 * s, bc,
          segs: 12, rings: 3, specPow: 0.28);

      // Rear Jetpack / Thruster Pack (gives awesome 3D silhouette from behind!)
      final jp = loc(0, 0, -0.62 * s);
      addRotatedBox(worldCmds, jp.x, by + bob + 0.52 * s, jp.z, 0.72 * s,
          0.68 * s, 0.34 * s, -yaw, dark);
      final jetCore = loc(0, 0, -0.8 * s);
      addRotatedBox(worldCmds, jetCore.x, by + bob + 0.66 * s, jetCore.z,
          0.32 * s, 0.32 * s, 0.12 * s, -yaw, const Color(0xFF38BDF8),
          emit: 0.7);

      // Shoulder pauldrons
      final shL = loc(-0.74 * s, 0, 0);
      final shR = loc(0.74 * s, 0, 0);
      addRotatedBox(worldCmds, shL.x, by + bob + 0.98 * s, shL.z, 0.36 * s,
          0.38 * s, 0.54 * s, -yaw, cream);
      addRotatedBox(worldCmds, shR.x, by + bob + 0.98 * s, shR.z, 0.36 * s,
          0.38 * s, 0.54 * s, -yaw, cream);

      // 3D Visor Plate + glowing white eyes (oriented along bot aim)
      final vz = loc(0, 0, 0.58 * s);
      addRotatedBox(worldCmds, vz.x, by + bob + 0.96 * s, vz.z, 0.86 * s,
          0.34 * s, 0.28 * s, -yaw, dark);
      final eL = loc(-0.2 * s, 0, 0.73 * s);
      final eR = loc(0.2 * s, 0, 0.73 * s);
      addRotatedBox(worldCmds, eL.x, by + bob + 1.08 * s, eL.z, 0.16 * s,
          0.11 * s, 0.08 * s, -yaw, Colors.white.withValues(alpha: alpha),
          emit: 0.95);
      addRotatedBox(worldCmds, eR.x, by + bob + 1.08 * s, eR.z, 0.16 * s,
          0.11 * s, 0.08 * s, -yaw, Colors.white.withValues(alpha: alpha),
          emit: 0.95);

      // 3D Crest Antenna + glowing yellow bulb
      addCylinder(worldCmds, bx, by + bob + 1.66 * s, bz, 0.07 * s, 0.42 * s,
          dark,
          segs: 6);
      addBox(worldCmds, bx, by + bob + 2.04 * s, bz, 0.24 * s, 0.24 * s,
          0.24 * s, const Color(0xFFFFD166),
          emit: 0.72);

      // 3D Articulated Gun Arm (RIGHT HAND!) + Barrel + Muzzle Flash
      final gb = loc(-0.7 * s, 0, (0.42 - recoil * 0.24) * s);
      final brl = loc(-0.7 * s, 0, (1.0 - recoil * 0.24) * s);
      addRotatedBox(worldCmds, gb.x, by + bob + 0.72 * s, gb.z, 0.36 * s,
          0.34 * s, 0.92 * s, -yaw, dark);
      addRotatedBox(worldCmds, brl.x, by + bob + 0.78 * s, brl.z, 0.22 * s,
          0.22 * s, 0.58 * s, -yaw, cream);
      if (recoil > 0.25) {
        final mf = cam.project(loc(-0.7 * s, bob + 0.9 * s, 1.42 * s));
        if (mf != null) {
          worldCmds.add(_DrawCmd(mf.z - 0.3, (cv) {
            cv.drawCircle(
              Offset(mf.x, mf.y),
              (cam.focal / mf.z) * 0.42 * recoil,
              Paint()..color = const Color(0xEEFFE57F),
            );
          }));
        }
      }

      // Smooth Translucent Aegis Shell (no wireframe)
      if (aegis) {
        final center = cam.project(_Vec3(bx, by + bob + 1.05 * s, bz));
        if (center != null) {
          final rrPx = (cam.focal / center.z) * 1.2 * s;
          worldCmds.add(_DrawCmd(center.z - 0.4, (cv) {
            cv.drawCircle(Offset(center.x, center.y), rrPx,
                Paint()..color = const Color(0x2E10B981));
            cv.drawCircle(
              Offset(center.x, center.y),
              rrPx,
              Paint()
                ..color = const Color(0xAA10B981)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2.0,
            );
          }));
        }
      }

      // True 3D Orbiting Shield Plates
      for (var i = 0; i < shields; i++) {
        final a = shieldAngle + (i / shields) * pi * 2;
        final sx = bx + cos(a) * 1.5 * s;
        final sz = bz + sin(a) * 1.5 * s;
        addRotatedBox(worldCmds, sx, by + bob + 0.62 * s, sz, 0.2 * s, 0.9 * s,
            0.84 * s, a, const Color(0xDD2DD4BF),
            emit: 0.35);
      }

      // Overhead 3D Billboard Health Bar above every player/bot head
      if (hpFrac != null) {
        final barPos = cam.project(_Vec3(bx, by + bob + 2.62 * s, bz));
        if (barPos != null && barPos.z > 0.6) {
          final bw = (cam.focal / barPos.z) * 1.48;
          final bh = max(4.5, (cam.focal / barPos.z) * 0.22);
          final clampedBw = bw.clamp(28.0, 96.0);
          final clampedBh = bh.clamp(5.0, 12.0);
          final frac = hpFrac.clamp(0.0, 1.0);
          final fillCol = frac > 0.55
              ? const Color(0xFF22C55E)
              : frac > 0.28
                  ? const Color(0xFFF59E0B)
                  : const Color(0xFFEF4444);
          worldCmds.add(_DrawCmd(barPos.z - 0.6, (cv) {
            final rect = Rect.fromCenter(
              center: Offset(barPos.x, barPos.y),
              width: clampedBw,
              height: clampedBh,
            );
            final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(99));
            cv.drawRRect(rrect, Paint()..color = const Color(0xCC0D141F));
            if (frac > 0.01) {
              final fillRect = Rect.fromLTWH(
                rect.left + 1.5,
                rect.top + 1.5,
                max(0, (rect.width - 3.0) * frac),
                max(0, rect.height - 3.0),
              );
              cv.drawRRect(
                RRect.fromRectAndRadius(fillRect, const Radius.circular(99)),
                Paint()..color = fillCol,
              );
            }
            if (aegis) {
              cv.drawRRect(
                RRect.fromRectAndRadius(
                  Rect.fromLTWH(rect.left + 1.5, rect.top + 1.5, rect.width - 3.0, 2.2),
                  const Radius.circular(99),
                ),
                Paint()..color = const Color(0xFF22D3EE),
              );
            }
            cv.drawRRect(
              rrect,
              Paint()
                ..color = col.withValues(alpha: 0.92)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.6,
            );
          }));
        }
      }
    }

    for (final d in engine.decoys) {
      addBot3D(d.x, 0, d.z, 0, 1, d.color, 1, false, 0, 0, 0, true, false,
          engine.time * 2, null);
    }
    for (final p in engine.players) {
      if (!p.alive) continue;
      final isLocal =
          (engine.mode == 'public_client' || engine.mode == 'net_client')
              ? p.id == engine.localNetId
              : p.control == 'local';
      // Hide local player body while in True First-Person View
      if (isLocal && engine.cameraMode == 'fpp' && engine.phase != 'menu') {
        continue;
      }
      final s = p.stats.bodyScale * (p.shrinkTimer > 0 ? 0.65 : 1.0);
      addBot3D(
        p.x,
        p.y,
        p.z,
        p.aimX,
        p.aimZ,
        p.hitFlash > 0 ? Colors.white : p.color,
        s,
        p.aegis > 0,
        p.stats.orbitShields,
        p.shieldAngle,
        p.recoil,
        p.cloakTimer > 0,
        isLocal,
        p.walkPhase,
        engine.phase == 'menu' ? null : (p.hp / max(1, p.maxHp)).clamp(0.0, 1.0),
      );
    }

    // Sleek Glowing Plasma Tracer Bullets (crisp core + soft halo + directional tail!)
    for (final b in engine.bullets) {
      final p = cam.project(_Vec3(b.x, 1.08, b.z));
      if (p == null) continue;
      final spd = sqrt(b.vx * b.vx + b.vz * b.vz);
      final nx = spd > 0.01 ? b.vx / spd : 0.0;
      final nz = spd > 0.01 ? b.vz / spd : 1.0;
      final tail = cam.project(_Vec3(b.x - nx * 1.15, 1.08, b.z - nz * 1.15));
      final rPx = max(2.2, (cam.focal / p.z) * 0.20 * b.scale);
      worldCmds.add(_DrawCmd(p.z, (cv) {
        if (tail != null) {
          cv.drawLine(
            Offset(tail.x, tail.y),
            Offset(p.x, p.y),
            Paint()
              ..color = b.color.withValues(alpha: 0.50)
              ..strokeWidth = rPx * 1.15
              ..strokeCap = StrokeCap.round,
          );
        }
        cv.drawCircle(Offset(p.x, p.y), rPx * 1.55,
            Paint()..color = b.color.withValues(alpha: 0.42));
        cv.drawCircle(Offset(p.x, p.y), rPx, Paint()..color = b.color);
        cv.drawCircle(Offset(p.x, p.y), rPx * 0.48,
            Paint()..color = Colors.white.withValues(alpha: 0.92));
      }));
    }

    // Falling 3D Sky Meteors
    for (final m in engine.meteors) {
      final gp = cam.project(_Vec3(m.x, 0.05, m.z));
      final mp = cam.project(_Vec3(m.x, m.y, m.z));
      if (gp != null && mp != null) {
        worldCmds.add(_DrawCmd(mp.z, (cv) {
          cv.drawCircle(
            Offset(gp.x, gp.y),
            (cam.focal / gp.z) * 2.2,
            Paint()
              ..color = const Color(0x77EA580C)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3,
          );
          cv.drawCircle(Offset(mp.x, mp.y), (cam.focal / mp.z) * 1.2,
              Paint()..color = const Color(0xFFFF6B2B));
          cv.drawCircle(
              Offset(mp.x - 4, mp.y - 4),
              (cam.focal / mp.z) * 0.45,
              Paint()..color = const Color(0xFFFFE57F));
        }));
      }
    }

    // Beams & Chain Lightning
    for (final b in engine.beams) {
      final p1 = cam.project(_Vec3(b.x1, 0.95, b.z1));
      final p2 = cam.project(_Vec3(b.x2, 0.95, b.z2));
      if (p1 != null && p2 != null) {
        final alpha = (b.life / b.maxLife).clamp(0.0, 1.0);
        worldCmds.add(_DrawCmd(min(p1.z, p2.z), (cv) {
          cv.drawLine(
            Offset(p1.x, p1.y),
            Offset(p2.x, p2.y),
            Paint()
              ..color = b.color.withValues(alpha: alpha)
              ..strokeWidth = (cam.focal / p1.z) * b.width
              ..strokeCap = StrokeCap.round,
          );
        }));
      }
    }

    // 3D Particles
    for (final pt in engine.particles) {
      final p = cam.project(_Vec3(pt.x, pt.y, pt.z));
      if (p == null) continue;
      final sPx = max(1.8, (cam.focal / p.z) * (pt.life / pt.maxLife) * 0.3);
      worldCmds.add(_DrawCmd(p.z, (cv) {
        cv.drawRect(
            Rect.fromCenter(
                center: Offset(p.x, p.y), width: sPx, height: sPx),
            Paint()..color = pt.color);
      }));
    }

    // Render all 3D geometry strictly far -> near
    worldCmds.sort((a, b) => b.depth.compareTo(a.depth));
    for (final cmd in worldCmds) {
      cmd.draw(canvas);
    }

    // 6. Floating Damage / Event Text
    for (final f in engine.floats) {
      final p = cam.project(_Vec3(f.x, f.y, f.z));
      if (p == null) continue;
      final alpha = (f.life / f.maxLife).clamp(0.0, 1.0);
      final tp = TextPainter(
        text: TextSpan(
          text: f.text,
          style: TextStyle(
            color: f.color.withValues(alpha: alpha),
            fontSize: f.crit ? 19 : 14,
            fontWeight: FontWeight.w800,
            shadows: const [
              Shadow(color: Colors.black87, blurRadius: 4, offset: Offset(0, 1.5))
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(p.x - tp.width / 2, p.y - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant ArenaPainter oldDelegate) => true;
}

class RadarPainter extends CustomPainter {
  final RiggedNativeEngine engine;
  RadarPainter(this.engine) : super(repaint: engine);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)),
      Paint()..color = const Color(0xCC0D1520),
    );
    final hw = engine.arena.halfW, hd = engine.arena.halfD;
    for (final p in engine.players) {
      if (!p.alive || (p.cloakTimer > 0 && p.id != engine.localNetId)) continue;
      final rx = ((p.x + hw) / (hw * 2)) * (size.width - 10) + 5;
      final rz = ((p.z + hd) / (hd * 2)) * (size.height - 10) + 5;
      final isMe = p.id == engine.localNetId;
      canvas.drawCircle(
          Offset(rx, rz), isMe ? 4.5 : 3.2, Paint()..color = p.color);
      if (isMe) {
        canvas.drawCircle(
          Offset(rx, rz),
          4.5,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant RadarPainter oldDelegate) => true;
}
