import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/auth/domain/entities/app_role.dart';
import 'package:y4pido_app/features/auth/domain/entities/app_user.dart';
import 'package:y4pido_app/features/experience_feedback/data/storage/experience_feedback_prompt_storage.dart';
import 'package:y4pido_app/features/experience_feedback/domain/entities/experience_feedback.dart';
import 'package:y4pido_app/features/experience_feedback/domain/entities/experience_feedback_prompt_state.dart';
import 'package:y4pido_app/features/experience_feedback/domain/repositories/experience_feedback_repository.dart';
import 'package:y4pido_app/features/experience_feedback/presentation/viewmodels/experience_feedback_coordinator.dart';

const _customer = AppUser(
  email: 'customer@example.com',
  role: AppRole.customer,
  customerId: 'customer-7',
);
const _driver = AppUser(
  email: 'driver@example.com',
  role: AppRole.courier,
  courierId: 'driver-9',
);

void main() {
  test(
    'waits until the third authenticated session and persists progress',
    () async {
      final storage = _MemoryPromptStorage();
      final repository = _RecordingFeedbackRepository();
      var now = DateTime.utc(2026, 9, 3);

      final firstCoordinator = ExperienceFeedbackCoordinator(
        repository: repository,
        storage: storage,
        now: () => now,
      );
      expect(
        await firstCoordinator.registerSessionAndShouldPrompt(_customer),
        isFalse,
      );
      expect(
        await firstCoordinator.registerSessionAndShouldPrompt(_customer),
        isFalse,
      );

      final coordinatorAfterRestart = ExperienceFeedbackCoordinator(
        repository: repository,
        storage: storage,
        now: () => now,
      );
      expect(
        await coordinatorAfterRestart.registerSessionAndShouldPrompt(_customer),
        isTrue,
      );
      expect(storage.states['customer-customer-7']?.sessionCount, 3);
      expect(
        storage.states['customer-customer-7']?.lastPromptedAt,
        DateTime.utc(2026, 9, 3),
      );
    },
  );

  test('waits seven days after dismissal', () async {
    final storage = _MemoryPromptStorage()
      ..states['customer-customer-7'] = const ExperienceFeedbackPromptState(
        sessionCount: 3,
      );
    final repository = _RecordingFeedbackRepository();
    var now = DateTime.utc(2026, 9, 3);
    final coordinator = ExperienceFeedbackCoordinator(
      repository: repository,
      storage: storage,
      now: () => now,
    );

    await coordinator.dismiss(_customer);
    now = DateTime.utc(2026, 9, 9, 23, 59);
    expect(
      await coordinator.registerSessionAndShouldPrompt(_customer),
      isFalse,
    );
    now = DateTime.utc(2026, 9, 10);
    expect(await coordinator.registerSessionAndShouldPrompt(_customer), isTrue);
  });

  test('waits thirty days after a confirmed submission', () async {
    final storage = _MemoryPromptStorage()
      ..states['driver-driver-9'] = const ExperienceFeedbackPromptState(
        sessionCount: 3,
      );
    final repository = _RecordingFeedbackRepository();
    var now = DateTime.utc(2026, 9, 3, 10);
    final coordinator = ExperienceFeedbackCoordinator(
      repository: repository,
      storage: storage,
      now: () => now,
    );

    await coordinator.submit(user: _driver, rating: 1);
    expect(
      repository.feedback.single.userType,
      ExperienceFeedbackUserType.driver,
    );
    expect(repository.feedback.single.userId, 'driver-9');
    expect(repository.feedback.single.createdAt, now);
    expect(repository.feedback.single.comment, isNull);
    expect(storage.states['driver-driver-9']?.lastSubmittedAt, now);

    now = DateTime.utc(2026, 10, 3, 9, 59);
    expect(await coordinator.registerSessionAndShouldPrompt(_driver), isFalse);
    now = DateTime.utc(2026, 10, 3, 10);
    expect(await coordinator.registerSessionAndShouldPrompt(_driver), isTrue);
  });

  test('does not mark feedback as submitted when the backend fails', () async {
    final storage = _MemoryPromptStorage()
      ..states['customer-customer-7'] = const ExperienceFeedbackPromptState(
        sessionCount: 3,
      );
    final repository = _RecordingFeedbackRepository()..shouldFail = true;
    final coordinator = ExperienceFeedbackCoordinator(
      repository: repository,
      storage: storage,
      now: () => DateTime.utc(2026, 9, 3),
    );

    await expectLater(
      coordinator.submit(
        user: _customer,
        rating: 4,
        comment: 'Podría cargar más rápido.',
      ),
      throwsA(isA<ExperienceFeedbackException>()),
    );
    expect(storage.states['customer-customer-7']?.lastSubmittedAt, isNull);
  });
}

class _MemoryPromptStorage implements ExperienceFeedbackPromptStorage {
  final Map<String, ExperienceFeedbackPromptState> states =
      <String, ExperienceFeedbackPromptState>{};

  @override
  Future<ExperienceFeedbackPromptState> read(String scopeKey) async {
    return states[scopeKey] ?? const ExperienceFeedbackPromptState();
  }

  @override
  Future<void> write(
    String scopeKey,
    ExperienceFeedbackPromptState state,
  ) async {
    states[scopeKey] = state;
  }
}

class _RecordingFeedbackRepository implements ExperienceFeedbackRepository {
  final List<ExperienceFeedback> feedback = <ExperienceFeedback>[];
  bool shouldFail = false;

  @override
  Future<void> submit(ExperienceFeedback value) async {
    if (shouldFail) {
      throw const ExperienceFeedbackException(
        'No pudimos enviar tu valoración. Intenta nuevamente.',
      );
    }
    feedback.add(value);
  }
}
