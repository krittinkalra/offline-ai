import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Beautiful, minimalistic loading indicator for model initialization
class ModelLoadingIndicator extends StatefulWidget {
  final String? message;
  final ColorScheme colorScheme;

  const ModelLoadingIndicator({
    super.key,
    this.message,
    required this.colorScheme,
  });

  @override
  State<ModelLoadingIndicator> createState() => _ModelLoadingIndicatorState();
}

class _ModelLoadingIndicatorState extends State<ModelLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat();

    _animation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInOut,
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: widget.colorScheme.surfaceContainerHighest.withOpacity(0.6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: widget.colorScheme.outline.withOpacity(0.1),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Animated loading dots
          SizedBox(
            width: 24,
            height: 24,
            child: AnimatedBuilder(
              animation: _animation,
              builder: (context, child) {
                return CustomPaint(
                  painter: _LoadingDotsPainter(
                    progress: _animation.value,
                    color: widget.colorScheme.primary,
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 16),
          // Loading message
          Flexible(
            child: Text(
              widget.message ?? 'Initializing model...',
              style: TextStyle(
                fontSize: 14,
                color: widget.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Custom painter for animated loading dots
class _LoadingDotsPainter extends CustomPainter {
  final double progress;
  final Color color;

  _LoadingDotsPainter({
    required this.progress,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final dotRadius = 3.0;
    final spacing = 6.0;
    final centerY = size.height / 2;
    final startX = size.width / 2 - spacing;

    for (int i = 0; i < 3; i++) {
      final offset = (progress * 2 * math.pi) + (i * 2 * math.pi / 3);
      final opacity = (0.3 + 0.7 * ((math.sin(offset) + 1) / 2)).clamp(0.3, 1.0);
      final x = startX + (i * spacing);

      final paint = Paint()
        ..color = color.withOpacity(opacity)
        ..style = PaintingStyle.fill;

      canvas.drawCircle(
        Offset(x, centerY),
        dotRadius,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_LoadingDotsPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}

