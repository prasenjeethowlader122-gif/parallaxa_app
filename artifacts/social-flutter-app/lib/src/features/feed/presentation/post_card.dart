import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:any_link_preview/any_link_preview.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/post_repository.dart';
import '../domain/post.dart';
import '../../auth/data/auth_provider.dart';
import '../../../core/app_colors.dart';
import '../../../core/analytics_service.dart';
import '../../../core/localization_provider.dart';
import '../../profile/presentation/widgets/user_avatar.dart';

const double _avatarSize = 40;
const double _avatarGap = 12;
const double _horizontalPadding = 16;

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _formatTime(DateTime dt) {
  final diff = DateTime.now().difference(dt);
  if (diff.inSeconds < 60) return '${diff.inSeconds.clamp(1, 59)}s';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  final month = _months[dt.month - 1];
  if (DateTime.now().year == dt.year) return '$month ${dt.day}';
  return '$month ${dt.day}, ${dt.year}';
}

String _compact(int n) {
  String trim(double v) {
    final s = v.toStringAsFixed(1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  if (n < 1000) return '$n';
  if (n < 1000000) return '${trim(n / 1000)}K';
  return '${trim(n / 1000000)}M';
}

class PostCard extends ConsumerStatefulWidget {
  final Post post;
  final VoidCallback? onTap;

  const PostCard({super.key, required this.post, this.onTap});

  @override
  ConsumerState<PostCard> createState() => _PostCardState();
}

class _PostCardState extends ConsumerState<PostCard> {
  late bool _isLiked;
  late int _likesCount;
  late bool _isReposted;
  late int _repostCount;
  late bool _isSaved;
  bool _likeBusy = false;
  bool _repostBusy = false;

  /// The post that actions (like, repost, reply) apply to.
  /// - Quote repost: the reposter's own post (it has a caption).
  /// - Plain repost: the original post.
  /// - Normal post: the post itself.
  Post get _main {
    final p = widget.post;
    final isQuote = p.repostOf != null && (p.content?.isNotEmpty ?? false);
    return isQuote ? p : (p.repostOf ?? p);
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant PostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post != widget.post) _sync();
  }

  void _sync() {
    final m = _main;
    _isLiked = m.isLiked;
    _likesCount = m.likesCount;
    _isReposted = m.isReposted;
    _repostCount = m.repostsCount;
    _isSaved = m.isSaved;
  }

  bool _requireSignIn(String message) {
    if (ref.read(authStateProvider).isGuest) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
      return false;
    }
    return true;
  }

  // ── Actions ─────────────────────────────────────────────

  Future<void> _toggleLike() async {
    if (!_requireSignIn('Please sign in to like posts.') || _likeBusy) return;

    final wasLiked = _isLiked;
    setState(() {
      _likeBusy = true;
      _isLiked = !wasLiked;
      _likesCount += _isLiked ? 1 : -1;
    });

    try {
      final repo = ref.read(postRepositoryProvider);
      if (_isLiked) {
        await repo.likePost(_main.id);
      } else {
        await repo.unlikePost(_main.id);
      }
      AnalyticsService.logPostLike(_main.id, liked: _isLiked);
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLiked = wasLiked;
          _likesCount += wasLiked ? 1 : -1;
        });
      }
    } finally {
      if (mounted) setState(() => _likeBusy = false);
    }
  }

  void _toggleSave() {
    if (!_requireSignIn('Please sign in to bookmark posts.')) return;
    // Optimistic only, matching the original. Persist via your repository here.
    setState(() => _isSaved = !_isSaved);
    AnalyticsService.logPostSave(_main.id, saved: _isSaved);
  }

  Future<void> _onRepostTap() async {
    if (!_requireSignIn('Please sign in to repost posts.') || _repostBusy) {
      return;
    }

    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                Symbols.repeat_rounded,
                color: _isReposted ? AppColors.repost : null,
              ),
              title: Text(_isReposted ? 'Undo repost' : 'Repost'),
              onTap: () => Navigator.pop(ctx, 'repost'),
            ),
            if (!_isReposted)
              ListTile(
                leading: const Icon(Symbols.edit_square_rounded),
                title: const Text('Quote'),
                onTap: () => Navigator.pop(ctx, 'quote'),
              ),
          ],
        ),
      ),
    );

    if (!mounted || choice == null) return;
    if (choice == 'repost') {
      await _updateRepost();
    } else if (choice == 'quote') {
      final caption = await _showQuoteSheet();
      if (!mounted || caption == null || caption.isEmpty) return;
      await _updateRepost(caption: caption);
    }
  }

  Future<String?> _showQuoteSheet() {
    final controller = TextEditingController();
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                minLines: 2,
                maxLines: 6,
                decoration: InputDecoration(
                  hintText: 'Add a comment',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: () =>
                      Navigator.pop(ctx, controller.text.trim()),
                  child: const Text('Quote'),
                ),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(controller.dispose);
  }

  /// Reposts, quotes, or undoes a repost, with optimistic UI and rollback.
  Future<void> _updateRepost({String? caption}) async {
    if (_repostBusy || (_isReposted && caption != null)) return;

    final wasReposted = _isReposted;
    final wasCount = _repostCount;
    // A quote always leaves the post reposted; a plain tap toggles.
    final next = caption != null || !wasReposted;
    final delta = (next ? 1 : 0) - (wasReposted ? 1 : 0);

    setState(() {
      _repostBusy = true;
      _isReposted = next;
      _repostCount = wasCount + delta;
    });

    try {
      final repo = ref.read(postRepositoryProvider);
      if (next) {
        await repo.repostPost(_main.id, content: caption);
      } else {
        await repo.unrepostPost(_main.id); // assumed method, rename to match
      }
      AnalyticsService.logPostRepost(
        _main.id,
        reposted: next,
        isQuote: caption != null && caption.isNotEmpty,
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _isReposted = wasReposted;
          _repostCount = wasCount;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update repost. Please try again.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _repostBusy = false);
    }
  }

  void _handleToken(String token) {
    AnalyticsService.logTokenTap(token);
    if (token.startsWith('#') || token.startsWith('@')) {
      context.push('/search?q=${Uri.encodeQueryComponent(token)}');
    } else {
      launchUrl(Uri.parse(token), mode: LaunchMode.externalApplication);
    }
  }

  String? _extractUrl(String text) {
    final match =
        RegExp(r'https?://[^\s]+', caseSensitive: false).firstMatch(text);
    return match?.group(0);
  }

  // ── Build ───────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = ref.watch(l10nProvider);
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    final post = widget.post;
    final isRepost = post.repostOf != null;
    final hasQuote = isRepost && (post.content?.isNotEmpty ?? false);
    final original = post.repostOf ?? post;
    final main = _main;

    return Material(
      color: theme.scaffoldBackgroundColor,
      child: InkWell(
        onTap: widget.onTap ?? () => context.push('/post/${main.id}'),
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            _horizontalPadding, 12, _horizontalPadding, 4,
          ),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: theme.dividerColor, width: 0.5),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isRepost && !hasQuote)
                _RepostHeader(
                  label: '${post.author.displayName} ${l10n.get('reposted')}',
                  color: muted,
                ),

              // Header: avatar + name / @username · time / more
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () => context.push('/user/${main.author.id}'),
                    child: UserAvatar(
                      uri: main.author.avatarUrl,
                      size: _avatarSize,
                      hasStory: main.author.hasStory,
                      hasUnviewedStory: main.author.hasUnviewedStory,
                    ),
                  ),
                  const SizedBox(width: _avatarGap),
                  Expanded(
                    child: _PostHeader(
                      name: main.author.displayName,
                      username: main.author.username,
                      isVerified: main.author.isVerified,
                      time: _formatTime(main.createdAt),
                      muted: muted,
                      onNameTap: () =>
                          context.push('/user/${main.author.id}'),
                      onMore: () {},
                    ),
                  ),
                ],
              ),

              // Full-width content, media, quote and actions
              const SizedBox(height: 4),

              if (main.content?.isNotEmpty ?? false)
                PostRichText(
                  text: main.content!,
                  onTokenTap: _handleToken,
                ),

              if (hasQuote) ...[
                const SizedBox(height: 8),
                _QuotedPost(
                  post: original,
                  onTap: () => context.push('/post/${original.id}'),
                ),
              ],

              if (!hasQuote) ...[
                if (main.imageUrl != null) ...[
                  const SizedBox(height: 10),
                  _PostImage(url: main.imageUrl!),
                ] else if (_extractUrl(main.content ?? '')
                    case final url?) ...[
                  const SizedBox(height: 10),
                  _LinkPreview(url: url),
                ],
              ],

              const SizedBox(height: 6),
              _ActionRow(
                replies: main.repliesCount,
                reposts: _repostCount,
                likes: _likesCount,
                isLiked: _isLiked,
                isReposted: _isReposted,
                isSaved: _isSaved,
                onReply: widget.onTap ??
                    () => context.push('/post/${main.id}'),
                onRepost: _onRepostTap,
                onLike: _toggleLike,
                onSave: _toggleSave,
                onShare: () {}, // wire to share_plus here
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Subwidgets ──────────────────────────────────────────

class _RepostHeader extends StatelessWidget {
  final String label;
  final Color color;

  const _RepostHeader({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(
            width: _avatarSize,
            child: Icon(Symbols.repeat_rounded, size: 16, color: color),
          ),
          const SizedBox(width: _avatarGap),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PostHeader extends StatelessWidget {
  final String name;
  final String username;
  final bool isVerified;
  final String time;
  final Color muted;
  final VoidCallback onNameTap;
  final VoidCallback onMore;

  const _PostHeader({
    required this.name,
    required this.username,
    required this.isVerified,
    required this.time,
    required this.muted,
    required this.onNameTap,
    required this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Line 1: display name + verified badge
              Row(
                children: [
                  Flexible(
                    child: GestureDetector(
                      onTap: onNameTap,
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                  if (isVerified) ...[
                    const SizedBox(width: 3),
                    const Icon(
                      Symbols.verified_rounded,
                      size: 16,
                      color: AppColors.verified,
                      fill: 1,
                    ),
                  ],
                ],
              ),
              // Line 2: @username · time
              Text(
                '@$username · $time',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: muted),
              ),
            ],
          ),
        ),
        SizedBox(
          width: 28,
          height: 28,
          child: IconButton(
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            icon: Icon(Symbols.more_horiz_rounded, size: 18, color: muted),
            onPressed: onMore,
          ),
        ),
      ],
    );
  }
}

/// Text with tappable #hashtags, @mentions and URLs.
class PostRichText extends StatefulWidget {
  final String text;
  final ValueChanged<String> onTokenTap;

  const PostRichText({super.key, required this.text, required this.onTokenTap});

  @override
  State<PostRichText> createState() => _PostRichTextState();
}

class _PostRichTextState extends State<PostRichText> {
  static final _pattern = RegExp(r'(https?://[^\s]+)|([#@]\w+)');
  final List<TapGestureRecognizer> _recognizers = [];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final theme = Theme.of(context);
    final text = widget.text;
    final spans = <InlineSpan>[];
    var last = 0;

    for (final m in _pattern.allMatches(text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: text.substring(last, m.start)));
      }
      final token = m.group(0)!;
      final recognizer = TapGestureRecognizer()
        ..onTap = () => widget.onTokenTap(token);
      _recognizers.add(recognizer);
      spans.add(
        TextSpan(
          text: token,
          recognizer: recognizer,
          style: const TextStyle(
            color: AppColors.primary,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
      last = m.end;
    }
    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last)));
    }

    return Text.rich(
      TextSpan(children: spans),
      style: TextStyle(
        fontSize: 15,
        height: 1.35,
        color: theme.colorScheme.onSurface,
      ),
    );
  }
}

