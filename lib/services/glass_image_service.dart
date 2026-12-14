import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_selfie_segmentation/google_mlkit_selfie_segmentation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// 上传照片自动变玻璃人：
/// ML Kit selfie segmentation 离线抠出人物轮廓（alpha），
/// 再叠加玻璃质感滤镜（去色 + 冷色调 + 提亮高光），
/// 生成带透明轮廓的 PNG，base64 存 Firestore。
/// 水位遮罩用的就是这张图的 alpha，所以水只在人物轮廓里面涨。
class GlassImageService {
  /// 选一张照片并处理成玻璃人图，返回 base64；用户取消返回 null。
  /// 失败抛中文提示的 Exception。
  static Future<String?> pickAndMakeGlass() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      maxHeight: 1600,
      imageQuality: 92,
    );
    if (file == null) return null;
    return makeGlassFromFile(file.path);
  }

  static Future<String> makeGlassFromFile(String path) async {
    final bytes = await File(path).readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw Exception('这张图片读不了，请换一张照片试试');
    }
    var oriented = img.bakeOrientation(decoded);
    // 控制尺寸，抠图和存云端都更快
    if (oriented.height > 1200) {
      oriented = img.copyResize(oriented, height: 1200);
    }

    // 写临时文件给 ML Kit（保证方向和尺寸与 mask 对齐）
    final tmpDir = await getTemporaryDirectory();
    final tmpFile = File(
        '${tmpDir.path}/glass_input_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await tmpFile.writeAsBytes(img.encodeJpg(oriented, quality: 92));

    final segmenter = SelfieSegmenter(
      mode: SegmenterMode.single,
      enableRawSizeMask: false,
    );
    SegmentationMask? mask;
    try {
      mask = await segmenter
          .processImage(InputImage.fromFilePath(tmpFile.path));
    } catch (_) {
      throw Exception('抠图失败，请换一张人物清楚的照片试试');
    } finally {
      await segmenter.close();
      if (await tmpFile.exists()) await tmpFile.delete();
    }
    if (mask == null || mask.confidences.isEmpty) {
      throw Exception('认不出人物，请换一张全身或半身清楚的照片');
    }

    final jpgBytes = Uint8List.fromList(img.encodeJpg(oriented, quality: 95));
    final result = await compute(_buildGlassPng, <String, dynamic>{
      'jpg': jpgBytes,
      'maskW': mask.width,
      'maskH': mask.height,
      'conf': Float64List.fromList(mask.confidences),
    });
    if (result == null) {
      throw Exception('认不出人物轮廓，请换一张照片试试');
    }
    return base64Encode(result);
  }
}

/// 在 isolate 里做像素处理：裁剪到人物范围 + alpha 轮廓 + 玻璃滤镜 + 压缩。
Uint8List? _buildGlassPng(Map<String, dynamic> args) {
  final jpg = args['jpg'] as Uint8List;
  final maskW = args['maskW'] as int;
  final maskH = args['maskH'] as int;
  final conf = args['conf'] as Float64List;
  final src = img.decodeImage(jpg);
  if (src == null) return null;

  double confAt(int x, int y) {
    final mx = (x * maskW / src.width).floor().clamp(0, maskW - 1);
    final my = (y * maskH / src.height).floor().clamp(0, maskH - 1);
    return conf[my * maskW + mx];
  }

  // 人物范围（置信度 > 0.5 的包围盒）
  var minX = src.width, minY = src.height, maxX = -1, maxY = -1;
  var fgCount = 0;
  for (var y = 0; y < src.height; y += 2) {
    for (var x = 0; x < src.width; x += 2) {
      if (confAt(x, y) > 0.5) {
        fgCount++;
        if (x < minX) minX = x;
        if (y < minY) minY = y;
        if (x > maxX) maxX = x;
        if (y > maxY) maxY = y;
      }
    }
  }
  if (maxX < 0 || fgCount < 200) return null;
  final padX = ((maxX - minX) * 0.04).round();
  final padY = ((maxY - minY) * 0.02).round();
  minX = math.max(0, minX - padX);
  minY = math.max(0, minY - padY);
  maxX = math.min(src.width - 1, maxX + padX);
  maxY = math.min(src.height - 1, maxY + padY);

  final outW = maxX - minX + 1;
  final outH = maxY - minY + 1;
  var out = img.Image(width: outW, height: outH, numChannels: 4);

  for (var y = 0; y < outH; y++) {
    for (var x = 0; x < outW; x++) {
      final sx = minX + x;
      final sy = minY + y;
      final c = confAt(sx, sy);
      // 边缘羽化
      final t = ((c - 0.35) / 0.3).clamp(0.0, 1.0);
      final alpha = (t * t * (3 - 2 * t) * 240).round();
      if (alpha <= 2) {
        out.setPixelRgba(x, y, 0, 0, 0, 0);
        continue;
      }
      final p = src.getPixel(sx, sy);
      final r = p.r.toDouble();
      final g = p.g.toDouble();
      final b = p.b.toDouble();
      final gray = 0.299 * r + 0.587 * g + 0.114 * b;
      // 玻璃质感：去色提亮 + 冷蓝色调 + 高光增强
      final glassR = (gray * 0.88 + 34).clamp(0, 255);
      final glassG = (gray * 0.96 + 40).clamp(0, 255);
      final glassB = (gray * 1.10 + 54).clamp(0, 255);
      // 保留一点原色（衣服颜色淡淡透出来）
      final mix = 0.78;
      final or_ = (glassR * mix + r * (1 - mix)).round().clamp(0, 255);
      final og = (glassG * mix + g * (1 - mix)).round().clamp(0, 255);
      final ob = (glassB * mix + b * (1 - mix)).round().clamp(0, 255);
      out.setPixelRgba(x, y, or_, og, ob, alpha);
    }
  }

  // 压缩到能存进 Firestore 文档（base64 后控制在约 680KB 内）
  var png = img.encodePng(out, level: 6);
  while (png.length > 510000 && out.height > 420) {
    out = img.copyResize(out, height: (out.height * 0.82).round());
    png = img.encodePng(out, level: 6);
  }
  return Uint8List.fromList(png);
}
