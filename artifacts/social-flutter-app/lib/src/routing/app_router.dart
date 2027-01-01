import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/analytics_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../core/app_colors.dart';
import '../features/auth/data/auth_provider.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/auth/presentation/forgot_password_screen.dart';
import '../features/auth/presentation/splash_screen.dart';
import '../features/profile/presentation/profile_screen.dart' as profile;
import '../features/profile/presentation/follow_list_screen.dart';
import '../features/feed/presentation/feed_screen.dart' as feed;
import '../features/feed/presentation/create_post_screen.dart';
import '../features/search/presentation/explore_screen.dart' as search;
import '../features/notifications/presentation/notifications_screen.dart'
    as notifications;
import '../features/messaging/presentation/conversations_screen.dart';
import '../features/messaging/presentation/chat_screen.dart';
import '../features/messaging/presentation/chat_starter_screen.dart';
import '../features/feed/presentation/post_detail_screen.dart';
import '../features/feed/presentation/image_preview_screen.dart';
import '../features/admin/presentation/admin_dashboard_screen.dart';
import '../features/admin/presentation/admin_users_screen.dart';
import '../features/profile/presentation/edit_profile_screen.dart';
import '../features/profile/presentation/bookmarks_screen.dart';
import '../features/profile/presentation/account_verification_screen.dart';
import '../features/profile/presentation/profile_options_screen.dart';
import '../features/profile/presentation/settings_screen.dart';
import '../features/profile/presentation/about_screen.dart';
import '../features/auth/presentation/two_factor_setup_screen.dart';
import '../features/auth/domain/user.dart';

class RouterNotifier extends ChangeNotifier {
  final Ref _ref;

  RouterNotifier(this._ref) {
    _ref.listen(authStateProvider, (previous, next) {
      notifyListeners();
    });
  }

  String? redirect(BuildContext context, GoRouterState state) {
    final authState = _ref.read(authStateProvider);
    final token = authState.token;
    final isGuest = authState.isGuest;
    final loc = state.matchedLocation;

    if (loc == '/splash') return null;

    final isAuth =
        loc == '/login' || loc == '/register' || loc == '/forgot-password';

    if (token == null && !isGuest && !isAuth) return '/login';
    if (token != null && isAuth) return '/feed';

    if (isGuest) {
      final restricted = [
        '/messages',
        '/notifications',
        '/bookmarks',
        '/create-post',
        '/two-factor-setup',
        '/account-verification',
        '/admin',
        '/admin/users',
      ];
      if (restricted.any((path) => loc.startsWith(path)) ||
          (loc == '/profile' && state.pathParameters['userId'] == 'me')) {
        return '/login';
      }
    }

    return null;
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final notifier = RouterNotifier(ref);

  return GoRouter(
    observers: [AnalyticsService.observer],
    initialLocation: '/splash',
    refreshListenable: notifier,
    redirect: notifier.redirect,
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/messages/start',
        builder: (_, state) => ChatStarterScreen(user: state.extra as User),
      ),
      GoRoute(
        path: '/messages/:conversationId',
        builder: (_, state) {
          final cid = state.pathParameters['conversationId']!;
          final name = state.extra as String? ?? 'Chat';
          return ChatScreen(conversationId: cid, participantName: name);
        },
      ),
      GoRoute(
        path: '/create-post',
        builder: (_, _) => const CreatePostScreen(),
      ),
      GoRoute(
        path: '/post/:postId',
        builder: (_, state) =>
            PostDetailScreen(postId: state.pathParameters['postId']!),
      ),
      GoRoute(
        path: '/image-preview',
        builder: (_, state) =>
            ImagePreviewScreen(imageUrl: state.extra as String),
      ),
      GoRoute(path: '/admin', builder: (_, _) => const AdminDashboardScreen()),
      GoRoute(
        path: '/admin/users',
        builder: (_, _) => const AdminUsersScreen(),
      ),
      GoRoute(
        path: '/user/:userId',
        builder: (_, state) =>
            profile.ProfileScreen(userId: state.pathParameters['userId']!),
      ),
      GoRoute(
        path: '/user/:userId/follows',
        builder: (_, state) {
          final tabParam = state.uri.queryParameters['tab'];
          final initialTab = tabParam == 'followers' ? 1 : 0;
          return FollowListScreen(
            userId: state.pathParameters['userId']!,
            initialTab: initialTab,
          );
        },
      ),
      GoRoute(
        path: '/profile/edit',
        builder: (_, state) => EditProfileScreen(user: state.extra as User),
      ),
      GoRoute(
        path: '/profile/options',
        builder: (_, state) => ProfileOptionsScreen(user: state.extra as User),
      ),
      GoRoute(path: '/bookmarks', builder: (_, _) => const BookmarksScreen()),
      GoRoute(
        path: '/account-verification',
        builder: (_, _) => const AccountVerificationScreen(),
      ),
      GoRoute(
        path: '/two-factor-setup',
        builder: (_, _) => const TwoFactorSetupScreen(),
      ),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
      GoRoute(path: '/about', builder: (_, _) => const AboutScreen()),
      ShellRoute(
        builder: (context, state, child) =>
            _MainShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(path: '/feed', builder: (_, _) => const feed.FeedScreen()),
          GoRoute(
            path: '/explore',
            builder: (_, _) => const search.ExploreScreen(),
          ),
          GoRoute(
            path: '/messages',
            builder: (_, _) => const ConversationsScreen(),
          ),
          GoRoute(
            path: '/notifications',
            builder: (_, _) => const notifications.NotificationsScreen(),
          ),
          GoRoute(
            path: '/profile',
            builder: (_, _) => const profile.ProfileScreen(userId: 'me'),
          ),
        ],
      ),
    ],
  );
});

