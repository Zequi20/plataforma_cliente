import 'package:flutter/material.dart';

class AppShimmerPlaceholder extends StatefulWidget {
  const AppShimmerPlaceholder({
    super.key,
    required this.width,
    required this.height,
    required this.borderRadius,
    this.baseColor,
    this.highlightColor,
    this.duration = const Duration(milliseconds: 1200),
  });

  final double width;
  final double height;
  final BorderRadius borderRadius;
  final Color? baseColor;
  final Color? highlightColor;
  final Duration duration;

  @override
  State<AppShimmerPlaceholder> createState() => _AppShimmerPlaceholderState();
}

class _AppShimmerPlaceholderState extends State<AppShimmerPlaceholder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final baseColor =
        widget.baseColor ??
        Color.lerp(colorScheme.surface, colorScheme.onSurface, 0.08)!;
    final highlightColor =
        widget.highlightColor ?? Color.lerp(baseColor, Colors.white, 0.45)!;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final x = -1.8 + (_controller.value * 3.6);
        return ClipRRect(
          borderRadius: widget.borderRadius,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(x, -0.2),
                end: Alignment(x + 1.2, 0.2),
                colors: <Color>[baseColor, highlightColor, baseColor],
                stops: const <double>[0.2, 0.45, 0.7],
              ),
            ),
            child: SizedBox(width: widget.width, height: widget.height),
          ),
        );
      },
    );
  }
}
