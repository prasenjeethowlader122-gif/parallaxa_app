import 'package:json_annotation/json_annotation.dart';

part 'post.g.dart';

@JsonSerializable()
class Post {
  final String id;
  final UserSummary author;
  final String? parentPostId;
  final String? content;
  final String? imageUrl;
  final String? videoUrl;
  final String? location;
  final Post? repostOf;
  final List<String> hashtags;
  final int likesCount;
  final int repostsCount;
  final int repliesCount;
  @JsonKey(defaultValue: false)
  final bool isLiked;
  @JsonKey(defaultValue: false)
  final bool isSaved;
  final bool isReposted;
  final DateTime createdAt;
  final DateTime? updatedAt;

  Post({
    required this.id,
    required this.author,
    this.parentPostId,
    this.content,
    this.imageUrl,
    this.videoUrl,
    this.location,
    this.repostOf,
    required this.hashtags,
    required this.likesCount,
    required this.repostsCount,
    required this.repliesCount,
    this.isLiked = false,
    this.isSaved = false,
    this.isReposted = false,
    required this.createdAt,
    this.updatedAt,
  });

  factory Post.fromJson(Map<String, dynamic> json) => _$PostFromJson(json);
  Map<String, dynamic> toJson() => _$PostToJson(this);
}

@JsonSerializable()
class UserSummary {
  final String id;
  final String username;
  final String displayName;
  final String? avatarUrl;
  @JsonKey(defaultValue: false)
  final bool isVerified;
  @JsonKey(defaultValue: false)
  final bool isFollowing;
  final bool hasStory;
  final bool hasUnviewedStory;

  UserSummary({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.isVerified = false,
    this.isFollowing = false,
    this.hasStory = false,
    this.hasUnviewedStory = false,
  });

  factory UserSummary.fromJson(Map<String, dynamic> json) =>
      _$UserSummaryFromJson(json);
  Map<String, dynamic> toJson() => _$UserSummaryToJson(this);
}

/// v2 cursor-paginated page of posts.
/// Matches the backend [CursorPage]: { items, nextCursor, size, hasNext, totalElements }
@JsonSerializable()
class PostPage {
  final List<Post> items;
  final String? nextCursor;
  final int size;
  final bool hasNext;
  final int totalElements;

  PostPage({
    required this.items,
    this.nextCursor,
    this.size = 20,
    this.hasNext = false,
    this.totalElements = 0,
  });

  factory PostPage.fromJson(Map<String, dynamic> json) => _$PostPageFromJson(json);
  Map<String, dynamic> toJson() => _$PostPageToJson(this);
}
