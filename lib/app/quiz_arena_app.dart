// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'auth_gate.dart';
import 'startup_splash.dart';
import '../core/theme/app_theme.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/menu/presentation/menu_screen.dart';
import '../features/help/presentation/faq_screen.dart';
import '../features/about/presentation/about_screen.dart';
import '../features/profile/presentation/discipline_screen.dart';
import '../features/profile/presentation/public_player_profile_screen.dart';
import '../features/social/presentation/social_screen.dart';
import '../features/social/presentation/clans_screen.dart';
import '../features/social/presentation/clan_chat_screen.dart';
import '../features/social/presentation/clan_async_challenge_screen.dart';
import '../features/social/presentation/clan_championship_screen.dart';
import '../features/social/presentation/clan_hall_of_fame_screen.dart';
import '../features/chat/presentation/chat_list_screen.dart';
import '../features/chat/presentation/chat_screen.dart';
import '../features/notifications/presentation/notifications_screen.dart';
import '../features/notifications/presentation/notification_overlay_host.dart';
import '../features/notifications/presentation/notification_settings_screen.dart';
import '../features/matches/presentation/match_invitations_screen.dart';
import '../features/matches/presentation/match_screen.dart';
import '../features/matches/presentation/game_history_screen.dart';
import '../features/matches/presentation/quick_matchmaking_screen.dart';
import '../features/matches/presentation/battle_mode_screen.dart';
import '../features/matches/presentation/async_challenges_screen.dart';
import '../features/league/presentation/season_league_screen.dart';
import '../features/league/presentation/season_champions_screen.dart';
import '../features/league/presentation/competitive_events_screen.dart';
import '../features/league/presentation/tournaments_screen.dart';
import '../features/missions/presentation/missions_screen.dart';
import '../features/progression/presentation/progression_screen.dart';
import '../features/admin/presentation/question_admin_screen.dart';
import '../features/admin/presentation/match_integrity_screen.dart';
import '../features/admin/presentation/clan_moderation_screen.dart';
import '../features/practice/presentation/free_practice_screen.dart';
import '../features/store/presentation/store_screen.dart';
import '../features/store/presentation/game_item_shop_screen.dart';
import '../features/auth/presentation/reset_password_screen.dart';

class QuizArenaApp extends StatelessWidget {
  const QuizArenaApp({super.key});

  static final _router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const AuthGate(),
      ),
      GoRoute(
        path: '/admin/questions',
        builder: (context, state) => const QuestionAdminScreen(),
      ),
      GoRoute(
        path: '/admin/clan-moderation',
        builder: (context, state) => const ClanModerationScreen(),
      ),
      GoRoute(
        path: '/admin/match-integrity',
        builder: (context, state) => const MatchIntegrityScreen(),
      ),
      GoRoute(
        path: '/discipline',
        builder: (context, state) => const DisciplineScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (context, state) => const ResetPasswordScreen(),
      ),
      GoRoute(
        path: '/store',
        builder: (context, state) => const StoreScreen(),
      ),
      GoRoute(
        path: '/legendary-vault',
        builder: (context, state) => const GameItemShopScreen(),
      ),
      GoRoute(
        path: '/store/product/:productId',
        builder: (context, state) => StoreProductScreen(productId: state.pathParameters['productId']!),
      ),
      GoRoute(
        path: '/menu',
        builder: (context, state) => const MenuScreen(),
      ),
      GoRoute(
        path: '/faq',
        builder: (context, state) => const FaqScreen(),
      ),
      GoRoute(
        path: '/about',
        builder: (context, state) => const AboutScreen(),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/social',
        builder: (context, state) => const SocialScreen(),
      ),
      GoRoute(
        path: '/clans',
        builder: (context, state) => const ClansScreen(),
      ),
      GoRoute(
        path: '/clan-chat/:clanId',
        builder: (context, state) => ClanChatScreen(
          clanId: state.pathParameters['clanId']!,
          clanName: state.uri.queryParameters['name'] ?? 'گفت‌وگوی کلن',
          clanTag: state.uri.queryParameters['tag'] ?? '',
        ),
      ),
      GoRoute(
        path: '/clan-async-challenge/:challengeId',
        builder: (context, state) => ClanAsyncChallengeScreen(
          challengeId: state.pathParameters['challengeId']!,
        ),
      ),
      GoRoute(
        path: '/clan-championship',
        builder: (context, state) => const ClanChampionshipScreen(),
      ),
      GoRoute(
        path: '/clan-hall-of-fame',
        builder: (context, state) => const ClanHallOfFameScreen(),
      ),
      GoRoute(
        path: '/free-practice',
        builder: (context, state) => const FreePracticeScreen(),
      ),
      GoRoute(
        path: '/season-league',
        builder: (context, state) => const SeasonLeagueScreen(),
      ),
      GoRoute(
        path: '/season-champions',
        builder: (context, state) => const SeasonChampionsScreen(),
      ),
      GoRoute(
        path: '/competitive-events',
        builder: (context, state) => const CompetitiveEventsScreen(),
      ),
      GoRoute(
        path: '/tournaments',
        builder: (context, state) => const TournamentsScreen(),
      ),
      GoRoute(
        path: '/missions',
        builder: (context, state) => const MissionsScreen(),
      ),
      GoRoute(
        path: '/progression',
        builder: (context, state) => const ProgressionScreen(),
      ),
      GoRoute(
        path: '/async-challenges',
        builder: (context, state) => const AsyncChallengesScreen(),
      ),
      GoRoute(
        path: '/async-challenge/:challengeId',
        builder: (context, state) => AsyncChallengePlayScreen(
          challengeId: state.pathParameters['challengeId']!,
        ),
      ),
      GoRoute(
        path: '/battle',
        builder: (context, state) => const BattleModeScreen(),
      ),
      GoRoute(
        path: '/quick-matchmaking',
        builder: (context, state) => const QuickMatchmakingScreen(),
      ),
      GoRoute(
        path: '/game-history',
        builder: (context, state) => const GameHistoryScreen(),
      ),
      GoRoute(
        path: '/match/:matchId',
        builder: (context, state) => MatchScreen(
          matchId: state.pathParameters['matchId']!,
        ),
      ),
      GoRoute(
        path: '/match-invitations',
        builder: (context, state) => const MatchInvitationsScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/notification-settings',
        builder: (context, state) => const NotificationSettingsScreen(),
      ),
      GoRoute(
        path: '/chats',
        builder: (context, state) => const ChatListScreen(),
      ),
      GoRoute(
        path: '/chat/:conversationId',
        builder: (context, state) => ChatScreen(
          conversationId: state.pathParameters['conversationId']!,
        ),
      ),
      GoRoute(
        path: '/player/:userId',
        builder: (context, state) => PublicPlayerProfileScreen(
          userId: state.pathParameters['userId']!,
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Quiz Arena',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      routerConfig: _router,
      builder: (context, child) => StartupSplash(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: NotificationOverlayHost(child: child ?? const SizedBox.shrink()),
        ),
      ),
    );
  }
}
