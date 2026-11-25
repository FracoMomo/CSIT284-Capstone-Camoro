import 'package:flutter/foundation.dart';

import '../models/announcement.dart';

class NotificationPreferences extends ChangeNotifier {
  bool _enabled = false;
  final Set<AnnouncementAudience> _selectedAudiences = {};

  bool get enabled => _enabled;

  bool isSelected(AnnouncementAudience audience) =>
      _selectedAudiences.contains(audience);

  bool receives(AnnouncementAudience audience) =>
      _enabled &&
      (audience == AnnouncementAudience.everyone ||
          _selectedAudiences.contains(audience));

  Set<AnnouncementAudience> get selectedAudiences =>
      Set.unmodifiable(_selectedAudiences);

  void setEnabled(bool value) {
    if (_enabled == value) return;
    _enabled = value;
    notifyListeners();
  }

  void setAudience(AnnouncementAudience audience, bool value) {
    if (audience == AnnouncementAudience.everyone) {
      final changed = AnnouncementAudience.values
          .where((item) => item != AnnouncementAudience.everyone)
          .any((item) => _selectedAudiences.contains(item) != value);
      if (!changed) return;
      if (value) {
        _selectedAudiences.addAll(
          AnnouncementAudience.values.where(
            (item) => item != AnnouncementAudience.everyone,
          ),
        );
      } else {
        _selectedAudiences.clear();
      }
    } else {
      final changed = value
          ? _selectedAudiences.add(audience)
          : _selectedAudiences.remove(audience);
      if (!changed) return;
    }
    notifyListeners();
  }
}
