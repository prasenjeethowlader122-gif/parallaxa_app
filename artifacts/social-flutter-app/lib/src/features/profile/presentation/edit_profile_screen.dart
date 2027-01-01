import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pro_image_editor/pro_image_editor.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../data/profile_repository.dart';
import 'profile_screen.dart';
import '../../auth/domain/user.dart';
import '../../../core/app_colors.dart';
import '../../auth/presentation/widgets/floating_label_input.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  final User user;
  const EditProfileScreen({super.key, required this.user});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  static const int _maxDisplayNameLength = 50;
  static const int _maxBioLength = 160;

  late final TextEditingController _displayNameController;
  late final TextEditingController _bioController;
  late final TextEditingController _websiteController;
  bool _isSaving = false;
  String? _displayNameError;
  String? _websiteError;

  String? _newAvatarUrl;
  String? _newCoverUrl;

  bool get _hasChanges {
    return _displayNameController.text.trim() != widget.user.displayName.trim() ||
        _bioController.text.trim() != (widget.user.bio ?? '').trim() ||
        _websiteController.text.trim() != (widget.user.website ?? '').trim() ||
        _newAvatarUrl != null ||
        _newCoverUrl != null;
  }

  @override
  void initState() {
    super.initState();
    _displayNameController = TextEditingController(
      text: widget.user.displayName,
    )..addListener(_onFieldChanged);
    _bioController = TextEditingController(text: widget.user.bio)
      ..addListener(_onFieldChanged);
    _websiteController = TextEditingController(text: widget.user.website)
      ..addListener(_onFieldChanged);
  }

  void _onFieldChanged() {
    if (mounted) {
      setState(() {
        if (_displayNameError != null &&
            _displayNameController.text.trim().isNotEmpty) {
          _displayNameError = null;
        }
        if (_websiteError != null) {
          _websiteError = null;
        }
      });
    }
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _bioController.dispose();
    _websiteController.dispose();
    super.dispose();
  }

  Future<void> _pickAndEditImage({bool isAvatar = true}) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Symbols.photo_library_rounded),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Symbols.photo_camera_rounded),
              title: const Text('Take a Photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final picker = ImagePicker();
    final image = await picker.pickImage(source: source);
    if (image == null) return;

    if (!mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ProImageEditor.file(
          File(image.path),
          callbacks: ProImageEditorCallbacks(
            onImageEditingComplete: (Uint8List bytes) async {
              setState(() {
                if (isAvatar) {
                  _newAvatarUrl = image.path;
                } else {
                  _newCoverUrl = image.path;
                }
              });
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ),
      ),
    );
  }

  String? _normalizeWebsite(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final candidate = trimmed.contains('://') ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(candidate);
    if (uri == null || !uri.hasAuthority || !uri.host.contains('.')) {
      return null;
    }
    return candidate;
  }

  Future<void> _saveProfile() async {
    final displayName = _displayNameController.text.trim();
    final bio = _bioController.text.trim();
    final normalizedWebsite = _normalizeWebsite(_websiteController.text);

    String? nameErr;
    String? webErr;
    if (displayName.isEmpty) {
      nameErr = 'Display name cannot be empty';
    } else if (displayName.length > _maxDisplayNameLength) {
      nameErr = 'Max $_maxDisplayNameLength characters';
    }
    if (normalizedWebsite == null) {
      webErr = 'Enter a valid website URL (e.g. example.com)';
    }

    if (nameErr != null || webErr != null) {
      setState(() {
        _displayNameError = nameErr;
        _websiteError = webErr;
      });
      return;
    }

    setState(() => _isSaving = true);
    try {
      await ref.read(profileRepositoryProvider).updateProfile(
            displayName: displayName,
            bio: bio,
            website: normalizedWebsite,
            avatarUrl: _newAvatarUrl,
            coverUrl: _newCoverUrl,
          );
      if (mounted) {
        ref.invalidate(userProfileProvider('me'));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile updated'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_hasChanges) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('You have unsaved profile changes.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Discard', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_hasChanges,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldPop = await _confirmDiscard();
        if (shouldPop && context.mounted) {
          context.pop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('Edit Profile'),
          actions: [
            TextButton(
              onPressed: (_isSaving || !_hasChanges) ? null : _saveProfile,
              child: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(
                      'Save',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
            ),
          ],
        ),
        body: SingleChildScrollView(
          child: Column(
            children: [
              // ── Cover Photo Edit ─────────────────────────────────────
              GestureDetector(
                onTap: () => _pickAndEditImage(isAvatar: false),
                child: Stack(
                  children: [
                    Container(
                      height: 160,
                      width: double.infinity,
                      color: AppColors.muted,
                      child: _newCoverUrl != null
                          ? Image.file(File(_newCoverUrl!), fit: BoxFit.cover)
                          : const Icon(
                              Symbols.photo_camera_rounded,
                              color: AppColors.mutedForeground,
                            ),
                    ),
                    Positioned.fill(
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.2),
                        child: const Center(
                          child: Icon(
                            Symbols.photo_camera_rounded,
                            color: Colors.white,
                            size: 30,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ── Avatar Edit ──────────────────────────────────────────
              Transform.translate(
                offset: const Offset(0, -40),
                child: GestureDetector(
                  onTap: () => _pickAndEditImage(isAvatar: true),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.background,
                            width: 4,
                          ),
                        ),
                        child: CircleAvatar(
                          radius: 50,
                          backgroundColor: AppColors.muted,
                          backgroundImage: _newAvatarUrl != null
                              ? FileImage(File(_newAvatarUrl!))
                              : (widget.user.avatarUrl != null
                                  ? CachedNetworkImageProvider(
                                      widget.user.avatarUrl!,
                                    )
                                  : null) as ImageProvider?,
                          child: _newAvatarUrl == null &&
                                  widget.user.avatarUrl == null
                              ? const Icon(
                                  Symbols.person_rounded,
                                  size: 50,
                                  color: AppColors.mutedForeground,
                                )
                              : null,
                        ),
                      ),
                      Container(
                        width: 100,
                        height: 100,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.3),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Symbols.photo_camera_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FloatingLabelInput(
                      label: 'Display Name',
                      icon: Symbols.person_rounded,
                      controller: _displayNameController,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (_displayNameError != null)
                          Text(
                            _displayNameError!,
                            style: const TextStyle(color: Colors.red, fontSize: 12),
                          )
                        else
                          const SizedBox.shrink(),
                        Text(
                          '${_displayNameController.text.length}/$_maxDisplayNameLength',
                          style: TextStyle(
                            fontSize: 12,
                            color: _displayNameController.text.length > _maxDisplayNameLength
                                ? Colors.red
                                : AppColors.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FloatingLabelInput(
                      label: 'Bio',
                      icon: Symbols.chat_bubble_rounded,
                      controller: _bioController,
                      maxLines: 3,
                    ),
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${_bioController.text.length}/$_maxBioLength',
                        style: TextStyle(
                          fontSize: 12,
                          color: _bioController.text.length > _maxBioLength
                              ? Colors.red
                              : AppColors.mutedForeground,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FloatingLabelInput(
                      label: 'Website',
                      icon: Symbols.link_rounded,
                      controller: _websiteController,
                    ),
                    if (_websiteError != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _websiteError!,
                        style: const TextStyle(color: Colors.red, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
