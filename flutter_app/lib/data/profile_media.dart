import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'auth.dart';
import 'honors.dart' show validStudent;
import 'profile_photo.dart';

/// The server is the only publisher. Data URLs, selection paths and pending
/// uploads must never become public avatars, even during optimistic UI updates.
class PublishedPhoto {
  final String url;
  final bool animated;
  const PublishedPhoto(this.url, this.animated);

  static PublishedPhoto? parse(Object? data) {
    if (data is! Map || data['url'] is! String || data['animated'] is! bool) {
      return null;
    }
    final url = data['url'] as String;
    final u = Uri.tryParse(url);
    if (u == null ||
        u.scheme != 'https' ||
        u.host.isEmpty ||
        u.userInfo.isNotEmpty ||
        url.length > 1024) {
      return null;
    }
    return PublishedPhoto(url, data['animated']);
  }
}

enum MediaDecision { approved, pending, rejected, premium, unavailable }

class MediaReview {
  final MediaDecision decision;
  final ProfileSlot? slot;
  final bool warned;
  const MediaReview(this.decision, {this.slot, this.warned = false});

  static MediaReview? parse(Map reply) {
    final slot = ProfileSlot.values
        .where((s) => s.name == reply['slot'])
        .firstOrNull;
    return switch (reply['status']) {
      'pending' => MediaReview(MediaDecision.pending, slot: slot),
      'rejected' => MediaReview(
        MediaDecision.rejected,
        slot: slot,
        warned:
            reply['reason'] == 'sexual_content' &&
            reply['warningRecorded'] == true,
      ),
      'premium_required' => const MediaReview(
        MediaDecision.premium,
        slot: ProfileSlot.cover,
      ),
      _ => null,
    };
  }
}

typedef ProfileFriend = ({String uid, String name});

class ProfileMedia {
  final int revision;
  final PublishedPhoto? avatar, cover;

  /// Null when the reply was not about friends: the server works the row out
  /// for the opened profile only.
  final List<ProfileFriend>? friendRow;
  List<ProfileFriend> get friends => friendRow ?? const [];
  final MediaReview? review;
  const ProfileMedia({
    required this.revision,
    this.avatar,
    this.cover,
    List<ProfileFriend>? friends,
    this.review,
  }) : friendRow = friends;

  static ProfileMedia? parse(Object? data, {required bool mine}) {
    if (data is! Map || data['revision'] is! int || data['revision'] < 0) {
      return null;
    }
    final avatar = PublishedPhoto.parse(data['avatar']),
        cover = PublishedPhoto.parse(data['cover']);
    if ((avatar == null && data['avatar'] != null) ||
        (cover == null && data['cover'] != null)) {
      return null;
    }
    // Only server-filtered public cards, never somebody else's friends node.
    final friends = <ProfileFriend>[];
    if (data['friends'] is List) {
      for (final f in data['friends']) {
        if (f is Map &&
            f['uid'] is String &&
            validStudent(f['uid']) &&
            f['name'] is String &&
            (f['name'] as String).trim().isNotEmpty) {
          friends.add((uid: f['uid'] as String, name: f['name'] as String));
          if (friends.length == 5) break;
        }
      }
    }
    return ProfileMedia(
      revision: data['revision'],
      avatar: avatar,
      cover: cover,
      friends: data['friends'] is List ? friends : null,
      review: mine && data['review'] is Map
          ? MediaReview.parse(data['review'])
          : null,
    );
  }
}

typedef ProfilePost = Future<(int, Map)> Function(String, Map<String, dynamic>);

class ProfileMediaStore {
  static final instance = ProfileMediaStore._(
    Auth.instance.profilePost,
    () => Auth.instance.uid,
  );
  final ProfilePost _post;
  final String? Function() _uid;
  ProfileMediaStore._(this._post, this._uid);

  @visibleForTesting
  ProfileMediaStore.test(this._post, this._uid);

  final _cards = <String, ValueNotifier<ProfileMedia?>>{};
  final _expires = <String, DateTime>{};
  final _queued = <String>{};
  Timer? _batch, _pendingCheck;
  int _pendingAttempts = 0;
  String? _viewer, _open;
  int _epoch = 0;

  void start() {
    Auth.instance.addListener(accountChanged);
    accountChanged();
  }

  void accountChanged() {
    if (_viewer == _uid()) return;
    _viewer = _uid();
    _epoch++;
    _batch?.cancel();
    _batch = null;
    _pendingCheck?.cancel();
    _pendingCheck = null;
    _pendingAttempts = 0;
    _queued.clear();
    _expires.clear();
    _open = null;
    for (final n in _cards.values) {
      n.value = null;
    }
  }

  // Visible rows coalesce into one lookup. A stale chat snapshot never
  // replaces a newer approved photo. Cache no bytes, and nothing on disk.
  ValueListenable<ProfileMedia?> watch(String uid, {bool refresh = false}) {
    final signal = _cards.putIfAbsent(uid, () => ValueNotifier(null));
    final now = DateTime.now();
    if (_viewer != null &&
        validStudent(uid) &&
        (refresh || _expires[uid]?.isAfter(now) != true)) {
      // the server is shared by every student: rows ask again every 10 minutes,
      // an opened profile at once
      if (refresh) _open = uid;
      _expires[uid] = now.add(Duration(minutes: uid == _viewer ? 2 : 10));
      _queued.add(uid);
      _batch ??= Timer(const Duration(milliseconds: 55), _flush);
    }
    return signal;
  }

