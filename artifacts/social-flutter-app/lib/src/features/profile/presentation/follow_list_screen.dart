import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../../../core/app_colors.dart';
import '../../../core/localization_provider.dart';
import '../../auth/domain/user.dart';
import '../data/profile_repository.dart';
import 'widgets/user_avatar.dart';

class FollowListScreen extends ConsumerStatefulWidget {
  final String userId;
  final int initialTab; // 0 = Following, 1 = Followers

  const FollowListScreen({
    super.key,
    required this.userId,
    this.initialTab = 0,
  });

  @override
  ConsumerState<FollowListScreen> createState() => _FollowListScreenState();
}

class _FollowListScreenState extends ConsumerState<FollowListScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = ref.watch(l10nProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.get('connections')),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: l10n.get('following')),
            Tab(text: l10n.get('followers')),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _FollowUserList(
            userId: widget.userId,
            isFollowingTab: true,
          ),
          _FollowUserList(
            userId: widget.userId,
            isFollowingTab: false,
          ),
        ],
      ),
    );
  }
}

class _FollowUserList extends ConsumerStatefulWidget {
  final String userId;
  final bool isFollowingTab;

  const _FollowUserList({
    required this.userId,
    required this.isFollowingTab,
  });

  @override
  ConsumerState<_FollowUserList> createState() => _FollowUserListState();
}

class _FollowUserListState extends ConsumerState<_FollowUserList> {
  late Future<List<User>> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<List<User>> _fetch() {
    final repo = ref.read(profileRepositoryProvider);
    return widget.isFollowingTab
        ? repo.getFollowing(widget.userId)
        : repo.getFollowers(widget.userId);
  }

  Future<void> _refresh() async {
    setState(() {
      _future = _fetch();
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = ref.watch(l10nProvider);

    return RefreshIndicator(
      onRefresh: _refresh,
      child: FutureBuilder<List<User>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ListView(
              children: [
                const SizedBox(height: 80),
                Center(
                  child: Column(
                    children: [
                      Text(
                        'Could not load list',
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _refresh,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }

          final users = snapshot.data ?? [];
          if (users.isEmpty) {
            return ListView(
              children: [
                const SizedBox(height: 80),
                Center(
                  child: Text(
                    widget.isFollowingTab
                        ? 'Not following anyone yet'
                        : 'No followers yet',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.mutedForeground,
                    ),
                  ),
                ),
              ],
            );
          }

          return ListView.separated(
            itemCount: users.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final user = users[index];
              return ListTile(
                leading: UserAvatar(
                  uri: user.avatarUrl,
                  size: 44,
                  hasStory: user.hasStory,
                  hasUnviewedStory: user.hasUnviewedStory,
                ),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        user.displayName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (user.isVerified) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Symbols.verified_rounded,
                        size: 16,
                        color: AppColors.primary,
                      ),
                    ],
                  ],
                ),
                subtitle: Text(
                  '@${user.username}',
                  style: const TextStyle(color: AppColors.mutedForeground),
                ),
                onTap: () => context.push('/user/${user.id}'),
              );
            },
          );
        },
      ),
    );
  }
}
