import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/login_screen.dart';
import '../features/auth/onboarding_screen.dart';
import '../features/auth/register_screen.dart';
import '../features/chat/chat_screen.dart';
import '../features/chat/conversations_screen.dart';
import '../features/cases/cases_screen.dart';
import '../features/cases/create_case_screen.dart';
import '../features/donations/donations_screen.dart';
import '../features/home/home_shell.dart';
import '../features/moderation/moderation_screen.dart';
import '../features/profile/account_screen.dart';
import '../features/profile/blocked_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/requests/requests_screen.dart';
import '../features/search/search_screen.dart';
import 'api_client.dart';

final sessionProvider = FutureProvider<bool>((ref) => ref.watch(apiClientProvider).hasSession);

final routerProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(sessionProvider);
  return GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      final loggedIn = session.value ?? false;
      final onAuth = state.matchedLocation == '/login' || state.matchedLocation == '/register';
      if (session.isLoading) return null;
      if (!loggedIn && !onAuth) return '/onboarding';
      if (loggedIn && (onAuth || state.matchedLocation == '/onboarding')) return '/cases';
      return null;
    },
    routes: [
      GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, __) => const RegisterScreen()),
      ShellRoute(
        builder: (_, __, child) => HomeShell(child: child),
        routes: [
          GoRoute(path: '/', redirect: (_, __) => '/cases'),
          GoRoute(path: '/cases', builder: (_, __) => const CasesScreen()),
          GoRoute(path: '/cases/new', builder: (_, __) => const CreateCaseScreen()),
          GoRoute(path: '/search', builder: (_, __) => const SearchScreen()),
          GoRoute(path: '/requests', builder: (_, __) => const RequestsScreen()),
          GoRoute(path: '/chat', builder: (_, __) => const ConversationsScreen()),
          GoRoute(path: '/chat/:id', builder: (_, state) => ChatScreen(conversationId: state.pathParameters['id']!)),
          GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
          GoRoute(path: '/profile/donations', builder: (_, __) => const DonationsScreen()),
          GoRoute(path: '/profile/blocked', builder: (_, __) => const BlockedScreen()),
          GoRoute(path: '/profile/account', builder: (_, __) => const AccountScreen()),
          GoRoute(path: '/moderation', builder: (_, __) => const ModerationScreen()),
        ],
      ),
    ],
  );
});
