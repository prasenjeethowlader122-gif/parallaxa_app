import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/api_client.dart';
import '../../auth/data/auth_repository.dart';
import '../../profile/presentation/widgets/user_avatar.dart';
import '../../../core/app_colors.dart';
import '../../../core/address_data.dart';
import '../data/post_repository.dart';
import '../domain/post.dart';

class _HighlightTextEditingController extends TextEditingController {
  static final _pattern = RegExp(r'(https?://[^\s]+)|([#@]\w+)');

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final spans = <InlineSpan>[];
    var last = 0;

    for (final m in _pattern.allMatches(text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: text.substring(last, m.start), style: style));
      }
      spans.add(
        TextSpan(
          text: m.group(0),
          style: (style ?? const TextStyle()).copyWith(
            color: AppColors.primary,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
      last = m.end;
    }

    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last), style: style));
    }

    return TextSpan(style: style, children: spans);
  }
}

class CreatePostScreen extends ConsumerStatefulWidget {
  const CreatePostScreen({super.key});

  @override
  ConsumerState<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends ConsumerState<CreatePostScreen> {
  static const int _charLimit = 280;
  static const int _maxMedia = 4;

  final _contentController = _HighlightTextEditingController();
  final _picker = ImagePicker();

  final List<XFile> _media = [];
  String _location = '';
  String? _mentionKeyword;
  bool _isPosting = false;

  @override
  void dispose() {
    _contentController.dispose();
    super.dispose();
  }

  int get _charCount => _contentController.text.length;

  bool get _hasContent =>
      _contentController.text.trim().isNotEmpty || _media.isNotEmpty;

  bool get canPost => _hasContent && !_isPosting && _charCount <= _charLimit;

  // ---------- Media ----------

  Future<void> _pickImage() async {
    final remaining = _maxMedia - _media.length;
    if (remaining <= 0) return;
    final picked = await _picker.pickMultiImage(limit: remaining);
    if (picked.isEmpty || !mounted) return;
    setState(() => _media.addAll(picked.take(remaining)));
  }

  Future<void> _takePhoto() async {
    if (_media.length >= _maxMedia) return;
    final photo = await _picker.pickImage(source: ImageSource.camera);
    if (photo == null || !mounted) return;
    setState(() => _media.add(photo));
  }

  void _removeMedia(int index) {
    setState(() => _media.removeAt(index));
  }

  // ---------- Location ----------

  Future<void> _showLocationDialog() async {
    if (_location.isNotEmpty) {
      setState(() => _location = '');
      return;
    }
    final searchController = TextEditingController();
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final query = searchController.text.trim();
            final results = searchAddresses(query);
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.65,
              maxChildSize: 0.9,
              minChildSize: 0.4,
              builder: (_, scrollController) => Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: TextField(
                      controller: searchController,
                      autofocus: true,
                      onChanged: (_) => setSheetState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search district or division...',
                        prefixIcon: const Icon(Icons.search),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                  if (query.isNotEmpty)
                    ListTile(
                      leading: const Icon(Icons.add_location_alt_outlined),
                      title: Text('Use "$query"'),
                      onTap: () => Navigator.pop(ctx, query),
                    ),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      itemCount: results.length,
                      itemBuilder: (_, i) {
                        final entry = results[i];
                        return ListTile(
                          leading: const Icon(Icons.location_on_outlined),
                          title: Text(entry.district),
                          subtitle: Text('${entry.division} Division, ${entry.country}'),
                          onTap: () => Navigator.pop(ctx, entry.formatted),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    searchController.dispose();
    if (result != null && mounted) {
      setState(() => _location = result.trim());
    }
  }

  // ---------- Mention ----------

  void _onTextChanged(String value) {
    final match = RegExp(r'@(\w*)$').firstMatch(value);
    setState(() => _mentionKeyword = match?.group(1));
  }

  void _onSuggestionSelect(String username) {
    final text = _contentController.text;
    final newText = text.replaceFirst(RegExp(r'@\w*$'), '@$username ');
    _contentController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newText.length),
    );
    setState(() => _mentionKeyword = null);
  }

  // ---------- Submit ----------

  Future<void> _submitPost() async {
    final content = _contentController.text.trim();
    if (content.isEmpty && _media.isEmpty) return;

    setState(() => _isPosting = true);
    try {
      final hashtags = RegExp(r'#\w+')
          .allMatches(content)
          .map((m) => m.group(0)!.substring(1).toLowerCase())
          .toList();

      await ref.read(postRepositoryProvider).createPost(
            content: content.isNotEmpty ? content : null,
            location: _location.isNotEmpty ? _location : null,
            hashtags: hashtags,
          );

      ref.invalidate(publicFeedProvider);
      ref.invalidate(followingFeedProvider);
      ref.invalidate(trendingFeedProvider);

      if (mounted) context.pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to post: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isPosting = false);
    }
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).value;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF14171A);

