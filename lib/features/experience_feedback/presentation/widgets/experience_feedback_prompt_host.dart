import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_focus_scroll_field.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../auth/domain/entities/app_user.dart';
import '../../domain/repositories/experience_feedback_repository.dart';
import '../viewmodels/experience_feedback_coordinator.dart';

class ExperienceFeedbackPromptHost extends ConsumerStatefulWidget {
  const ExperienceFeedbackPromptHost({
    super.key,
    required this.user,
    required this.child,
  });

  final AppUser user;
  final Widget child;

  @override
  ConsumerState<ExperienceFeedbackPromptHost> createState() =>
      _ExperienceFeedbackPromptHostState();
}

class _ExperienceFeedbackPromptHostState
    extends ConsumerState<ExperienceFeedbackPromptHost> {
  bool _hasEvaluatedSession = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _evaluatePrompt());
  }

  @override
  void didUpdateWidget(covariant ExperienceFeedbackPromptHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (ExperienceFeedbackIdentity.fromUser(oldWidget.user)?.scopeKey ==
        ExperienceFeedbackIdentity.fromUser(widget.user)?.scopeKey) {
      return;
    }
    _hasEvaluatedSession = false;
    WidgetsBinding.instance.addPostFrameCallback((_) => _evaluatePrompt());
  }

  Future<void> _evaluatePrompt() async {
    if (!mounted || _hasEvaluatedSession) return;
    _hasEvaluatedSession = true;
    final coordinator = ref.read(experienceFeedbackCoordinatorProvider);
    final shouldPrompt = await coordinator.registerSessionAndShouldPrompt(
      widget.user,
    );
    if (!mounted || !shouldPrompt) return;

    final result = await showModalBottomSheet<_FeedbackPromptResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _ExperienceFeedbackSheet(
        onSubmit: ({required rating, comment}) {
          return coordinator.submit(
            user: widget.user,
            rating: rating,
            comment: comment,
          );
        },
      ),
    );
    if (!mounted) return;

    if (result == _FeedbackPromptResult.submitted) {
      AppToast.show(
        context,
        type: AppToastType.success,
        message: 'Gracias por ayudarnos a mejorar la aplicación.',
      );
      return;
    }
    await coordinator.dismiss(widget.user);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

enum _FeedbackPromptResult { submitted, dismissed }

class _ExperienceFeedbackSheet extends StatefulWidget {
  const _ExperienceFeedbackSheet({required this.onSubmit});

  final Future<void> Function({required int rating, String? comment}) onSubmit;

  @override
  State<_ExperienceFeedbackSheet> createState() =>
      _ExperienceFeedbackSheetState();
}

class _ExperienceFeedbackSheetState extends State<_ExperienceFeedbackSheet> {
  final TextEditingController _commentController = TextEditingController();
  int _rating = 0;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_rating < 1 || _isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await widget.onSubmit(rating: _rating, comment: _commentController.text);
      if (!mounted) return;
      Navigator.of(context).pop(_FeedbackPromptResult.submitted);
    } on ExperienceFeedbackException catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = 'No pudimos enviar tu valoración. Intenta nuevamente.';
      });
    }
  }

  void _dismiss() {
    if (_isSubmitting) return;
    Navigator.of(context).pop(_FeedbackPromptResult.dismissed);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                '¿Cómo está siendo tu experiencia con la app?',
                key: const ValueKey('experience_feedback_title'),
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Tu opinión es sobre la aplicación en general y nos ayuda a mejorarla.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Semantics(
                label: _rating == 0
                    ? 'Sin puntuación seleccionada'
                    : 'Puntuación seleccionada: $_rating de 5 estrellas',
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    for (var value = 1; value <= 5; value++)
                      IconButton(
                        key: ValueKey<String>(
                          'experience_feedback_star_$value',
                        ),
                        tooltip: value == 1 ? '1 estrella' : '$value estrellas',
                        onPressed: _isSubmitting
                            ? null
                            : () => setState(() => _rating = value),
                        iconSize: 36,
                        color: theme.colorScheme.primary,
                        icon: Icon(
                          value <= _rating
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              AppInputSurface(
                child: TextField(
                  key: const ValueKey('experience_feedback_comment'),
                  controller: _commentController,
                  enabled: !_isSubmitting,
                  minLines: 3,
                  maxLines: 5,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Comentario (opcional)',
                    hintText: 'Cuéntanos qué podríamos mejorar',
                  ),
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _errorMessage!,
                  key: const ValueKey('experience_feedback_error'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                key: const ValueKey('experience_feedback_submit'),
                onPressed: _rating == 0 || _isSubmitting ? null : _submit,
                child: _isSubmitting
                    ? SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.colorScheme.onPrimary,
                        ),
                      )
                    : const Text('Enviar valoración'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                key: const ValueKey('experience_feedback_dismiss'),
                onPressed: _isSubmitting ? null : _dismiss,
                child: const Text('Ahora no'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
