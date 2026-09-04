import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_provider.dart';
import '../../../auth/domain/entities/app_role.dart';
import '../../../auth/domain/entities/app_user.dart';
import '../../data/repositories/api_experience_feedback_repository.dart';
import '../../data/storage/experience_feedback_prompt_storage.dart';
import '../../domain/entities/experience_feedback.dart';
import '../../domain/experience_feedback_prompt_policy.dart';
import '../../domain/repositories/experience_feedback_repository.dart';

final experienceFeedbackRepositoryProvider =
    Provider<ExperienceFeedbackRepository>((ref) {
      return ApiExperienceFeedbackRepository(dio: ref.read(dioProvider));
    });

final experienceFeedbackPromptStorageProvider =
    Provider<ExperienceFeedbackPromptStorage>((ref) {
      return SecureExperienceFeedbackPromptStorage();
    });

final experienceFeedbackClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

final experienceFeedbackCoordinatorProvider =
    Provider<ExperienceFeedbackCoordinator>((ref) {
      return ExperienceFeedbackCoordinator(
        repository: ref.read(experienceFeedbackRepositoryProvider),
        storage: ref.read(experienceFeedbackPromptStorageProvider),
        now: ref.read(experienceFeedbackClockProvider),
      );
    });

class ExperienceFeedbackCoordinator {
  ExperienceFeedbackCoordinator({
    required ExperienceFeedbackRepository repository,
    required ExperienceFeedbackPromptStorage storage,
    required DateTime Function() now,
    this.policy = const ExperienceFeedbackPromptPolicy(),
  }) : _repository = repository,
       _storage = storage,
       _now = now;

  final ExperienceFeedbackRepository _repository;
  final ExperienceFeedbackPromptStorage _storage;
  final DateTime Function() _now;
  final ExperienceFeedbackPromptPolicy policy;

  Future<bool> registerSessionAndShouldPrompt(AppUser user) async {
    final identity = ExperienceFeedbackIdentity.fromUser(user);
    if (identity == null) return false;

    try {
      final state = await _storage.read(identity.scopeKey);
      final nextState = state.copyWith(sessionCount: state.sessionCount + 1);
      final now = _now().toUtc();
      final shouldPrompt = policy.shouldPrompt(state: nextState, now: now);
      await _storage.write(
        identity.scopeKey,
        shouldPrompt ? nextState.copyWith(lastPromptedAt: now) : nextState,
      );
      return shouldPrompt;
    } catch (error) {
      debugPrint(
        'No se pudo evaluar la valoración de experiencia: '
        '${error.runtimeType}',
      );
      return false;
    }
  }

  Future<void> dismiss(AppUser user) async {
    final identity = ExperienceFeedbackIdentity.fromUser(user);
    if (identity == null) return;

    try {
      final state = await _storage.read(identity.scopeKey);
      await _storage.write(
        identity.scopeKey,
        state.copyWith(lastDismissedAt: _now().toUtc()),
      );
    } catch (error) {
      debugPrint(
        'No se pudo guardar el aplazamiento de valoración: '
        '${error.runtimeType}',
      );
    }
  }

  Future<void> submit({
    required AppUser user,
    required int rating,
    String? comment,
  }) async {
    final identity = ExperienceFeedbackIdentity.fromUser(user);
    if (identity == null) {
      throw const ExperienceFeedbackException(
        'No pudimos enviar tu valoración. Intenta nuevamente.',
      );
    }

    final createdAt = _now().toUtc();
    final normalizedComment = comment?.trim();
    await _repository.submit(
      ExperienceFeedback(
        userId: identity.userId,
        userType: identity.userType,
        rating: rating,
        comment: normalizedComment == null || normalizedComment.isEmpty
            ? null
            : normalizedComment,
        createdAt: createdAt,
      ),
    );

    final state = await _storage.read(identity.scopeKey);
    await _storage.write(
      identity.scopeKey,
      state.copyWith(lastSubmittedAt: createdAt),
    );
  }
}

@immutable
class ExperienceFeedbackIdentity {
  const ExperienceFeedbackIdentity({
    required this.scopeKey,
    required this.userType,
    this.userId,
  });

  final String scopeKey;
  final ExperienceFeedbackUserType userType;
  final String? userId;

  static ExperienceFeedbackIdentity? fromUser(AppUser user) {
    final (userType, userId) = switch (user.role) {
      AppRole.customer => (
        ExperienceFeedbackUserType.customer,
        _nonEmpty(user.customerId),
      ),
      AppRole.courier => (
        ExperienceFeedbackUserType.driver,
        _nonEmpty(user.courierId),
      ),
      AppRole.merchant => (null, null),
    };
    if (userType == null) return null;
    return ExperienceFeedbackIdentity(
      scopeKey: '${userType.apiValue.toLowerCase()}-${userId ?? 'device'}',
      userType: userType,
      userId: userId,
    );
  }
}

String? _nonEmpty(String? value) {
  final normalized = value?.trim();
  if (normalized == null || normalized.isEmpty) return null;
  return normalized;
}
