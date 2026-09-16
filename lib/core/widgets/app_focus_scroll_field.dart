import 'package:flutter/material.dart';

import '../ui/app_tokens.dart';

class AppInputSurface extends StatelessWidget {
  const AppInputSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isInsideCard = context.findAncestorWidgetOfExactType<Card>() != null;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadii.control),
        boxShadow: isInsideCard
            ? const []
            : [
                BoxShadow(
                  color: scheme.shadow.withValues(alpha: 0.10),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
      ),
      child: child,
    );
  }
}

class AppFocusScrollField extends StatefulWidget {
  const AppFocusScrollField({
    super.key,
    required this.child,
    this.withSurface = true,
  });

  final Widget child;
  final bool withSurface;

  @override
  State<AppFocusScrollField> createState() => _AppFocusScrollFieldState();
}

class _AppFocusScrollFieldState extends State<AppFocusScrollField> {
  static const Duration _scrollDuration = Duration(milliseconds: 250);

  final GlobalKey _targetKey = GlobalKey();
  bool _hasFocus = false;
  double _keyboardInset = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    if (_hasFocus && keyboardInset != _keyboardInset) {
      _scrollToTopAfterLayout();
    }
    _keyboardInset = keyboardInset;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      onFocusChange: _handleFocusChange,
      child: KeyedSubtree(
        key: _targetKey,
        child: widget.withSurface
            ? AppInputSurface(child: widget.child)
            : widget.child,
      ),
    );
  }

  void _handleFocusChange(bool hasFocus) {
    _hasFocus = hasFocus;
    if (!hasFocus) return;

    _scrollToTopAfterLayout();
    Future<void>.delayed(_scrollDuration, _scrollToTopAfterLayout);
  }

  void _scrollToTopAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_hasFocus) return;
      final targetContext = _targetKey.currentContext;
      if (targetContext == null) return;

      Scrollable.ensureVisible(
        targetContext,
        alignment: 0,
        alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
        duration: _scrollDuration,
        curve: Curves.easeOutCubic,
      );
    });
  }
}

EdgeInsets appKeyboardAwareScrollPadding(
  BuildContext context,
  EdgeInsets padding,
) {
  final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
  if (keyboardInset <= 0) return padding;

  final visibleHeight = MediaQuery.sizeOf(context).height - keyboardInset;
  return padding.copyWith(
    bottom: visibleHeight > padding.bottom ? visibleHeight : padding.bottom,
  );
}
