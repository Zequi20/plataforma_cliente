import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/auth/domain/entities/app_role.dart';
import 'package:y4pido_app/features/auth/domain/entities/app_user.dart';
import 'package:y4pido_app/features/experience_feedback/data/storage/experience_feedback_prompt_storage.dart';
import 'package:y4pido_app/features/experience_feedback/domain/entities/experience_feedback.dart';
import 'package:y4pido_app/features/experience_feedback/domain/entities/experience_feedback_prompt_state.dart';
import 'package:y4pido_app/features/experience_feedback/domain/repositories/experience_feedback_repository.dart';
import 'package:y4pido_app/features/experience_feedback/presentation/viewmodels/experience_feedback_coordinator.dart';
import 'package:y4pido_app/features/experience_feedback/presentation/widgets/experience_feedback_prompt_host.dart';

const _customer = AppUser(
  email: 'customer@example.com',
  role: AppRole.customer,
  customerId: 'customer-1',
);
const _driver = AppUser(
  email: 'driver@example.com',
  role: AppRole.courier,
  courierId: 'driver-1',
);

void main() {
  testWidgets('customer sends five stars with an optional comment', (
    tester,
  ) async {
    final storage = _eligibleStorage('customer-customer-1');
    final repository = _RecordingFeedbackRepository();
    final now = DateTime.utc(2026, 9, 3, 12);
    await _pumpHost(
      tester,
      user: _customer,
      storage: storage,
      repository: repository,
      now: now,
    );

    expect(
      find.text('¿Cómo está siendo tu experiencia con la app?'),
      findsOneWidget,
    );
    expect(find.textContaining('aplicación en general'), findsOneWidget);
    expect(find.byIcon(Icons.star_border_rounded), findsNWidgets(5));

    await tester.tap(find.byKey(const ValueKey('experience_feedback_star_5')));
    await tester.enterText(
      find.byKey(const ValueKey('experience_feedback_comment')),
      'Me gusta, pero agregaría más filtros.',
    );
    await tester.tap(find.byKey(const ValueKey('experience_feedback_submit')));
    await tester.pumpAndSettle();

    expect(repository.feedback, hasLength(1));
    expect(
      repository.feedback.single.userType,
      ExperienceFeedbackUserType.customer,
    );
    expect(repository.feedback.single.rating, 5);
    expect(
      repository.feedback.single.comment,
      'Me gusta, pero agregaría más filtros.',
    );
    expect(repository.feedback.single.createdAt, now);
    expect(storage.states['customer-customer-1']?.lastSubmittedAt, now);
    expect(
      find.byKey(const ValueKey('experience_feedback_title')),
      findsNothing,
    );
  });

  testWidgets('driver sends one star without a comment', (tester) async {
    final storage = _eligibleStorage('driver-driver-1');
    final repository = _RecordingFeedbackRepository();
    await _pumpHost(
      tester,
      user: _driver,
      storage: storage,
      repository: repository,
      now: DateTime.utc(2026, 9, 3),
    );

    await tester.tap(find.byKey(const ValueKey('experience_feedback_star_1')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('experience_feedback_submit')));
    await tester.pumpAndSettle();

    expect(
      repository.feedback.single.userType,
      ExperienceFeedbackUserType.driver,
    );
    expect(repository.feedback.single.userId, 'driver-1');
    expect(repository.feedback.single.rating, 1);
    expect(repository.feedback.single.comment, isNull);
  });

  testWidgets('customer prompt stays above the bottom system inset', (
    tester,
  ) async {
    const systemBottomInset = 40.0;
    await _pumpHost(
      tester,
      user: _customer,
      storage: _eligibleStorage('customer-customer-1'),
      repository: _RecordingFeedbackRepository(),
      now: DateTime.utc(2026, 9, 3),
      systemBottomInset: systemBottomInset,
    );

    final screenBottom = tester.getRect(find.byType(Scaffold)).bottom;
    final actionBottom = tester
        .getRect(find.byKey(const ValueKey('experience_feedback_submit')))
        .bottom;

    expect(actionBottom, lessThanOrEqualTo(screenBottom - systemBottomInset));
  });

  testWidgets('courier prompt stays above the bottom system inset', (
    tester,
  ) async {
    const systemBottomInset = 40.0;
    await _pumpHost(
      tester,
      user: _driver,
      storage: _eligibleStorage('driver-driver-1'),
      repository: _RecordingFeedbackRepository(),
      now: DateTime.utc(2026, 9, 3),
      systemBottomInset: systemBottomInset,
    );

    final screenBottom = tester.getRect(find.byType(Scaffold)).bottom;
    final actionBottom = tester
        .getRect(find.byKey(const ValueKey('experience_feedback_submit')))
        .bottom;

    expect(actionBottom, lessThanOrEqualTo(screenBottom - systemBottomInset));
  });

  testWidgets('dismissal prevents the prompt from returning immediately', (
    tester,
  ) async {
    final storage = _eligibleStorage('customer-customer-1');
    final repository = _RecordingFeedbackRepository();
    var now = DateTime.utc(2026, 9, 3);
    await _pumpHost(
      tester,
      key: const ValueKey('first_session'),
      user: _customer,
      storage: storage,
      repository: repository,
      now: now,
    );

    await tester.tap(find.byKey(const ValueKey('experience_feedback_dismiss')));
    await tester.pumpAndSettle();
    expect(storage.states['customer-customer-1']?.lastDismissedAt, now);

    now = DateTime.utc(2026, 9, 4);
    await _pumpHost(
      tester,
      key: const ValueKey('next_session'),
      user: _customer,
      storage: storage,
      repository: repository,
      now: now,
    );

    expect(
      find.byKey(const ValueKey('experience_feedback_title')),
      findsNothing,
    );
    expect(repository.feedback, isEmpty);
  });

  testWidgets('a backend error keeps the sheet open and allows retry', (
    tester,
  ) async {
    final storage = _eligibleStorage('customer-customer-1');
    final repository = _RecordingFeedbackRepository()..shouldFail = true;
    await _pumpHost(
      tester,
      user: _customer,
      storage: storage,
      repository: repository,
      now: DateTime.utc(2026, 9, 3),
    );

    await tester.tap(find.byKey(const ValueKey('experience_feedback_star_3')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('experience_feedback_submit')));
    await tester.pumpAndSettle();

    expect(
      find.text('No pudimos enviar tu valoración. Intenta nuevamente.'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('experience_feedback_title')),
      findsOneWidget,
    );
    expect(storage.states['customer-customer-1']?.lastSubmittedAt, isNull);
    expect(repository.attempts, hasLength(1));

    repository.shouldFail = false;
    await tester.tap(find.byKey(const ValueKey('experience_feedback_submit')));
    await tester.pumpAndSettle();
    expect(repository.feedback.single.rating, 3);
    expect(repository.attempts, hasLength(2));
    expect(
      repository.attempts[1].idempotencyKey,
      repository.attempts[0].idempotencyKey,
    );
  });
}

