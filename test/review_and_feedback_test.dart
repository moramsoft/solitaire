import 'package:cleardeck_solitaire/engine/engine.dart';
import 'package:cleardeck_solitaire/services/analytics_service.dart';
import 'package:cleardeck_solitaire/services/audio_service.dart';
import 'package:cleardeck_solitaire/services/monetization_service.dart';
import 'package:cleardeck_solitaire/services/persistence_service.dart';
import 'package:cleardeck_solitaire/services/review_service.dart';
import 'package:cleardeck_solitaire/state/game_controller.dart';
import 'package:cleardeck_solitaire/state/settings_controller.dart';
import 'package:cleardeck_solitaire/state/stats_controller.dart';
import 'package:cleardeck_solitaire/ui/strings.dart';
import 'package:cleardeck_solitaire/ui/widgets/settings_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _RecordingReviewService implements ReviewService {
  int reviewCalls = 0;
  final List<({String email, String subject, String body})> emailCalls =
      <({String email, String subject, String body})>[];
  bool openEmailResult = false;

  @override
  Future<bool> requestInAppReview() async {
    reviewCalls++;
    return true;
  }

  @override
  Future<bool> openFeedbackEmail({
    required String email,
    required String subject,
    required String body,
  }) async {
    emailCalls.add((email: email, subject: subject, body: body));
    return openEmailResult;
  }
}

BoardSnapshot _oneMoveFromWinBoard() {
  List<PlayingCard> fullSuit(Suit suit, {int upTo = 13}) =>
      List<PlayingCard>.generate(
        upTo,
        (i) => PlayingCard(suit: suit, rank: i + 1, isFaceUp: true),
      );

  return BoardSnapshot(
    stock: const <PlayingCard>[],
    waste: const <PlayingCard>[],
    foundations: <List<PlayingCard>>[
      fullSuit(Suit.spades, upTo: 13),
      fullSuit(Suit.diamonds, upTo: 13),
      fullSuit(Suit.clubs, upTo: 13),
      fullSuit(Suit.hearts, upTo: 12),
    ],
    tableau: <List<PlayingCard>>[
      const <PlayingCard>[],
      const <PlayingCard>[],
      const <PlayingCard>[],
      const <PlayingCard>[
        PlayingCard(suit: Suit.hearts, rank: 13, isFaceUp: true),
      ],
      const <PlayingCard>[],
      const <PlayingCard>[],
      const <PlayingCard>[],
    ],
  );
}

