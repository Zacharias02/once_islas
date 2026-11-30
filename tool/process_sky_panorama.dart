import 'dart:io';
import 'dart:math' as math;
import 'package:image/image.dart' as img;

void main() {
  const sourcePath =
      '/Users/jl/.gemini/antigravity/brain/f90560ee-f24b-4622-aebc-763398a29919/once_islas_sky_panorama_1795701710913.jpg';
  const targetPath = 'assets/textures/sky_panorama.jpg';

  stdout.writeln('Reading base cloud panorama from $sourcePath...');
  final srcBytes = File(sourcePath).readAsBytesSync();
  final src = img.decodeImage(srcBytes);
  if (src == null) {
    stderr.writeln('Failed to decode source image.');
    exit(1);
  }

  const outW = 2048;
  const outH = 1024;
  final dst = img.Image(width: outW, height: outH, numChannels: 3);

  // Setting sun positioned right at the ocean horizon (half-setting into the sea):
  // sunDirection = normalize(-0.32, 0.016, -0.947)
  final sunLen = math.sqrt(0.32 * 0.32 + 0.016 * 0.016 + 0.947 * 0.947);
  final sunDirX = -0.32 / sunLen;
  final sunDirY = 0.016 / sunLen;
  final sunDirZ = -0.947 / sunLen;

  const srcSkyHeight = 615.0;
  const alpha = 0.35;
  const srcMinU = 0.02;
  const srcSpanU = 0.96;

  // Precompute per-row baseline equalization across the source image
  final rowEndDiffR = List<double>.filled(513, 0.0);
  final rowEndDiffG = List<double>.filled(513, 0.0);
  final rowEndDiffB = List<double>.filled(513, 0.0);

  for (var y = 0; y <= 512; y++) {
    final v = y / 512.0;
    final srcY = (math.pow(v, 1.06) * srcSkyHeight).clamp(0.0, srcSkyHeight);
    var lR = 0.0, lG = 0.0, lB = 0.0;
    var rR = 0.0, rG = 0.0, rB = 0.0;
    const count = 40;
    for (var k = 0; k < count; k++) {
      final uL =
          srcMinU + (alpha * 0.5 + (k - 20) * 0.002) / (1.0 + alpha) * srcSpanU;
      final uR = srcMinU +
          ((1.0 + alpha * 0.5) + (k - 20) * 0.002) / (1.0 + alpha) * srcSpanU;
      final pL = _sampleBilinear(
        src,
        uL.clamp(0.0, 0.999) * (src.width - 1),
        srcY,
      );
      final pR = _sampleBilinear(
        src,
        uR.clamp(0.0, 0.999) * (src.width - 1),
        srcY,
      );
      lR += pL[0];
      lG += pL[1];
      lB += pL[2];
      rR += pR[0];
      rG += pR[1];
      rB += pR[2];
    }
    rowEndDiffR[y] = (lR - rR) / count;
    rowEndDiffG[y] = (lG - rG) / count;
    rowEndDiffB[y] = (lB - rB) / count;
  }

  List<double> sampleCorrectedSrc(double tNorm, double srcY, int yIdx) {
    final srcU = (srcMinU + tNorm * srcSpanU).clamp(0.0, 1.0);
    final raw = _sampleBilinear(src, srcU * (src.width - 1), srcY);
    final shift = tNorm - 0.5;
    return [
      (raw[0] + rowEndDiffR[yIdx] * shift).clamp(0.0, 255.0),
      (raw[1] + rowEndDiffG[yIdx] * shift).clamp(0.0, 255.0),
      (raw[2] + rowEndDiffB[yIdx] * shift).clamp(0.0, 255.0),
    ];
  }

  stdout.writeln(
    'Synthesizing C1-continuous 360-degree Zamboanga Sunset Sky Panorama...',
  );

  for (var y = 0; y <= 512; y++) {
    final v = y / 512.0; // 0 = zenith (+Y), 1 = horizon (Y=0)
    final latitude = (1.0 - v) * (math.pi * 0.5);
    final cosLat = math.cos(latitude);
    final dirY = math.sin(latitude);

    final srcY = (math.pow(v, 1.06) * srcSkyHeight).clamp(0.0, srcSkyHeight);

    for (var x = 0; x < outW; x++) {
      final u = x / outW; // [0, 1)
      // Match flutter_scene's equirectUvToDirection convention:
      // phi = (u - 0.5) * 2 * pi
      final phi = (u - 0.5) * 2.0 * math.pi;
      final dirX = cosLat * math.cos(phi);
      final dirZ = cosLat * math.sin(phi);

      // 1. Sample seamless cloud & sky detail from source panorama
      double srcR, srcG, srcB;
      if (u < alpha) {
        final w = 0.5 * (1.0 - math.cos(math.pi * u / alpha));
        final s1 = sampleCorrectedSrc(u / (1.0 + alpha), srcY, y);
        final s2 = sampleCorrectedSrc((u + 1.0) / (1.0 + alpha), srcY, y);
        srcR = s2[0] * (1.0 - w) + s1[0] * w;
        srcG = s2[1] * (1.0 - w) + s1[1] * w;
        srcB = s2[2] * (1.0 - w) + s1[2] * w;
      } else {
        final s = sampleCorrectedSrc(u / (1.0 + alpha), srcY, y);
        srcR = s[0];
        srcG = s[1];
        srcB = s[2];
      }

      // Extract cloud density mask from source luminance & red/blue ratio
      final lum = (0.299 * srcR + 0.587 * srcG + 0.114 * srcB) / 255.0;
      final warmth = ((srcR - srcB * 0.72) / 255.0).clamp(0.0, 1.0);
      final cloudMask =
          ((lum - 0.42) * 1.9 + warmth * 0.45).clamp(0.0, 1.0) *
          math.pow(v, 0.55);

      // 2. Angular alignment with the 3D setting sun
      final sunDot =
          (dirX * sunDirX + dirY * sunDirY + dirZ * sunDirZ).clamp(-1.0, 1.0);
      final sunAzimuthDot =
          ((dirX * sunDirX + dirZ * sunDirZ) /
                  math.max(
                    1e-4,
                    math.sqrt(
                      (dirX * dirX + dirZ * dirZ) *
                          (sunDirX * sunDirX + sunDirZ * sunDirZ),
                    ),
                  ))
              .clamp(-1.0, 1.0);
      final solarProximity = math.pow((sunAzimuthDot + 1.0) * 0.5, 2.2).toDouble();

      // 3. Multi-band Sunset Atmospheric Gradient (Zenith Indigo -> Violet-Magenta -> Crimson-Tangerine -> Golden Horizon)
      // Zenith: deep twilight indigo-slate
      const zR = 32.0, zG = 40.0, zB = 78.0;
      // Mid-upper sky: dusky violet-rose (Image 3)
      const mR = 148.0, mG = 62.0, mB = 112.0;
      // Lower-mid sky: fiery coral-crimson & tangerine (Image 2 & 3)
      final cR = 238.0 + 17.0 * solarProximity;
      final cG = 92.0 + 38.0 * solarProximity;
      final cB = 62.0 - 18.0 * solarProximity;
      // Horizon band: blazing golden-amber toward sun, warm rose-orange away from sun (Image 1 & 2)
      final hR = 246.0 + 9.0 * solarProximity;
      final hG = 135.0 + 78.0 * solarProximity;
      final hB = 68.0 + 25.0 * solarProximity;

      double skyR, skyG, skyB;
      if (v < 0.38) {
        final t = _smoothstep(0.0, 0.38, v);
        skyR = zR + (mR - zR) * t;
        skyG = zG + (mG - zG) * t;
        skyB = zB + (mB - zB) * t;
      } else if (v < 0.72) {
        final t = _smoothstep(0.38, 0.72, v);
        skyR = mR + (cR - mR) * t;
        skyG = mG + (cG - mG) * t;
        skyB = mB + (cB - mB) * t;
      } else {
        final t = _smoothstep(0.72, 1.0, v);
        skyR = cR + (hR - cR) * t;
        skyG = cG + (hG - cG) * t;
        skyB = cB + (hB - cB) * t;
      }

      // 4. Sunset Cloud Illumination (Magenta-Rose High Clouds + Silvery-Gold & Dark Silhouette Horizon Clouds)
      if (cloudMask > 0.01) {
        // High/mid clouds catch vibrant pink-magenta and fiery orange-gold underlighting
        final cloudGold = math.pow(math.max(0.0, sunDot), 3.0).toDouble();
        final litCloudR = 248.0 * (0.78 + 0.22 * cloudGold);
        final litCloudG = 105.0 + 110.0 * cloudGold;
        final litCloudB = 125.0 * (1.0 - 0.55 * cloudGold);

        // Low horizon cloud cores have dramatic dark violet-charcoal silhouettes with glowing golden rims (Image 2!)
        final lowSilhouette =
            _smoothstep(0.58, 0.92, v) * _smoothstep(0.35, 0.78, cloudMask);
        const darkCloudR = 54.0, darkCloudG = 42.0, darkCloudB = 64.0;

        final cColR = litCloudR * (1.0 - lowSilhouette * 0.72) +
            darkCloudR * (lowSilhouette * 0.72);
        final cColG = litCloudG * (1.0 - lowSilhouette * 0.72) +
            darkCloudG * (lowSilhouette * 0.72);
        final cColB = litCloudB * (1.0 - lowSilhouette * 0.72) +
            darkCloudB * (lowSilhouette * 0.72);

        final blend = (cloudMask * 0.82).clamp(0.0, 0.88);
        skyR = skyR * (1.0 - blend) + cColR * blend;
        skyG = skyG * (1.0 - blend) + cColG * blend;
        skyB = skyB * (1.0 - blend) + cColB * blend;
      }

      // 5. Distant Horizon Mountain Range Silhouettes (leaving a wide open ocean
      // horizon around the setting sun so the half-submerged sun disk is completely unobstructed)
      if (v > 0.78) {
        final straitOpen =
            _smoothstep(0.68, 0.15, sunAzimuthDot); // 0 near sun, 1 away from sun
        final hNorm = 1.0 - v;

        final farRidge =
            _mountainProfile(phi, seed: 1.0, maxElev: 0.078) * straitOpen;
        final midRidge =
            _mountainProfile(phi, seed: 2.7, maxElev: 0.054) * straitOpen;
        final nearRidge =
            _mountainProfile(phi, seed: 5.3, maxElev: 0.034) * straitOpen;

        if (hNorm < farRidge) {
          final edge = _smoothstep(farRidge, farRidge - 0.004, hNorm);
          final rim = _smoothstep(farRidge - 0.012, farRidge, hNorm);
          final farR =
              112.0 + 78.0 * solarProximity + 55.0 * rim * solarProximity;
          final farG =
              48.0 + 42.0 * solarProximity + 38.0 * rim * solarProximity;
          final farB = 76.0 - 14.0 * solarProximity;
          skyR = skyR * (1.0 - edge * 0.85) + farR * (edge * 0.85);
          skyG = skyG * (1.0 - edge * 0.85) + farG * (edge * 0.85);
          skyB = skyB * (1.0 - edge * 0.85) + farB * (edge * 0.85);
        }

        if (hNorm < midRidge) {
          final edge = _smoothstep(midRidge, midRidge - 0.0035, hNorm);
          final rim = _smoothstep(midRidge - 0.009, midRidge, hNorm);
          final midR =
              64.0 + 52.0 * solarProximity + 68.0 * rim * solarProximity;
          final midG =
              32.0 + 24.0 * solarProximity + 36.0 * rim * solarProximity;
          final midB = 58.0 - 10.0 * solarProximity;
          skyR = skyR * (1.0 - edge * 0.92) + midR * (edge * 0.92);
          skyG = skyG * (1.0 - edge * 0.92) + midG * (edge * 0.92);
          skyB = skyB * (1.0 - edge * 0.92) + midB * (edge * 0.92);
        }

        if (hNorm < nearRidge) {
          final edge = _smoothstep(nearRidge, nearRidge - 0.003, hNorm);
          final nearR = 34.0 + 26.0 * solarProximity;
          final nearG = 22.0 + 14.0 * solarProximity;
          final nearB = 42.0;
          skyR = skyR * (1.0 - edge) + nearR * edge;
          skyG = skyG * (1.0 - edge) + nearG * edge;
          skyB = skyB * (1.0 - edge) + nearB * edge;
        }
      }

      // 6. Crisp Half-Submerged Setting Sun Disk at the Ocean Horizon (Image 2!)
      // Subtle warm crimson-orange halo + sharp, unmistakable round solar disk
      // whose lower half dips beneath the horizon line (v = 1.0).
      if (sunDot > 0.0) {
        final subtleHalo = math.pow(sunDot, 16.0).toDouble();
        final rimGlow = math.pow(sunDot, 140.0).toDouble();
        // Crisp solar disk (~2.2 degrees angular radius -> cos(2.2 deg) ~ 0.99926)
        final sunDiskOuter = _smoothstep(0.9986, 0.9991, sunDot);
        final sunDiskCore = _smoothstep(0.9991, 0.9995, sunDot);

        skyR += 68.0 * subtleHalo + 125.0 * rimGlow;
        skyG += 22.0 * subtleHalo + 58.0 * rimGlow;
        skyB += 4.0 * subtleHalo + 10.0 * rimGlow;

        // Warm golden-orange solar limb -> bright ivory-gold solar core
        final diskR = 255.0;
        final diskG = 195.0 + 57.0 * sunDiskCore;
        final diskB = 85.0 + 135.0 * sunDiskCore;

        skyR = skyR * (1.0 - sunDiskOuter) + diskR * sunDiskOuter;
        skyG = skyG * (1.0 - sunDiskOuter) + diskG * sunDiskOuter;
        skyB = skyB * (1.0 - sunDiskOuter) + diskB * sunDiskOuter;
      }

      dst.setPixelRgb(
        x,
        y,
        skyR.round().clamp(0, 255),
        skyG.round().clamp(0, 255),
        skyB.round().clamp(0, 255),
      );
    }
  }

  // Step 2: Zenith polar smoothing (top 48 rows)
  final zenithAvg = _sampleAverageRow(dst, 0, 12);
  for (var y = 0; y < 48; y++) {
    final t = y / 48.0;
    final blend = t * t * (3.0 - 2.0 * t);
    for (var x = 0; x < outW; x++) {
      final p = dst.getPixel(x, y);
      final r =
          (zenithAvg[0] * (1.0 - blend) + p.r * blend).round().clamp(0, 255);
      final g =
          (zenithAvg[1] * (1.0 - blend) + p.g * blend).round().clamp(0, 255);
      final b =
          (zenithAvg[2] * (1.0 - blend) + p.b * blend).round().clamp(0, 255);
      dst.setPixelRgb(x, y, r, g, b);
    }
  }

  // Step 3: Keep rows 488..512 sharp near the setting sun so the half-submerged
  // solar disk sits crisply right on the ocean horizon line (y = 512)!
  final colHorizonR = List<double>.filled(outW, 0.0);
  final colHorizonG = List<double>.filled(outW, 0.0);
  final colHorizonB = List<double>.filled(outW, 0.0);
  for (var x = 0; x < outW; x++) {
    final p = dst.getPixel(x, 512);
    colHorizonR[x] = p.r.toDouble();
    colHorizonG[x] = p.g.toDouble();
    colHorizonB[x] = p.b.toDouble();
  }

  // Deep twilight sea nadir color
  const nadirColor = [18.0, 24.0, 44.0];
  for (var y = 513; y < outH; y++) {
    final t = (y - 512) / 511.0;
    final falloff = math.pow(t, 0.62).toDouble();
    for (var x = 0; x < outW; x++) {
      final r = (colHorizonR[x] * (1.0 - falloff) + nadirColor[0] * falloff)
          .round()
          .clamp(0, 255);
      final g = (colHorizonG[x] * (1.0 - falloff) + nadirColor[1] * falloff)
          .round()
          .clamp(0, 255);
      final b = (colHorizonB[x] * (1.0 - falloff) + nadirColor[2] * falloff)
          .round()
          .clamp(0, 255);
      dst.setPixelRgb(x, y, r, g, b);
    }
  }

  stdout.writeln('Writing 2048x1024 sunset equirectangular panorama to $targetPath...');
  final jpgBytes = img.encodeJpg(dst, quality: 95);
  File(targetPath).writeAsBytesSync(jpgBytes);
  stdout.writeln('Done! Output size: ${jpgBytes.lengthInBytes ~/ 1024} KB');

  // ---------------------------------------------------------------------------
  // Also generate 2048x1024 Tropical Daylight Equirectangular Panorama
  // (assets/textures/sky_panorama_day.jpg)
  // ---------------------------------------------------------------------------
  const dayTargetPath = 'assets/textures/sky_panorama_day.jpg';
  final dstDay = img.Image(width: outW, height: outH, numChannels: 3);

  // Tropical morning/afternoon sun direction (matching IslandWorld.daylightSunDirection):
  // normalize(-0.32, 0.22, -0.921)
  final daySunLen = math.sqrt(0.32 * 0.32 + 0.22 * 0.22 + 0.921 * 0.921);
  final daySunX = -0.32 / daySunLen;
  final daySunY = 0.22 / daySunLen;
  final daySunZ = -0.921 / daySunLen;

  stdout.writeln(
    'Synthesizing C1-continuous 360-degree Tropical Daylight Sky Panorama...',
  );

  for (var y = 0; y <= 512; y++) {
    final v = y / 512.0; // 0 = zenith (+Y), 1 = horizon (Y=0)
    final latitude = (1.0 - v) * (math.pi * 0.5);
    final cosLat = math.cos(latitude);
    final dirY = math.sin(latitude);
    final srcY = (math.pow(v, 1.06) * srcSkyHeight).clamp(0.0, srcSkyHeight);

    for (var x = 0; x < outW; x++) {
      final u = x / outW;
      final phi = (u - 0.5) * 2.0 * math.pi;
      final dirX = cosLat * math.cos(phi);
      final dirZ = cosLat * math.sin(phi);

      double srcR, srcG, srcB;
      if (u < alpha) {
        final w = 0.5 * (1.0 - math.cos(math.pi * u / alpha));
        final s1 = sampleCorrectedSrc(u / (1.0 + alpha), srcY, y);
        final s2 = sampleCorrectedSrc((u + 1.0) / (1.0 + alpha), srcY, y);
        srcR = s2[0] * (1.0 - w) + s1[0] * w;
        srcG = s2[1] * (1.0 - w) + s1[1] * w;
        srcB = s2[2] * (1.0 - w) + s1[2] * w;
      } else {
        final s = sampleCorrectedSrc(u / (1.0 + alpha), srcY, y);
        srcR = s[0];
        srcG = s[1];
        srcB = s[2];
      }

      final lum = (0.299 * srcR + 0.587 * srcG + 0.114 * srcB) / 255.0;
      final warmth = ((srcR - srcB * 0.72) / 255.0).clamp(0.0, 1.0);
      final cloudMask =
          ((lum - 0.44) * 1.85 + warmth * 0.38).clamp(0.0, 1.0) *
          math.pow(v, 0.55);

      final sunDot =
          (dirX * daySunX + dirY * daySunY + dirZ * daySunZ).clamp(-1.0, 1.0);
      final sunAzimuthDot =
          ((dirX * daySunX + dirZ * daySunZ) /
                  math.max(
                    1e-4,
                    math.sqrt(
                      (dirX * dirX + dirZ * dirZ) *
                          (daySunX * daySunX + daySunZ * daySunZ),
                    ),
                  ))
              .clamp(-1.0, 1.0);
      final solarProximity =
          math.pow((sunAzimuthDot + 1.0) * 0.5, 2.0).toDouble();

      // Warm Tropical Daylight Sky Gradient (Turquoise-Cerulean Zenith -> Warm Aqua-Cyan Mid -> Golden-Cream & Jade Horizon)
      const zR = 36.0, zG = 138.0, zB = 188.0;
      const mR = 66.0, mG = 184.0, mB = 214.0;
      final cR = 122.0 + 56.0 * solarProximity;
      final cG = 214.0 + 20.0 * solarProximity;
      final cB = 220.0 - 10.0 * solarProximity;
      final hR = 194.0 + 56.0 * solarProximity;
      final hG = 238.0 + 10.0 * solarProximity;
      final hB = 214.0 - 16.0 * solarProximity;

      double skyR, skyG, skyB;
      if (v < 0.42) {
        final t = _smoothstep(0.0, 0.42, v);
        skyR = zR + (mR - zR) * t;
        skyG = zG + (mG - zG) * t;
        skyB = zB + (mB - zB) * t;
      } else if (v < 0.76) {
        final t = _smoothstep(0.42, 0.76, v);
        skyR = mR + (cR - mR) * t;
        skyG = mG + (cG - mG) * t;
        skyB = mB + (cB - mB) * t;
      } else {
        final t = _smoothstep(0.76, 1.0, v);
        skyR = cR + (hR - cR) * t;
        skyG = cG + (hG - cG) * t;
        skyB = cB + (hB - cB) * t;
      }

      // Warm Sunlit Cream-Ivory Cumulus Clouds with Warm Golden Under-Rims
      if (cloudMask > 0.01) {
        final sunGold = math.pow(math.max(0.0, sunDot), 2.5).toDouble();
        final topCloudR = 252.0 + 3.0 * sunGold;
        final topCloudG = 247.0 + 6.0 * sunGold;
        final topCloudB = 228.0 + 14.0 * sunGold;

        final lowBase =
            _smoothstep(0.62, 0.94, v) * _smoothstep(0.38, 0.80, cloudMask);
        const shadeR = 194.0, shadeG = 214.0, shadeB = 208.0;

        final cColR =
            topCloudR * (1.0 - lowBase * 0.38) + shadeR * (lowBase * 0.38);
        final cColG =
            topCloudG * (1.0 - lowBase * 0.38) + shadeG * (lowBase * 0.38);
        final cColB =
            topCloudB * (1.0 - lowBase * 0.38) + shadeB * (lowBase * 0.38);

        final blend = (cloudMask * 0.85).clamp(0.0, 0.90);
        skyR = skyR * (1.0 - blend) + cColR * blend;
        skyG = skyG * (1.0 - blend) + cColG * blend;
        skyB = skyB * (1.0 - blend) + cColB * blend;
      }

      // Distant Horizon Mountain Range in Warm Tropical Jade-Teal Mist
      if (v > 0.78) {
        final straitOpen = _smoothstep(0.68, 0.15, sunAzimuthDot);
        final hNorm = 1.0 - v;

        final farRidge =
            _mountainProfile(phi, seed: 1.0, maxElev: 0.078) * straitOpen;
        final midRidge =
            _mountainProfile(phi, seed: 2.7, maxElev: 0.054) * straitOpen;
        final nearRidge =
            _mountainProfile(phi, seed: 5.3, maxElev: 0.034) * straitOpen;

        if (hNorm < farRidge) {
          final edge = _smoothstep(farRidge, farRidge - 0.004, hNorm);
          const farR = 136.0, farG = 198.0, farB = 188.0;
          skyR = skyR * (1.0 - edge * 0.82) + farR * (edge * 0.82);
          skyG = skyG * (1.0 - edge * 0.82) + farG * (edge * 0.82);
          skyB = skyB * (1.0 - edge * 0.82) + farB * (edge * 0.82);
        }

        if (hNorm < midRidge) {
          final edge = _smoothstep(midRidge, midRidge - 0.0035, hNorm);
          const midR = 88.0, midG = 160.0, midB = 148.0;
          skyR = skyR * (1.0 - edge * 0.90) + midR * (edge * 0.90);
          skyG = skyG * (1.0 - edge * 0.90) + midG * (edge * 0.90);
          skyB = skyB * (1.0 - edge * 0.90) + midB * (edge * 0.90);
        }

        if (hNorm < nearRidge) {
          final edge = _smoothstep(nearRidge, nearRidge - 0.003, hNorm);
          const nearR = 52.0, nearG = 118.0, nearB = 108.0;
          skyR = skyR * (1.0 - edge) + nearR * edge;
          skyG = skyG * (1.0 - edge) + nearG * edge;
          skyB = skyB * (1.0 - edge) + nearB * edge;
        }
      }

      // Daylight Tropical Sun Disk & Warm Golden Corona
      if (sunDot > 0.0) {
        final subtleHalo = math.pow(sunDot, 12.0).toDouble();
        final rimGlow = math.pow(sunDot, 95.0).toDouble();
        final sunDiskOuter = _smoothstep(0.9985, 0.9991, sunDot);

        skyR += 86.0 * subtleHalo + 165.0 * rimGlow;
        skyG += 72.0 * subtleHalo + 140.0 * rimGlow;
        skyB += 32.0 * subtleHalo + 66.0 * rimGlow;

        skyR = skyR * (1.0 - sunDiskOuter) + 255.0 * sunDiskOuter;
        skyG = skyG * (1.0 - sunDiskOuter) + 248.0 * sunDiskOuter;
        skyB = skyB * (1.0 - sunDiskOuter) + 205.0 * sunDiskOuter;
      }

      dstDay.setPixelRgb(
        x,
        y,
        skyR.round().clamp(0, 255),
        skyG.round().clamp(0, 255),
        skyB.round().clamp(0, 255),
      );
    }
  }

  // Zenith polar smoothing for daylight panorama
  final dayZenithAvg = _sampleAverageRow(dstDay, 0, 12);
  for (var y = 0; y < 48; y++) {
    final t = y / 48.0;
    final blend = t * t * (3.0 - 2.0 * t);
    for (var x = 0; x < outW; x++) {
      final p = dstDay.getPixel(x, y);
      final r = (dayZenithAvg[0] * (1.0 - blend) + p.r * blend)
          .round()
          .clamp(0, 255);
      final g = (dayZenithAvg[1] * (1.0 - blend) + p.g * blend)
          .round()
          .clamp(0, 255);
      final b = (dayZenithAvg[2] * (1.0 - blend) + p.b * blend)
          .round()
          .clamp(0, 255);
      dstDay.setPixelRgb(x, y, r, g, b);
    }
  }

  // Lower hemisphere nadir fill for daylight turquoise sea reflections
  final dayHorizonR = List<double>.filled(outW, 0.0);
  final dayHorizonG = List<double>.filled(outW, 0.0);
  final dayHorizonB = List<double>.filled(outW, 0.0);
  for (var x = 0; x < outW; x++) {
    final p = dstDay.getPixel(x, 512);
    dayHorizonR[x] = p.r.toDouble();
    dayHorizonG[x] = p.g.toDouble();
    dayHorizonB[x] = p.b.toDouble();
  }

  const dayNadirColor = [32.0, 122.0, 116.0];
  for (var y = 513; y < outH; y++) {
    final t = (y - 512) / 511.0;
    final falloff = math.pow(t, 0.62).toDouble();
    for (var x = 0; x < outW; x++) {
      final r =
          (dayHorizonR[x] * (1.0 - falloff) + dayNadirColor[0] * falloff)
              .round()
              .clamp(0, 255);
      final g =
          (dayHorizonG[x] * (1.0 - falloff) + dayNadirColor[1] * falloff)
              .round()
              .clamp(0, 255);
      final b =
          (dayHorizonB[x] * (1.0 - falloff) + dayNadirColor[2] * falloff)
              .round()
              .clamp(0, 255);
      dstDay.setPixelRgb(x, y, r, g, b);
    }
  }

  stdout.writeln(
    'Writing 2048x1024 daylight equirectangular panorama to $dayTargetPath...',
  );
  final dayJpgBytes = img.encodeJpg(dstDay, quality: 95);
  File(dayTargetPath).writeAsBytesSync(dayJpgBytes);
  stdout.writeln('Done! Output size: ${dayJpgBytes.lengthInBytes ~/ 1024} KB');
}

