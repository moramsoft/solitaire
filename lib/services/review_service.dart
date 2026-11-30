import 'package:in_app_review/in_app_review.dart';
import 'package:url_launcher/url_launcher.dart';

/// Pure eligibility and cooldown policy for requesting an OS in-app review
/// strictly after joyful celebratory moments.
class ReviewPromptPolicy {
  const ReviewPromptPolicy._();

  static const int maxPromptCount = 3;
  static const Duration minCooldown = Duration(days: 60);

  static bool shouldRequestReview({
    required int gamesWon,
    required int currentStreak,
    required bool isDaily,
    required int reviewPromptCount,
    required int? lastReviewPromptEpochMs,
    required DateTime now,
  }) {
    if (reviewPromptCount >= maxPromptCount) {
      return false;
    }
    if (lastReviewPromptEpochMs != null) {
      final lastPrompt =
          DateTime.fromMillisecondsSinceEpoch(lastReviewPromptEpochMs);
      if (now.difference(lastPrompt) < minCooldown) {
        return false;
      }
    }
    if (reviewPromptCount == 0) {
      return gamesWon >= 3 || currentStreak >= 3 || (isDaily && gamesWon >= 2);
    }
    return currentStreak >= 3 || isDaily;
  }
}

/// Abstract service boundary for native store reviews and email feedback,
/// allowing deterministic overrides in unit and widget tests.
abstract class ReviewService {
  Future<bool> requestInAppReview();

  Future<bool> openFeedbackEmail({
    required String email,
    required String subject,
    required String body,
  });
}

/// Production implementation backed by `in_app_review` and `url_launcher`.
class StoreReviewService implements ReviewService {
  const StoreReviewService();

  @override
  Future<bool> requestInAppReview() async {
    try {
      final inAppReview = InAppReview.instance;
      if (await inAppReview.isAvailable()) {
        await inAppReview.requestReview();
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openFeedbackEmail({
    required String email,
    required String subject,
    required String body,
  }) async {
    try {
      final uri = Uri(
        scheme: 'mailto',
        path: email,
        query:
            'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}',
      );
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}

/// Safe no-op implementation used in headless tests.
class NoopReviewService implements ReviewService {
  const NoopReviewService();

  @override
  Future<bool> requestInAppReview() async => false;

  @override
  Future<bool> openFeedbackEmail({
    required String email,
    required String subject,
    required String body,
  }) async =>
      false;
}
