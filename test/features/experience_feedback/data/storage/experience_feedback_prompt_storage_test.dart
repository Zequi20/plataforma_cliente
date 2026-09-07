import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/experience_feedback/data/storage/experience_feedback_prompt_storage.dart';
import 'package:y4pido_app/features/experience_feedback/domain/entities/experience_feedback_prompt_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  test('persists prompt frequency across storage instances', () async {
    final beforeRestart = SecureExperienceFeedbackPromptStorage();
    final expected = ExperienceFeedbackPromptState(
      sessionCount: 3,
      lastPromptedAt: DateTime.utc(2026, 9, 1, 10),
      lastSubmittedAt: DateTime.utc(2026, 8, 1, 11),
      lastDismissedAt: DateTime.utc(2026, 7, 1, 12),
    );

    await beforeRestart.write('customer-42', expected);
    final afterRestart = SecureExperienceFeedbackPromptStorage();
    final restored = await afterRestart.read('customer-42');

    expect(restored.sessionCount, expected.sessionCount);
    expect(restored.lastPromptedAt, expected.lastPromptedAt);
    expect(restored.lastSubmittedAt, expected.lastSubmittedAt);
    expect(restored.lastDismissedAt, expected.lastDismissedAt);
  });
}