double _smoothstep(double edge0, double edge1, double x) {
  final t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}

/// Periodic ridged-FBM mountain silhouette height profile along azimuth `phi`.
double _mountainProfile(
  double phi, {
  required double seed,
  required double maxElev,
}) {
  // Regional mountain chain envelope (Zamboanga Peninsula mainland + Basilan peaks)
  final chainEnvelope = (0.55 +
          0.35 * math.sin(phi * 2.0 + seed * 1.4) +
          0.25 * math.cos(phi * 3.0 - seed * 0.9))
      .clamp(0.15, 1.0);

  // Ridged mountain peaks (1 - |sin|) across 5 integer harmonics for exact 2*pi periodicity
  final r1 = 1.0 - (math.sin(phi * 4.0 + seed * 1.1)).abs();
  final r2 = 1.0 - (math.sin(phi * 9.0 - seed * 2.3)).abs();
  final r3 = 1.0 - (math.cos(phi * 17.0 + seed * 3.7)).abs();
  final r4 = 1.0 - (math.sin(phi * 31.0 - seed * 5.1)).abs();
  final r5 = 0.5 + 0.5 * math.cos(phi * 53.0 + seed * 7.3);

  final ridge =
      0.44 * (r1 * r1) + 0.28 * r2 + 0.16 * r3 + 0.08 * r4 + 0.04 * r5;
  return maxElev * chainEnvelope * (0.22 + 0.78 * ridge);
}

