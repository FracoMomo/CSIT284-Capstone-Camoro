import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/announcement.dart';
import 'announcement_api.dart';
import 'dummy_announcements.dart';

class AnnouncementStore extends ChangeNotifier {
  AnnouncementStore({
    List<Announcement>? initialAnnouncements,
    AnnouncementApi? api,
    DateTime Function()? now,
    bool loadFromFirebase = false,
  }) : _announcements = [
         ...(initialAnnouncements ??
             (loadFromFirebase ? const [] : dummyAnnouncements)),
       ],
       _now = now ?? DateTime.now,
       _api = api ?? AnnouncementApi() {
    _useFirebase = loadFromFirebase;
    _nextId =
        _announcements.fold(0, (max, post) => post.id > max ? post.id : max) +
        1;
    if (loadFromFirebase) {
      unawaited(load());
    } else {
      _scheduleNextPublication();
    }
  }

  final List<Announcement> _announcements;
  final Set<int> _savedIds = {};
  final Set<int> _readNotificationIds = {};
  final Set<int> _clearedNotificationIds = {};
  final DateTime Function() _now;
  final AnnouncementApi _api;
  late final bool _useFirebase;
  Timer? _publicationTimer;
  late int _nextId;
  bool _loading = false;
  String? _loadError;

  bool get isLoading => _loading;
  String? get loadError => _loadError;
  bool get usesFirebase => _useFirebase;

  List<Announcement> get announcements {
    final sorted = [..._announcements]
      ..sort((a, b) => b.displayDate.compareTo(a.displayDate));
    return List.unmodifiable(sorted);
  }

  List<Announcement> get publishedAnnouncements => announcements
      .where((post) => !post.isScheduled && !post.isArchived)
      .toList();
  List<Announcement> get scheduledAnnouncements =>
      announcements.where((post) => post.isScheduled).toList()
        ..sort((a, b) => a.scheduledFor!.compareTo(b.scheduledFor!));
  List<Announcement> get archivedAnnouncements =>
      announcements.where((post) => post.isArchived).toList()
        ..sort((a, b) => b.archivedAt!.compareTo(a.archivedAt!));
  int get savedCount =>
      publishedAnnouncements.where((post) => isSaved(post.id)).length;

  bool isNotificationRead(int id) => _readNotificationIds.contains(id);
  bool isNotificationCleared(int id) => _clearedNotificationIds.contains(id);

  int unreadNotificationCount(bool Function(AnnouncementAudience) receives) {
    return publishedAnnouncements
        .where(
          (post) =>
              receives(post.audience) &&
              !isNotificationCleared(post.id) &&
              !isNotificationRead(post.id),
        )
        .length;
  }

  void markNotificationAsRead(int id) {
    final post = find(id);
    if (post == null || post.isScheduled || post.isArchived) return;
    if (_readNotificationIds.add(id)) {
      notifyListeners();
    }
  }