  void _apply(String uid, ProfileMedia next) {
    final signal = _cards.putIfAbsent(uid, () => ValueNotifier(null));
    if (next.revision < (signal.value?.revision ?? 0)) return;
    final row = next.friendRow ?? signal.value?.friendRow;
    signal.value = ProfileMedia(
      revision: next.revision,
      avatar: next.avatar,
      cover: next.cover,
      friends: row,
      review: next.review,
    );
    if (uid != _viewer) return;
    // Follow deferred decisions for a short time. Reopening the owner
    // profile or pulling to refresh also obtains the latest decision.
    if (next.review?.decision != MediaDecision.pending) {
      _pendingCheck?.cancel();
      _pendingCheck = null;
      _pendingAttempts = 0;
    } else if (_pendingCheck == null && _pendingAttempts < 6) {
      _pendingAttempts++;
      _pendingCheck = Timer(const Duration(seconds: 15), () {
        _pendingCheck = null;
        if (_uid() == uid) watch(uid, refresh: true);
      });
    }
  }

  Future<void> _flush() async {
    _batch = null;
    final actor = _viewer, epoch = _epoch;
    if (actor == null) return;
    final ids = _queued.toList();
    _queued.clear();
    for (int i = 0; i < ids.length; i += 32) {
      if (epoch != _epoch || _uid() != actor) return;
      final chunk = ids.skip(i).take(32).toList();
      try {
        final (status, reply) = await _post(actor, {
          'act': 'profiles',
          'uids': chunk,
          if (chunk.contains(_open)) 'open': _open,
        });
        if (epoch != _epoch || _uid() != actor) return;
        final profiles = reply['profiles'];
        if (status != 200 || reply['media'] != 1 || profiles is! Map) continue;
        for (final id in chunk) {
          final card = ProfileMedia.parse(profiles[id], mine: id == actor);
          if (card != null) _apply(id, card);
        }
      } catch (_) {
        // Legacy avatars and the built-in cover remain usable offline.
      }
    }
  }

  static String newRequest() {
    final random = Random.secure();
    return base64Url.encode(List.generate(18, (_) => random.nextInt(256)));
  }

  /// Retry the exact same selection using the same request ID. A server
  /// timeout must not turn into two strikes. Both photos publish atomically.
  Future<MediaReview> submit({
    required String uid,
    required String requestId,
    required Map<ProfileSlot, ProfileCrop> picks,
    required bool premium,
  }) async {
    const unavailable = MediaReview(MediaDecision.unavailable);
    final epoch = _epoch;
    bool active() => _uid() == uid && _viewer == uid && _epoch == epoch;
    if (!active() ||
        !validStudent(uid) ||
        picks.isEmpty ||
        picks.entries.any((e) => e.key != e.value.slot)) {
      return unavailable;
    }
    if (!premium && picks[ProfileSlot.cover]?.photo.animated == true) {
      return const MediaReview(MediaDecision.premium, slot: ProfileSlot.cover);
    }
    try {
      // Check capability before sending a single byte of the student's images.
      final (code, ready) = await _post(uid, {
        'act': 'prepare',
        'requestId': requestId,
        'items': {
          for (final e in picks.entries) e.key.name: e.value.descriptor,
        },
      });
      if (!active() || ready['media'] != 1 || ready['requestId'] != requestId) {
        return unavailable;
      }
      Map result = ready;
      int status = code;
      if (code == 200 && ready['status'] == 'ready') {
        final encoded = await compute(_encodeSelections, {
          for (final e in picks.entries) e.key.name: e.value.photo.bytes,
        });
        if (!active()) return unavailable;
        (status, result) = await _post(uid, {
          'act': 'submit',
          'requestId': requestId,
          'images': encoded,
        });
      }
      if (!active() ||
          result['media'] != 1 ||
          result['requestId'] != requestId) {
        return unavailable;
      }
      if (status == 200 && result['status'] == 'approved') {
        final card = ProfileMedia.parse(result['profile'], mine: true);
        if (card == null ||
            card.review != null ||
            (picks.containsKey(ProfileSlot.avatar) && card.avatar == null) ||
            (picks.containsKey(ProfileSlot.cover) && card.cover == null)) {
          return unavailable;
        }
        _apply(uid, card);
        return const MediaReview(MediaDecision.approved);
      }
      if (!const [200, 202, 403, 422].contains(status)) return unavailable;
      final review = MediaReview.parse(result) ?? unavailable;
      if (review.decision == MediaDecision.pending ||
          review.decision == MediaDecision.rejected) {
        watch(uid, refresh: true);
      }
      return review;
    } catch (_) {
      return unavailable;
    }
  }
}

Map<String, String> _encodeSelections(Map<String, Uint8List> images) =>
    images.map((key, bytes) => MapEntry(key, base64Encode(bytes)));