List<int> _sampleAverageRow(img.Image image, int yStart, int yEnd) {
  var totalR = 0;
  var totalG = 0;
  var totalB = 0;
  var count = 0;
  for (var y = yStart; y <= yEnd && y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      final p = image.getPixel(x, y);
      totalR += p.r.toInt();
      totalG += p.g.toInt();
      totalB += p.b.toInt();
      count++;
    }
  }
  return [totalR ~/ count, totalG ~/ count, totalB ~/ count];
}

List<double> _sampleBilinear(img.Image image, double x, double y) {
  final x0 = x.floor().clamp(0, image.width - 1);
  final y0 = y.floor().clamp(0, image.height - 1);
  final x1 = (x0 + 1).clamp(0, image.width - 1);
  final y1 = (y0 + 1).clamp(0, image.height - 1);

  final fx = x - x0;
  final fy = y - y0;

  final p00 = image.getPixel(x0, y0);
  final p10 = image.getPixel(x1, y0);
  final p01 = image.getPixel(x0, y1);
  final p11 = image.getPixel(x1, y1);

  final r = p00.r * (1 - fx) * (1 - fy) +
      p10.r * fx * (1 - fy) +
      p01.r * (1 - fx) * fy +
      p11.r * fx * fy;

  final g = p00.g * (1 - fx) * (1 - fy) +
      p10.g * fx * (1 - fy) +
      p01.g * (1 - fx) * fy +
      p11.g * fx * fy;

  final b = p00.b * (1 - fx) * (1 - fy) +
      p10.b * fx * (1 - fy) +
      p01.b * (1 - fx) * fy +
      p11.b * fx * fy;

  return [r, g, b];
}