class _PostImage extends StatelessWidget {
  final String url;

  const _PostImage({required this.url});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onLongPress: () => context.push('/image-preview', extra: url),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: theme.dividerColor, width: 0.5),
            borderRadius: BorderRadius.circular(16),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 420),
            child: CachedNetworkImage(
              imageUrl: url,
              width: double.infinity,
              fit: BoxFit.cover,
              placeholder: (_, __) => AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  color: theme.colorScheme.surfaceContainerHighest,
                ),
              ),
              errorWidget: (_, __, ___) => AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: const Icon(Symbols.broken_image_rounded),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LinkPreview extends StatelessWidget {
  final String url;

  const _LinkPreview({required this.url});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AnyLinkPreview(
        link: url,
        cache: const Duration(days: 7),
        backgroundColor: theme.colorScheme.surfaceContainer,
        errorWidget: const SizedBox.shrink(),
        boxShadow: const [],
        titleStyle: TextStyle(
          color: theme.colorScheme.onSurface,
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
        bodyStyle: TextStyle(
          color: theme.colorScheme.onSurfaceVariant,
          fontSize: 13,
        ),
      ),
    );
  }
}

class _QuotedPost extends StatelessWidget {
  final Post post;
  final VoidCallback onTap;

  const _QuotedPost({required this.post, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: theme.dividerColor, width: 0.8),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                UserAvatar(uri: post.author.avatarUrl, size: 20),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    post.author.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    '@${post.author.username} · ${_formatTime(post.createdAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: muted),
                  ),
                ),
              ],
            ),
            if (post.content?.isNotEmpty ?? false) ...[
              const SizedBox(height: 4),
              Text(
                post.content!,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, height: 1.35),
              ),
            ],
            if (post.imageUrl != null) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: CachedNetworkImage(
                    imageUrl: post.imageUrl!,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  final int replies;
  final int reposts;
  final int likes;
  final bool isLiked;
  final bool isReposted;
  final bool isSaved;
  final VoidCallback onReply;
  final VoidCallback onRepost;
  final VoidCallback onLike;
  final VoidCallback onSave;
  final VoidCallback onShare;

  const _ActionRow({
    required this.replies,
    required this.reposts,
    required this.likes,
    required this.isLiked,
    required this.isReposted,
    required this.isSaved,
    required this.onReply,
    required this.onRepost,
    required this.onLike,
    required this.onSave,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _ActionButton(
          icon: Symbols.favorite_rounded,
          count: likes,
          color: muted,
          active: isLiked,
          activeColor: AppColors.like,
          onTap: onLike,
        ),
        _ActionButton(
          icon: Symbols.chat_bubble_rounded,
          count: replies,
          color: muted,
          activeColor: AppColors.primary,
          onTap: onReply,
        ),
        _ActionButton(
          icon: Symbols.repeat_rounded,
          count: reposts,
          color: muted,
          active: isReposted,
          activeColor: AppColors.repost,
          onTap: onRepost,
        ),
        _ActionButton(
          icon: Symbols.bookmark_rounded,
          count: 0,
          showCount: false,
          color: muted,
          active: isSaved,
          activeColor: AppColors.saved,
          onTap: onSave,
        ),
        _ActionButton(
          icon: Symbols.ios_share_rounded,
          count: 0,
          showCount: false,
          color: muted,
          onTap: onShare,
        ),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final int count;
  final bool showCount;
  final bool active;
  final Color color;
  final Color activeColor;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.count,
    required this.color,
    required this.onTap,
    this.activeColor = AppColors.primary,
    this.active = false,
    this.showCount = true,
  });

  @override
  Widget build(BuildContext context) {
    final fg = active ? activeColor : color;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: Icon(
                icon,
                key: ValueKey(active),
                size: 19,
                color: fg,
                fill: active ? 1 : 0,
              ),
            ),
            if (showCount && count > 0) ...[
              const SizedBox(width: 4),
              Text(
                _compact(count),
                style: TextStyle(
                  fontSize: 13,
                  color: fg,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