  void markAllNotificationsAsRead([Iterable<int>? ids]) {
    final targetIds =
        ids ??
        publishedAnnouncements
            .where((post) => !isNotificationCleared(post.id))
            .map((post) => post.id);
    var changed = false;
    for (final id in targetIds) {
      if (_readNotificationIds.add(id)) {
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  void clearReadNotifications([Iterable<int>? ids]) {
    final targetIds =
        ids ??
        publishedAnnouncements
            .where(
              (post) =>
                  !isNotificationCleared(post.id) &&
                  isNotificationRead(post.id),
            )
            .map((post) => post.id);
    var changed = false;
    for (final id in targetIds) {
      if (isNotificationRead(id) && _clearedNotificationIds.add(id)) {
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  Future<void> load() async {
    _loading = true;
    _loadError = null;
    notifyListeners();
    try {
      final loaded = await _api.fetchAnnouncements();
      _announcements
        ..clear()
        ..addAll(loaded);
      _nextId =
          _announcements.fold(0, (max, post) => post.id > max ? post.id : max) +
          1;
      await _publishDue();
      _scheduleNextPublication();
    } catch (error) {
      _loadError = error.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Announcement? find(int id) {
    for (final post in _announcements) {
      if (post.id == id) return post;
    }
    return null;
  }

  bool isSaved(int id) => _savedIds.contains(id);

  void toggleSaved(int id) {
    final post = find(id);
    if (post == null || post.isScheduled || post.isArchived) return;
    if (!_savedIds.remove(id)) _savedIds.add(id);
    notifyListeners();
  }

  Future<Announcement> createRemote({
    required String title,
    required String description,
    required AnnouncementAudience audience,
    DateTime? scheduledFor,
  }) async {
    _validateSchedule(scheduledFor);
    final now = _now();
    final draft = Announcement(
      id: _nextId++,
      title: title.trim(),
      description: description.trim(),
      audience: audience,
      createdAt: now,
      scheduledFor: scheduledFor,
      publishedAt: scheduledFor == null ? now : null,
    );
    final key = await _api.createAnnouncement(draft);
    final saved = _copy(draft, firebaseKey: key);
    _announcements.add(saved);
    _scheduleNextPublication();
    notifyListeners();
    return saved;
  }

  Future<bool> updateRemote({
    required int id,
    required String title,
    required String description,
    required AnnouncementAudience audience,
    DateTime? scheduledFor,
  }) async {
    final index = _announcements.indexWhere((post) => post.id == id);
    if (index == -1 || _announcements[index].isArchived) return false;
    _validateSchedule(scheduledFor);
    final previous = _announcements[index];
    final updated = Announcement(
      id: id,
      firebaseKey: previous.firebaseKey,
      title: title.trim(),
      description: description.trim(),
      audience: audience,
      createdAt: previous.createdAt,
      updatedAt: _now(),
      scheduledFor: scheduledFor,
      publishedAt: scheduledFor != null
          ? null
          : previous.isScheduled
          ? _now()
          : previous.publishedAt ?? previous.createdAt,
    );
    await _api.updateAnnouncement(updated);
    _announcements[index] = updated;
    if (scheduledFor != null) {
      _savedIds.remove(id);
      _readNotificationIds.remove(id);
      _clearedNotificationIds.remove(id);
    }
    _scheduleNextPublication();
    notifyListeners();
    return true;
  }

  Future<void> deleteRemote(int id) async {
    final post = find(id);
    if (post == null) return;
    await _api.deleteAnnouncement(post.firebaseKey ?? '$id');
    _announcements.removeWhere((item) => item.id == id);
    _savedIds.remove(id);
    _readNotificationIds.remove(id);
    _clearedNotificationIds.remove(id);
    _scheduleNextPublication();
    notifyListeners();
  }

  Future<bool> archiveRemote(int id) => _changeArchiveState(id, archive: true);
  Future<bool> restoreRemote(int id) => _changeArchiveState(id, archive: false);

  // These local methods preserve the original demo-store API for existing tests.
  // The admin interface uses the Remote variants above.
  Announcement create({
    required String title,
    required String description,
    required AnnouncementAudience audience,
    DateTime? scheduledFor,
  }) {
    _validateSchedule(scheduledFor);
    final now = _now();
    final post = Announcement(
      id: _nextId++,
      title: title.trim(),
      description: description.trim(),
      audience: audience,
      createdAt: now,
      scheduledFor: scheduledFor,
      publishedAt: scheduledFor == null ? now : null,
    );
    _announcements.add(post);
    _scheduleNextPublication();
    notifyListeners();
    return post;
  }

  bool update({
    required int id,
    required String title,
    required String description,
    required AnnouncementAudience audience,
    DateTime? scheduledFor,
  }) {
    final index = _announcements.indexWhere((post) => post.id == id);
    if (index == -1 || _announcements[index].isArchived) return false;
    _validateSchedule(scheduledFor);
    final previous = _announcements[index];
    _announcements[index] = Announcement(
      id: id,
      firebaseKey: previous.firebaseKey,
      title: title.trim(),
      description: description.trim(),
      audience: audience,
      createdAt: previous.createdAt,
      updatedAt: _now(),
      scheduledFor: scheduledFor,
      publishedAt: scheduledFor != null
          ? null
          : previous.isScheduled
          ? _now()
          : previous.publishedAt ?? previous.createdAt,
    );
    if (scheduledFor != null) {
      _savedIds.remove(id);
      _readNotificationIds.remove(id);
      _clearedNotificationIds.remove(id);
    }
    _scheduleNextPublication();
    notifyListeners();
    return true;
  }

  void delete(int id) {
    _announcements.removeWhere((post) => post.id == id);
    _savedIds.remove(id);
    _readNotificationIds.remove(id);
    _clearedNotificationIds.remove(id);
    _scheduleNextPublication();
    notifyListeners();
  }

  bool archive(int id) => _changeArchiveStateLocal(id, archive: true);
  bool restore(int id) => _changeArchiveStateLocal(id, archive: false);

  bool _changeArchiveStateLocal(int id, {required bool archive}) {
    final index = _announcements.indexWhere((post) => post.id == id);
    if (index == -1) return false;
    final previous = _announcements[index];
    if (previous.isArchived == archive) return false;
    _announcements[index] = Announcement(
      id: previous.id,
      firebaseKey: previous.firebaseKey,
      title: previous.title,
      description: previous.description,
      audience: previous.audience,
      createdAt: previous.createdAt,
      updatedAt: previous.updatedAt,
      publishedAt: archive
          ? previous.publishedAt ??
                (previous.isScheduled ? null : previous.createdAt)
          : previous.publishedAt ?? _now(),
      archivedAt: archive ? _now() : null,
    );
    _scheduleNextPublication();
    notifyListeners();
    return true;
  }

  Future<bool> _changeArchiveState(int id, {required bool archive}) async {
    final index = _announcements.indexWhere((post) => post.id == id);
    if (index == -1) return false;
    final previous = _announcements[index];
    if (previous.isArchived == archive) return false;
    final updated = Announcement(
      id: previous.id,
      firebaseKey: previous.firebaseKey,
      title: previous.title,
      description: previous.description,
      audience: previous.audience,
      createdAt: previous.createdAt,
      updatedAt: _now(),
      publishedAt: archive
          ? previous.publishedAt ??
                (previous.isScheduled ? null : previous.createdAt)
          : previous.publishedAt ?? _now(),
      archivedAt: archive ? _now() : null,
    );
    await _api.updateAnnouncement(updated);
    _announcements[index] = updated;
    _scheduleNextPublication();
    notifyListeners();
    return true;
  }

  void _validateSchedule(DateTime? scheduledFor) {
    if (scheduledFor != null && !scheduledFor.isAfter(_now())) {
      throw ArgumentError('Choose a future date and time.');
    }
  }

  Future<void> _publishDue() async {
    final now = _now();
    for (var index = 0; index < _announcements.length; index++) {
      final post = _announcements[index];
      if (post.isArchived ||
          post.scheduledFor == null ||
          post.scheduledFor!.isAfter(now)) {
        continue;
      }
      final published = Announcement(
        id: post.id,
        firebaseKey: post.firebaseKey,
        title: post.title,
        description: post.description,
        audience: post.audience,
        createdAt: post.createdAt,
        updatedAt: post.updatedAt,
        publishedAt: post.scheduledFor,
      );
      if (post.firebaseKey != null) await _api.updateAnnouncement(published);
      _announcements[index] = published;
    }
  }

  void _scheduleNextPublication() {
    _publicationTimer?.cancel();
    final pending = scheduledAnnouncements;
    if (pending.isEmpty) return;
    final delay = pending.first.scheduledFor!.difference(_now());
    _publicationTimer = Timer(
      delay.isNegative ? Duration.zero : delay,
      () async {
        await _publishDue();
        _scheduleNextPublication();
        notifyListeners();
      },
    );
  }

  Announcement _copy(Announcement post, {String? firebaseKey}) => Announcement(
    id: post.id,
    firebaseKey: firebaseKey ?? post.firebaseKey,
    title: post.title,
    description: post.description,
    audience: post.audience,
    createdAt: post.createdAt,
    updatedAt: post.updatedAt,
    scheduledFor: post.scheduledFor,
    publishedAt: post.publishedAt,
    archivedAt: post.archivedAt,
  );

  @override
  void dispose() {
    _publicationTimer?.cancel();
    _api.close();
    super.dispose();
  }
}
