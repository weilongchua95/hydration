import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 玻璃人：水位只在玻璃人身体轮廓里面涨。
/// 做法：先画玻璃人图，再用 BlendMode.srcATop 画蓝色水层——
/// srcATop 只会画在已有像素（玻璃人身体）上面，透明背景处不会有水，
/// 所以水严格跟着玻璃人的 alpha 轮廓走，不会溢到背景。
/// [percent] 0.0 ~ 1.0，水位从脚底往上填。
class GlassMan extends StatefulWidget {
  final double percent;
  final double height;

  /// 用户上传生成的玻璃人图（PNG bytes，带 alpha 轮廓）；null 用默认玻璃人
  final Uint8List? imageBytes;

  const GlassMan({
    super.key,
    required this.percent,
    this.height = 380,
    this.imageBytes,
  });

  @override
  State<GlassMan> createState() => _GlassManState();
}

class _GlassManState extends State<GlassMan>
    with TickerProviderStateMixin {
  late final AnimationController _waveController;
  late final AnimationController _levelController;
  late Animation<double> _levelAnim;
  ui.Image? _image;

  static Future<ui.Image>? _imageFuture;

  static Future<ui.Image> _loadImage() {
    return _imageFuture ??= () async {
      final data = await rootBundle.load('assets/glass_man.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      return frame.image;
    }();
  }

  Future<ui.Image> _loadCustom(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  void _resolveImage() {
    final bytes = widget.imageBytes;
    if (bytes == null) {
      _loadImage().then((img) {
        if (mounted && widget.imageBytes == null) {
          setState(() => _image = img);
        }
      });
    } else {
      _loadCustom(bytes).then((img) {
        if (mounted && identical(widget.imageBytes, bytes)) {
          setState(() => _image = img);
        }
      }).catchError((_) {
        // 自定义图坏了就回退默认玻璃人
        _loadImage().then((img) {
          if (mounted) setState(() => _image = img);
        });
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
    _levelController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _levelAnim = Tween<double>(
      begin: widget.percent.clamp(0.0, 1.0),
      end: widget.percent.clamp(0.0, 1.0),
    ).animate(CurvedAnimation(parent: _levelController, curve: Curves.easeOut));
    _resolveImage();
  }

  @override
  void didUpdateWidget(GlassMan oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.imageBytes, widget.imageBytes)) {
      _resolveImage();
    }
    if (oldWidget.percent != widget.percent) {
      _levelAnim = Tween<double>(
        begin: _levelAnim.value,
        end: widget.percent.clamp(0.0, 1.0),
      ).animate(
          CurvedAnimation(parent: _levelController, curve: Curves.easeOut));
      _levelController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _waveController.dispose();
    _levelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    // 按图片真实比例（默认图 500x1291，自定义图按抠出的人物比例）
    final aspect = image == null ? 500 / 1291 : image.width / image.height;
    final width = widget.height * aspect;
    if (image == null) {
      return SizedBox(
        width: width,
        height: widget.height,
        child: widget.imageBytes != null
            ? Image.memory(widget.imageBytes!, fit: BoxFit.contain)
            : Image.asset('assets/glass_man.png', fit: BoxFit.contain),
      );
    }
    return SizedBox(
      width: width,
      height: widget.height,
      child: AnimatedBuilder(
        animation: Listenable.merge([_waveController, _levelController]),
        builder: (context, _) {
          return CustomPaint(
            size: Size(width, widget.height),
            painter: _GlassManPainter(
              image: image,
              percent: _levelAnim.value,
              phase: _waveController.value,
            ),
          );
        },
      ),
    );
  }
}

class _GlassManPainter extends CustomPainter {
  final ui.Image image;
  final double percent;
  final double phase;

  _GlassManPainter({
    required this.image,
    required this.percent,
    required this.phase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    // saveLayer 让 srcATop 只作用在这一层里画过的玻璃人像素上
    canvas.saveLayer(rect, Paint());
    // 1. 玻璃人本体
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      rect,
      Paint()..filterQuality = FilterQuality.high,
    );
    // 2. 身体里面的水（srcATop = 只填在玻璃人轮廓内）
    if (percent > 0) {
      final p = percent.clamp(0.0, 1.0);
      final waterTop = size.height * (1 - p);
      final waveHeight = size.height * 0.008;

      final path = Path()..moveTo(0, size.height);
      path.lineTo(0, waterTop);
      for (double x = 0; x <= size.width; x += 3) {
        final y = waterTop +
            math.sin((x / size.width * 2 * math.pi) + phase * 2 * math.pi) *
                waveHeight;
        path.lineTo(x, y);
      }
      path.lineTo(size.width, size.height);
      path.close();

      final waterPaint = Paint()
        ..blendMode = BlendMode.srcATop
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.lightBlueAccent.withValues(alpha: 0.55),
            Colors.blue.withValues(alpha: 0.72),
            Colors.blue.shade800.withValues(alpha: 0.82),
          ],
        ).createShader(Rect.fromLTWH(0, waterTop, size.width, size.height));
      canvas.drawPath(path, waterPaint);

      // 水面亮线
      final surfacePaint = Paint()
        ..blendMode = BlendMode.srcATop
        ..color = Colors.white.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      final surface = Path();
      for (double x = 0; x <= size.width; x += 3) {
        final y = waterTop +
            math.sin((x / size.width * 2 * math.pi) + phase * 2 * math.pi) *
                waveHeight;
        if (x == 0) {
          surface.moveTo(x, y);
        } else {
          surface.lineTo(x, y);
        }
      }
      canvas.drawPath(surface, surfacePaint);

      // 泡泡（同样只在身体内）
      final bubblePaint = Paint()
        ..blendMode = BlendMode.srcATop
        ..color = Colors.white.withValues(alpha: 0.5);
      final random = math.Random(42);
      for (int i = 0; i < 22; i++) {
        final bx = size.width * (0.18 + random.nextDouble() * 0.64);
        final speed = 0.4 + random.nextDouble() * 0.8;
        final seed = random.nextDouble();
        final rise = ((phase * speed) + seed) % 1.0;
        final by = size.height - rise * (size.height - waterTop);
        if (by < waterTop + 8) continue;
        final r = 1.5 + random.nextDouble() * 3.5;
        canvas.drawCircle(Offset(bx, by), r, bubblePaint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlassManPainter old) =>
      old.percent != percent || old.phase != phase || old.image != image;
}

/// 不同进度的状态文案
String hydrationStatusText(double percent) {
  if (percent <= 0) return '还没喝水，玻璃人是空的';
  if (percent < 0.25) return '刚开始喝，继续加油';
  if (percent < 0.5) return '喝到一半不到，慢慢来';
  if (percent < 0.75) return '过半了，做得好';
  if (percent < 1.0) return '快达标了，再喝一点';
  return '今日目标完成，玻璃人满了';
}