void main() {
  group('ReviewPromptPolicy & settings persistence', () {
    test('enforces win milestones, 60-day cooldown, and 3-prompt lifetime cap', () {
      final now = DateTime.utc(2026, 11, 30, 12, 0);

      // Wins 1 & 2 (regular): wait until 3rd win
      expect(
        ReviewPromptPolicy.shouldRequestReview(
          gamesWon: 1,
          currentStreak: 1,
          isDaily: false,
          reviewPromptCount: 0,
          lastReviewPromptEpochMs: null,
          now: now,
        ),
        isFalse,
      );
      expect(
        ReviewPromptPolicy.shouldRequestReview(
          gamesWon: 2,
          currentStreak: 2,
          isDaily: false,
          reviewPromptCount: 0,
          lastReviewPromptEpochMs: null,
          now: now,
        ),
        isFalse,
      );

      // Daily win at gamesWon == 2 OR 3rd win overall -> eligible
      expect(
        ReviewPromptPolicy.shouldRequestReview(
          gamesWon: 2,
          currentStreak: 2,
          isDaily: true,
          reviewPromptCount: 0,
          lastReviewPromptEpochMs: null,
          now: now,
        ),
        isTrue,
      );
      expect(
        ReviewPromptPolicy.shouldRequestReview(
          gamesWon: 3,
          currentStreak: 1,
          isDaily: false,
          reviewPromptCount: 0,
          lastReviewPromptEpochMs: null,
          now: now,
        ),
        isTrue,
      );

      // Cooldown: 59 days ago -> blocked
      final fiftyNineDaysAgo =
          now.subtract(const Duration(days: 59)).millisecondsSinceEpoch;
      expect(
        ReviewPromptPolicy.shouldRequestReview(
          gamesWon: 10,
          currentStreak: 5,
          isDaily: true,
          reviewPromptCount: 1,
          lastReviewPromptEpochMs: fiftyNineDaysAgo,
          now: now,
        ),
        isFalse,
      );

      // Cooldown expired (60 days) + streak/daily -> allowed
      final sixtyDaysAgo =
          now.subtract(const Duration(days: 60)).millisecondsSinceEpoch;
      expect(
        ReviewPromptPolicy.shouldRequestReview(
          gamesWon: 10,
          currentStreak: 3,
          isDaily: false,
          reviewPromptCount: 1,
          lastReviewPromptEpochMs: sixtyDaysAgo,
          now: now,
        ),
        isTrue,
      );

      // Lifetime cap reached (3) -> never again
      final yearAgo =
          now.subtract(const Duration(days: 365)).millisecondsSinceEpoch;
      expect(
        ReviewPromptPolicy.shouldRequestReview(
          gamesWon: 50,
          currentStreak: 10,
          isDaily: true,
          reviewPromptCount: 3,
          lastReviewPromptEpochMs: yearAgo,
          now: now,
        ),
        isFalse,
      );
    });

    test('AppSettings serializes and restores review prompt throttle fields', () {
      const original = AppSettings(
        reviewPromptCount: 2,
        lastReviewPromptEpochMs: 1796000000000,
      );
      final restored = AppSettings.fromJson(original.toJson());
      expect(restored.reviewPromptCount, 2);
      expect(restored.lastReviewPromptEpochMs, 1796000000000);
    });
  });

  group('GameController peak-moment review trigger', () {
    test('requests in-app review once on 3rd win and throttles subsequent win', () async {
      final fixedNow = DateTime.utc(2026, 11, 30, 12, 0);
      final persistence = InMemoryPersistenceService();
      await persistence.saveStatsJson(<String, dynamic>{
        'gamesPlayed': 2,
        'gamesWon': 2,
        'currentStreak': 2,
        'bestStreak': 2,
      });

      final board = _oneMoveFromWinBoard();
      await persistence.saveActiveGame(
        GameState(
          board: board,
          drawMode: DrawMode.draw1,
          dealType: DealType.winnable,
          dealSeed: 1,
          undoHistory: <BoardSnapshot>[board],
        ),
      );

      final audio = LightweightAudioService();
      final settings = SettingsController(persistence: persistence, audio: audio);
      await settings.initialize();
      final stats = StatsController(persistence: persistence);
      await stats.initialize();
      final review = _RecordingReviewService();

      final controller = GameController(
        persistence: persistence,
        settings: settings,
        stats: stats,
        audio: audio,
        analytics: DebugAnalyticsService(),
        monetization: const BetaFreeMonetizationService(),
        review: review,
        reviewPromptDelay: Duration.zero,
        clock: () => fixedNow,
      );
      await controller.initialize();

      // 3rd win -> triggers review prompt once
      final won3 = await controller.performMove(
        const SolitaireMove(
          kind: MoveKind.tableauToFoundation,
          fromPileIndex: 3,
          toPileIndex: 3,
        ),
      );
      expect(won3, isTrue);
      expect(review.reviewCalls, 1);
      expect(settings.settings.reviewPromptCount, 1);
      expect(
        settings.settings.lastReviewPromptEpochMs,
        fixedNow.millisecondsSinceEpoch,
      );

      // 4th win immediately after -> within 60-day cooldown -> does not prompt
      await persistence.saveActiveGame(
        GameState(
          board: board,
          drawMode: DrawMode.draw1,
          dealType: DealType.winnable,
          dealSeed: 2,
          undoHistory: <BoardSnapshot>[board],
        ),
      );
      await controller.initialize();
      await controller.performMove(
        const SolitaireMove(
          kind: MoveKind.tableauToFoundation,
          fromPileIndex: 3,
          toPileIndex: 3,
        ),
      );
      expect(review.reviewCalls, 1);

      controller.dispose();
      settings.dispose();
      stats.dispose();
    });
  });

  group('SettingsSheet Send Feedback dialog', () {
    for (final size in const <Size>[Size(390, 844), Size(360, 780)]) {
      testWidgets('opens cleanly and falls back to clipboard on $size', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final persistence = InMemoryPersistenceService();
        final audio = LightweightAudioService();
        final settings =
            SettingsController(persistence: persistence, audio: audio);
        await settings.initialize();
        addTearDown(settings.dispose);

        final stats = StatsController(persistence: persistence);
        await stats.initialize();
        addTearDown(stats.dispose);

        final review = _RecordingReviewService();
        final game = GameController(
          persistence: persistence,
          settings: settings,
          stats: stats,
          audio: audio,
          analytics: DebugAnalyticsService(),
          monetization: const BetaFreeMonetizationService(),
          review: review,
          reviewPromptDelay: Duration.zero,
        );
        await game.initialize();
        addTearDown(game.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SettingsSheet(
                settingsController: settings,
                gameController: game,
                onOpenDaily: () {},
                onOpenStats: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final feedbackButton =
            find.byKey(const Key('settings_send_feedback_button'));
        await tester.scrollUntilVisible(
          feedbackButton,
          220,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        await tester.tap(feedbackButton);
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(AppStrings.feedbackTitle),
          ),
          findsOneWidget,
        );
        expect(find.text(AppStrings.supportEmail), findsOneWidget);

        await tester.tap(find.byKey(const Key('feedback_email_button')));
        await tester.pumpAndSettle();

        expect(review.emailCalls.length, 1);
        expect(review.emailCalls.single.email, AppStrings.supportEmail);
        expect(
          find.textContaining('copied ${AppStrings.supportEmail} to clipboard'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('feedback_copy_email_button')));
        await tester.pumpAndSettle();
        expect(find.text('Copied ${AppStrings.supportEmail}'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
