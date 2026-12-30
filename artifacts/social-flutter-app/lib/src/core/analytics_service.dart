import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';

/// Centralized Firebase Analytics & custom event tracker for Parallaxa.
class AnalyticsService {
  AnalyticsService._();

  static final FirebaseAnalytics _analytics = FirebaseAnalytics.instance;

  static FirebaseAnalyticsObserver get observer =>
      FirebaseAnalyticsObserver(analytics: _analytics);

  static Future<void> _log(
    String name, [
    Map<String, Object>? parameters,
  ]) async {
    try {
      await _analytics.logEvent(name: name, parameters: parameters);
    } catch (e) {
      debugPrint('[Analytics] Failed to log $name: $e');
    }
  }

  // ── User Identity & Properties ─────────────────────────────────────────────

  static Future<void> setUser({
    required String? userId,
    String? role,
    bool? isVerified,
  }) async {
    try {
      await _analytics.setUserId(id: userId);
      if (role != null) {
        await _analytics.setUserProperty(name: 'user_role', value: role);
      }
      if (isVerified != null) {
        await _analytics.setUserProperty(
          name: 'is_verified',
          value: isVerified.toString(),
        );
      }
    } catch (e) {
      debugPrint('[Analytics] Failed to setUser: $e');
    }
  }

  // ── Auth Events ────────────────────────────────────────────────────────────

  static Future<void> logLogin({required String method}) async {
    try {
      await _analytics.logLogin(loginMethod: method);
    } catch (e) {
      debugPrint('[Analytics] logLogin error: $e');
    }
  }

  static Future<void> logSignUp({required String method}) async {
    try {
      await _analytics.logSignUp(signUpMethod: method);
    } catch (e) {
      debugPrint('[Analytics] logSignUp error: $e');
    }
  }

  static Future<void> logLogout() => _log('logout');

  static Future<void> logGuestContinue() => _log('guest_continue');

  // ── Post & Feed Events ─────────────────────────────────────────────────────

  static Future<void> logPostCreate({
    required bool hasImage,
    required bool isReply,
  }) =>
      _log('post_create', {
        'has_image': hasImage.toString(),
        'is_reply': isReply.toString(),
      });

  static Future<void> logPostView(String postId) =>
      _log('post_view', {'post_id': postId});

  static Future<void> logPostLike(String postId, {required bool liked}) =>
      _log(liked ? 'post_like' : 'post_unlike', {'post_id': postId});

  static Future<void> logPostRepost(
    String postId, {
    required bool reposted,
    required bool isQuote,
  }) =>
      _log(
        isQuote
            ? 'post_quote'
            : (reposted ? 'post_repost' : 'post_unrepost'),
        {'post_id': postId},
      );

  static Future<void> logPostSave(String postId, {required bool saved}) =>
      _log(saved ? 'post_save' : 'post_unsave', {'post_id': postId});

  static Future<void> logPostShare(String postId) async {
    try {
      await _analytics.logShare(
        contentType: 'post',
        itemId: postId,
        method: 'in_app',
      );
    } catch (e) {
      debugPrint('[Analytics] logShare error: $e');
    }
  }

  static Future<void> logPostTranslate(String postId) =>
      _log('post_translate', {'post_id': postId});

  static Future<void> logReplyCreate(String parentPostId) =>
      _log('reply_create', {'parent_post_id': parentPostId});

  static Future<void> logTokenTap(String token) {
    final type = token.startsWith('#')
        ? 'hashtag'
        : token.startsWith('@')
            ? 'mention'
            : 'url';
    return _log('post_token_tap', {'type': type, 'value': token});
  }

  // ── Profile & Social Events ────────────────────────────────────────────────

  static Future<void> logFollow(String targetUserId, {required bool followed}) =>
      _log(followed ? 'user_follow' : 'user_unfollow', {
        'target_user_id': targetUserId,
      });

  static Future<void> logProfileEdit() => _log('profile_edit');

  // ── Search & Discovery ─────────────────────────────────────────────────────

  static Future<void> logSearch(String query) async {
    try {
      await _analytics.logSearch(searchTerm: query);
    } catch (e) {
      debugPrint('[Analytics] logSearch error: $e');
    }
  }

  // ── Messaging & Stories ────────────────────────────────────────────────────

  static Future<void> logMessageSend(String conversationId) =>
      _log('message_send', {'conversation_id': conversationId});

  static Future<void> logStoryView(String storyId) =>
      _log('story_view', {'story_id': storyId});

  static Future<void> logStoryCreate() => _log('story_create');

  // ── Settings & App ─────────────────────────────────────────────────────────

  static Future<void> logThemeChange(String theme) =>
      _log('theme_change', {'theme': theme});

  static Future<void> logLanguageChange(String languageCode) =>
      _log('language_change', {'language': languageCode});
}
