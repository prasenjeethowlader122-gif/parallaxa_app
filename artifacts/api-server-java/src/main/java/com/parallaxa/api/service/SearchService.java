package com.parallaxa.api.service;

import com.parallaxa.api.dto.PostDto;
import com.parallaxa.api.dto.UserDto;
import com.parallaxa.api.entity.Hashtag;
import com.parallaxa.api.entity.Post;
import com.parallaxa.api.entity.User;
import com.parallaxa.api.repository.FollowRepository;
import com.parallaxa.api.repository.HashtagRepository;
import com.parallaxa.api.repository.PostRepository;
import com.parallaxa.api.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

@Service
@Transactional(readOnly = true)
@RequiredArgsConstructor
public class SearchService {
    private final UserRepository userRepository;
    private final PostRepository postRepository;
    private final HashtagRepository hashtagRepository;
    private final FollowRepository followRepository;
    private final AuthService authService;
    private final PostService postService;

    public Map<String, Object> search(String query, String type, String currentUserId) {
        Map<String, Object> results = new HashMap<>();
        String effectiveType = (type == null || type.isBlank()) ? "all" : type.trim().toLowerCase();
        String trimmedQuery = query.trim();

        List<UserDto> usersList = new ArrayList<>();
        List<PostDto> postsList = new ArrayList<>();
        List<Hashtag> hashtagsList = new ArrayList<>();

        User viewer = currentUserId != null ? userRepository.findById(currentUserId).orElse(null) : null;
        java.util.Set<String> followedAuthorIds = viewer != null
                ? followRepository.findByFollower(viewer).stream()
                        .map(f -> f.getFollowing().getId())
                        .collect(Collectors.toSet())
                : java.util.Collections.emptySet();

        if ("all".equals(effectiveType) || "users".equals(effectiveType)) {
            String normalizedUserQuery = trimmedQuery.startsWith("@")
                    ? trimmedQuery.substring(1).toLowerCase()
                    : trimmedQuery.toLowerCase();
            List<User> users = userRepository.findByUsernameContainingIgnoreCase(normalizedUserQuery);
            users.sort((u1, u2) -> Double.compare(
                    scoreUser(u2, normalizedUserQuery, followedAuthorIds),
                    scoreUser(u1, normalizedUserQuery, followedAuthorIds)));
            usersList = users.stream().map(authService::mapToDto).collect(Collectors.toList());
        }

        if ("all".equals(effectiveType) || "posts".equals(effectiveType)) {
            String lowerQuery = trimmedQuery.toLowerCase();
            String[] queryTerms = lowerQuery.split("\\s+");
            List<Post> posts = postRepository.findByContentContainingIgnoreCaseAndParentPostIsNullAndIsArchivedFalse(trimmedQuery);
            postsList = posts.stream()
                    .filter(p -> {
                        User author = p.getAuthor();
                        if (!author.isPrivate()) return true;
                        if (viewer == null) return false;
                        if (author.getId().equals(viewer.getId())) return true;
                        return followedAuthorIds.contains(author.getId());
                    })
                    .sorted((p1, p2) -> Double.compare(
                            scorePost(p2, lowerQuery, queryTerms, followedAuthorIds),
                            scorePost(p1, lowerQuery, queryTerms, followedAuthorIds)))
                    .map(p -> postService.mapToDto(p, currentUserId))
                    .collect(Collectors.toList());
        }

        if ("all".equals(effectiveType) || "hashtags".equals(effectiveType)) {
            String normalizedTag = (trimmedQuery.startsWith("#") ? trimmedQuery.substring(1) : trimmedQuery).toLowerCase();
            hashtagsList = hashtagRepository.findByNameContainingIgnoreCase(normalizedTag).stream()
                    .sorted((h1, h2) -> Double.compare(
                            scoreHashtag(h2, normalizedTag),
                            scoreHashtag(h1, normalizedTag)))
                    .collect(Collectors.toList());
        }

        results.put("users", usersList);
        results.put("posts", postsList);
        results.put("hashtags", hashtagsList);

        return results;
    }

    private double scoreUser(User user, String query, java.util.Set<String> followedAuthorIds) {
        String username = user.getUsername() != null ? user.getUsername().toLowerCase() : "";
        String displayName = user.getDisplayName() != null ? user.getDisplayName().toLowerCase() : "";

        double textScore = 0.0;
        if (username.equals(query)) {
            textScore = 100.0;
        } else if (username.startsWith(query)) {
            textScore = 70.0;
        } else if (displayName.equals(query)) {
            textScore = 65.0;
        } else if (displayName.startsWith(query)) {
            textScore = 50.0;
        } else if (username.contains(query)) {
            textScore = 35.0;
        } else if (displayName.contains(query)) {
            textScore = 25.0;
        }

        double popularityBoost = Math.log1p(Math.max(0, user.getFollowersCount())) * 4.0;
        double verifiedBoost = user.isVerified() ? 10.0 : 0.0;
        double followBoost = followedAuthorIds.contains(user.getId()) ? 15.0 : 0.0;

        return textScore + popularityBoost + verifiedBoost + followBoost;
    }

    private double scorePost(Post post, String lowerQuery, String[] queryTerms, java.util.Set<String> followedAuthorIds) {
        String content = post.getContent() != null ? post.getContent().toLowerCase() : "";

        // Text relevance: exact phrase match + term coverage
        double textScore = 0.0;
        if (content.contains(lowerQuery)) {
            textScore += 50.0;
        }
        int matchedTerms = 0;
        for (String term : queryTerms) {
            if (!term.isEmpty() && content.contains(term)) {
                matchedTerms++;
            }
        }
        if (queryTerms.length > 0) {
            textScore += (matchedTerms / (double) queryTerms.length) * 30.0;
        }

        // Engagement + recency boost
        double engagement = (post.getLikesCount() * 3.0)
                + (post.getRepostsCount() * 5.0)
                + (post.getRepliesCount() * 4.0);
        java.time.LocalDateTime now = java.time.LocalDateTime.now();
        java.time.LocalDateTime createdAt = post.getCreatedAt() != null ? post.getCreatedAt() : now;
        double hoursPassed = Math.max(0.0, java.time.Duration.between(createdAt, now).getSeconds() / 3600.0);
        double popularityRecency = Math.log1p(engagement) * 5.0 / Math.pow(hoursPassed + 2.0, 0.5);

        double followBoost = followedAuthorIds.contains(post.getAuthor().getId()) ? 12.0 : 0.0;

        return textScore + popularityRecency + followBoost;
    }

    private double scoreHashtag(Hashtag hashtag, String normalizedQuery) {
        String name = hashtag.getName() != null ? hashtag.getName().toLowerCase() : "";
        double textScore = 0.0;
        if (name.equals(normalizedQuery)) {
            textScore = 100.0;
        } else if (name.startsWith(normalizedQuery)) {
            textScore = 60.0;
        } else if (name.contains(normalizedQuery)) {
            textScore = 30.0;
        }
        double popularityBoost = Math.log1p(Math.max(0, hashtag.getPostCount())) * 8.0;
        return textScore + popularityBoost;
    }
}