Future<void> _pumpHost(
  WidgetTester tester, {
  Key? key,
  required AppUser user,
  required _MemoryPromptStorage storage,
  required _RecordingFeedbackRepository repository,
  required DateTime now,
  double systemBottomInset = 0,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        experienceFeedbackPromptStorageProvider.overrideWithValue(storage),
        experienceFeedbackRepositoryProvider.overrideWithValue(repository),
        experienceFeedbackClockProvider.overrideWithValue(() => now),
      ],
      child: MaterialApp(
        builder: (context, child) {
          final mediaQuery = MediaQuery.of(context);
          return MediaQuery(
            data: mediaQuery.copyWith(
              padding: mediaQuery.padding.copyWith(bottom: systemBottomInset),
              viewPadding: mediaQuery.viewPadding.copyWith(
                bottom: systemBottomInset,
              ),
            ),
            child: child!,
          );
        },
        home: ExperienceFeedbackPromptHost(
          key: key,
          user: user,
          child: const Scaffold(
            body: Center(child: Text('Contenido principal')),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

_MemoryPromptStorage _eligibleStorage(String scopeKey) {
  return _MemoryPromptStorage()
    ..states[scopeKey] = const ExperienceFeedbackPromptState(sessionCount: 2);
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
  final List<ExperienceFeedback> attempts = <ExperienceFeedback>[];
  bool shouldFail = false;

  @override
  Future<void> submit(ExperienceFeedback value) async {
    attempts.add(value);
    if (shouldFail) {
      throw const ExperienceFeedbackException(
        'No pudimos enviar tu valoración. Intenta nuevamente.',
      );
    }
    feedback.add(value);
  }
}
