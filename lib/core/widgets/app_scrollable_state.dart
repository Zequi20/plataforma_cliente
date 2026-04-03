import 'package:flutter/material.dart';

class AppScrollableState extends StatelessWidget {
  const AppScrollableState({
    super.key,
    required this.child,
    this.topSpacing = 120,
    this.horizontalPadding,
  });

  final Widget child;
  final double topSpacing;
  final EdgeInsetsGeometry? horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final centeredChild = horizontalPadding == null
        ? child
        : Padding(padding: horizontalPadding!, child: child);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(height: topSpacing),
        Center(child: centeredChild),
      ],
    );
  }
}
