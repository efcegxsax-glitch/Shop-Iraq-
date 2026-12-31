import 'auth.dart';
import 'honors.dart';

enum FriendState { stranger, sent, incoming, friends, blocked }

/// Same records as FriendsPage. Write both sides in one multi-path update,
/// including request removal on acceptance. An unreadable block list is not
/// permission to send.
class StudentFriends {
  StudentFriends(this.me, this.other);
  final String me, other;
  final _auth = Auth.instance;
  void _check() {
    if (!validStudent(me) ||
        !validStudent(other) ||
        me == other ||
        _auth.uid != me) {
      throw StateError('Account changed');
    }
  }

  static FriendState decide({
    required bool blocked,
    required bool friends,
    required bool incoming,
    required bool sent,
  }) {
    if (blocked) return FriendState.blocked;
    if (friends) return FriendState.friends;
    if (incoming) return FriendState.incoming;
    if (sent) return FriendState.sent;
    return FriendState.stranger;
  }

  Future<FriendState> status() async {
    _check();
    final r = await Future.wait([
      _auth.getAs('blockedUsers/$me/$other'),
      _auth.getAs('blockedUsers/$other/$me'),
      _auth.getAs('friends/$me/$other'),
      _auth.getAs('friendRequests/$me/$other'),
      _auth.getAs('sentFriendRequests/$me/$other'),
    ]);
    _check();
    return decide(
      blocked: r[0] != null || r[1] != null,
      friends: r[2] != null,
      incoming: r[3] != null,
      sent: r[4] != null,
    );
  }

  Future<void> _commit(Map<String, dynamic> paths) async {
    _check();
    if (!await _auth.patchAs('', paths)) throw StateError('Request failed');
    _check();
  }

  static String _name(dynamic name) =>
      name is String && name.trim().isNotEmpty ? name : 'طالب';
  static String _avatar(dynamic image) =>
      image is String &&
          (!image.startsWith('data:image') || image.length <= 9000)
      ? image
      : '';
  Future<FriendState> change(
    FriendState expected, {
    String name = '',
    String avatar = '',
    String number = '',
  }) async {
    final current = await status();
    if (expected != current ||
        current == FriendState.blocked ||
        current == FriendState.friends) {
      return current;
    }
    if (current == FriendState.sent) {
      await _commit({
        'friendRequests/$other/$me': null,
        'sentFriendRequests/$me/$other': null,
      });
      return FriendState.stranger;
    }
    final user = await _auth.getAs('users/$me');
    if (user is! Map) throw StateError('Missing profile');
    _check();
    final now = DateTime.now().millisecondsSinceEpoch;
    if (current == FriendState.incoming) {
      final req = await _auth.getAs('friendRequests/$me/$other');
      if (req is! Map) throw StateError('Request withdrawn');
      await _commit({
        'friends/$me/$other': {
          'uid': other,
          'name': _name(req['fromName']),
          'avatar': _avatar(req['fromAvatar']),
          'studentNumber': '${req['fromStudentNumber'] ?? ''}',
          'since': now,
        },
        'friends/$other/$me': {
          'uid': me,
          'name': _name(user['fullName']),
          'avatar': _avatar(user['avatar']),
          'studentNumber': '${user['studentNumber'] ?? ''}',
          'since': now,
        },
        'friendRequests/$me/$other': null,
        'sentFriendRequests/$other/$me': null,
        'friendRequests/$other/$me': null,
        'sentFriendRequests/$me/$other': null,
      });
      return FriendState.friends;
    }
    await _commit({
      'friendRequests/$other/$me': {
        'fromUid': me,
        'fromName': _name(user['fullName']),
        'fromAvatar': _avatar(user['avatar']),
        'fromStudentNumber': '${user['studentNumber'] ?? ''}',
        'createdAt': now,
      },
      'sentFriendRequests/$me/$other': {
        'toUid': other,
        'toName': _name(name),
        'toAvatar': _avatar(avatar),
        'toStudentNumber': number,
        'createdAt': now,
      },
    });
    return FriendState.sent;
  }
}