    return Scaffold(
      backgroundColor: isDark ? Colors.black : Colors.white,
      appBar: AppBar(
        backgroundColor: isDark ? Colors.black : Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Symbols.close_rounded,
            color: textColor,
            size: 24,
          ),
          onPressed: _isPosting ? null : () => context.pop(),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: ElevatedButton(
              onPressed: canPost ? _submitPost : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F1419),
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFFCCD6DD),
                elevation: 0,
                minimumSize: const Size(68, 36),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              child: _isPosting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Post',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                    ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          UserAvatar(uri: user?.avatarUrl, size: 44),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user?.displayName ?? 'You',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w500,
                                    fontSize: 15,
                                    color: textColor,
                                  ),
                                ),
                                if (_location.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      _location,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF657786),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _contentController,
                        maxLines: null,
                        minLines: 2,
                        autofocus: true,
                        style: TextStyle(
                          fontSize: 18,
                          height: 1.4,
                          color: textColor,
                        ),
                        decoration: const InputDecoration(
                          hintText: "What's happening?!",
                          hintStyle: TextStyle(
                            color: Color(0xFFAAB8C2),
                            fontSize: 18,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          contentPadding: EdgeInsets.symmetric(vertical: 8),
                        ),
                        onChanged: _onTextChanged,
                      ),
                      if (_media.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _MediaGrid(
                          files: _media,
                          onRemove: _removeMedia,
                        ),
                      ],
                    ],
                  ),
                ),
                if (_mentionKeyword != null)
                  Positioned(
                    left: 72,
                    top: 60,
                    child: _MentionSuggestions(
                      keyword: _mentionKeyword!,
                      onSelect: _onSuggestionSelect,
                    ),
                  ),
              ],
            ),
          ),
          _Toolbar(
            charCount: _charCount,
            charLimit: _charLimit,
            mediaCount: _media.length,
            maxMedia: _maxMedia,
            onPickImage: _pickImage,
            onTakePhoto: _takePhoto,
            onLocationPress: _showLocationDialog,
            isLocationActive: _location.isNotEmpty,
          ),
        ],
      ),
    );
  }
}

// ======================= Media grid =======================

class _MediaGrid extends StatelessWidget {
  const _MediaGrid({required this.files, required this.onRemove});

  final List<XFile> files;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    final divider = Theme.of(context).dividerColor;
    final visibleCount = files.length > 4 ? 4 : files.length;
    final extra = files.length - 4;