// ─── Main Shell ──────────────────────────────────────────────────────────────

class _MainShell extends ConsumerWidget {
  final String location;
  final Widget child;

  const _MainShell({required this.location, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isGuest = ref.watch(authStateProvider).isGuest;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _ParallaxaAppBar(isGuest: isGuest, unreadCount: 0),
      drawer: _AppDrawer(location: location, isGuest: isGuest),
      body: child,
    );
  }
}

// ─── App Bar ─────────────────────────────────────────────────────────────────

class _ParallaxaAppBar extends StatelessWidget implements PreferredSizeWidget {
  final bool isGuest;
  final int unreadCount;

  const _ParallaxaAppBar({required this.isGuest, required this.unreadCount});

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: AppColors.background,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleSpacing: 0,
      leading: Builder(
        builder: (context) => IconButton(
          icon: const Icon(Symbols.menu_rounded,
            color: AppColors.textPrimary,
            size: 22,
          ),
          onPressed: () => Scaffold.of(context).openDrawer(),
        ),
      ),
      title: SvgPicture.asset(
        'assets/images/text-logo-dark.svg',
        height: 24,
        width: 136,
        fit: BoxFit.contain,
        colorFilter: const ColorFilter.mode(Colors.black, BlendMode.srcIn),
      ),
      actions: isGuest
          ? [
              TextButton(
                onPressed: () => context.go('/login'),
                child: const Text(
                  'Sign in',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ]
          : [
              IconButton(
                icon: const Icon(Symbols.search_rounded,
                  color: AppColors.textPrimary,
                  size: 22,
                ),
                onPressed: () => context.go('/explore'),
              ),
              IconButton(
                icon: Badge(
                  isLabelVisible: unreadCount > 0,
                  label: Text('$unreadCount'),
                  child: const Icon(Symbols.notifications_rounded,
                    color: AppColors.textPrimary,
                    size: 22,
                  ),
                ),
                onPressed: () => context.go('/notifications'),
              ),
              const SizedBox(width: 4),
            ],
    );
  }
}

// ─── Drawer ───────────────────────────────────────────────────────────────────

class _AppDrawer extends StatelessWidget {
  final String location;
  final bool isGuest;

  const _AppDrawer({required this.location, required this.isGuest});

  void _navigate(BuildContext context, String route, {bool push = false}) {
    Navigator.of(context).pop();
    if (push) {
      context.push(route);
    } else {
      context.go(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: AppColors.background,
      width: 300,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: SvgPicture.asset(
                'assets/images/text-logo-dark.svg',
                height: 26,
                width: 148,
                fit: BoxFit.contain,
                colorFilter: const ColorFilter.mode(
                  Colors.black,
                  BlendMode.srcIn,
                ),
              ),
            ),
            const Divider(color: AppColors.border, height: 1),

            // Scrollable menu items
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                children: [
                  _DrawerItem(
                    icon: Symbols.home_rounded,
                    label: 'Home',
                    isActive: location == '/feed',
                    onTap: () => _navigate(context, '/feed'),
                  ),
                  _DrawerItem(
                    icon: Symbols.search_rounded,
                    label: 'Explore',
                    isActive: location == '/explore',
                    onTap: () => _navigate(context, '/explore'),
                  ),
                  _DrawerItem(
                    icon: Symbols.notifications_rounded,
                    label: 'Notifications',
                    isActive: location == '/notifications',
                    onTap: () => _navigate(context, '/notifications'),
                  ),
                  _DrawerItem(
                    icon: Symbols.chat_bubble_rounded,
                    label: 'Messages',
                    isActive: location == '/messages',
                    onTap: () => _navigate(context, '/messages'),
                  ),
                  _DrawerItem(
                    icon: Symbols.person_rounded,
                    label: 'Profile',
                    isActive: location == '/profile',
                    onTap: () => _navigate(context, '/profile'),
                  ),
                  const Divider(color: AppColors.border, height: 24),
                  _DrawerItem(
                    icon: Symbols.bookmark_rounded,
                    label: 'Bookmarks',
                    isActive: location == '/bookmarks',
                    onTap: () => _navigate(context, '/bookmarks', push: true),
                  ),
                  _DrawerItem(
                    icon: Symbols.settings_rounded,
                    label: 'Settings',
                    isActive: location == '/settings',
                    onTap: () => _navigate(context, '/settings', push: true),
                  ),
                  _DrawerItem(
                    icon: Symbols.info_rounded,
                    label: 'About',
                    isActive: location == '/about',
                    onTap: () => _navigate(context, '/about', push: true),
                  ),
                ],
              ),
            ),

            // Fixed footer: divider + Post button
            const Divider(color: AppColors.border, height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _navigate(
                    context,
                    isGuest ? '/login' : '/create-post',
                    push: true,
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    elevation: 0,
                  ),
                  child: Text(
                    isGuest ? 'Sign in to post' : 'Post',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  final dynamic icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: isActive
              ? AppColors.textPrimary.withValues(alpha: 0.06)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          children: [
            Icon(icon, size: 26, color: AppColors.textPrimary),
            const SizedBox(width: 20),
            Text(
              label,
              style: TextStyle(
                fontSize: 20,
                fontWeight: isActive ? FontWeight.w800 : FontWeight.w500,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