    final rows = <Widget>[];
    for (var i = 0; i < visibleCount; i += 2) {
      rows.add(
        Row(
          children: [
            Expanded(child: _tile(context, i, extra)),
            Container(width: 1, color: divider),
            Expanded(
              child: i + 1 < visibleCount
                  ? _tile(context, i + 1, extra)
                  : const SizedBox(),
            ),
          ],
        ),
      );
      if (i + 2 < visibleCount) {
        rows.add(Container(height: 1, color: divider));
      }
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: divider, width: 0.5),
      ),
      child: Column(children: rows),
    );
  }

  Widget _tile(BuildContext context, int index, int extra) {
    final isOverflowTile = index == 3 && extra > 0;

    return AspectRatio(
      aspectRatio: 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.file(File(files[index].path), fit: BoxFit.cover),
          if (isOverflowTile)
            Container(
              color: Colors.black45,
              alignment: Alignment.center,
              child: Text(
                '+$extra',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              style: IconButton.styleFrom(backgroundColor: Colors.transparent),
              icon: const Icon(Symbols.close_rounded, color: Colors.white, size: 18),
              onPressed: () => onRemove(index),
            ),
          ),
        ],
      ),
    );
  }
}

// ======================= Toolbar =======================

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.charCount,
    required this.charLimit,
    required this.mediaCount,
    required this.maxMedia,
    required this.onPickImage,
    required this.onTakePhoto,
    required this.onLocationPress,
    required this.isLocationActive,
  });

  final int charCount;
  final int charLimit;
  final int mediaCount;
  final int maxMedia;
  final VoidCallback onPickImage;
  final VoidCallback onTakePhoto;
  final VoidCallback onLocationPress;
  final bool isLocationActive;

  @override
  Widget build(BuildContext context) {
    final mediaFull = mediaCount >= maxMedia;
    final accent = Theme.of(context).colorScheme.primary;
    final remaining = charLimit - charCount;
    final progress = (charCount / charLimit).clamp(0.0, 1.0);
    final counterColor = remaining < 0
        ? Colors.red
        : remaining <= 20
            ? Colors.orange
            : accent;

    return SafeArea(
      top: false,
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).dividerColor,
              width: 0.5,
            ),
          ),
        ),
        child: Row(
          children: [
            _ToolbarButton(
              icon: Symbols.image_rounded,
              tooltip: 'Add image',
              color: accent,
              onPressed: mediaFull ? null : onPickImage,
            ),
            _ToolbarButton(
              icon: Symbols.photo_camera_rounded,
              tooltip: 'Take photo',
              color: accent,
              onPressed: mediaFull ? null : onTakePhoto,
            ),
            _ToolbarButton(
              icon: isLocationActive
                  ? Symbols.location_off_rounded
                  : Symbols.location_on_rounded,
              tooltip: isLocationActive ? 'Remove location' : 'Add location',
              color: accent,
              onPressed: onLocationPress,
            ),
            const Spacer(),
            Text(
              '$charCount / $charLimit',
              style: TextStyle(
                fontSize: 13,
                color: counterColor,
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                value: progress,
                strokeWidth: 2,
                color: counterColor,
                backgroundColor: Theme.of(context).dividerColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon:
          Icon(icon, size: 22, color: onPressed == null ? Colors.grey : color),
    );
  }
}

// ======================= Mention suggestions =======================

final searchUsersProvider = FutureProvider.family<List<UserSummary>, String>((
  ref,
  query,
) async {
  if (query.isEmpty) return [];
  final dio = ref.watch(dioProvider);
  final response = await dio.get(
    'search',
    queryParameters: {'q': query, 'type': 'users'},
  );
  final data = response.data;
  if (data is! Map) return [];
  final rawUsers = data['users'];
  if (rawUsers is! List) return [];
  return rawUsers
      .whereType<Map>()
      .map((u) => UserSummary.fromJson(Map<String, dynamic>.from(u)))
      .toList();
});

class _MentionSuggestions extends ConsumerWidget {
  const _MentionSuggestions({required this.keyword, required this.onSelect});

  final String keyword;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searchAsync = ref.watch(searchUsersProvider(keyword));

    return searchAsync.when(
      data: (users) {
        if (users.isEmpty) return const SizedBox.shrink();
        return Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(12),
          color: Theme.of(context).colorScheme.surface,
          child: SizedBox(
            width: 220,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final u in users)
                  InkWell(
                    onTap: () => onSelect(u.username),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('@${u.username}'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
    );
  }
}
