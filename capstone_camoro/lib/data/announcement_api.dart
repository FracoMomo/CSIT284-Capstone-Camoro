import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/announcement.dart';

class AnnouncementApi {
  AnnouncementApi({http.Client? client}) : _client = client ?? http.Client();

  static final _baseUri = Uri.https(
    'announcment-board-csit228-default-rtdb.asia-southeast1.firebasedatabase.app',
  );

  final http.Client _client;

  Uri _uri([String path = '']) =>
      _baseUri.replace(path: '/announcements$path.json');

  Future<List<Announcement>> fetchAnnouncements() async {
    final response = await _client.get(_uri());
    _checkResponse(response);
    if (response.body == 'null' || response.body.isEmpty) return [];
    final data = jsonDecode(response.body);
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Firebase announcements must be an object.');
    }
    return data.entries
        .where((entry) => entry.value is Map<String, dynamic>)
        .map(
          (entry) => Announcement.fromJson(
            entry.key,
            entry.value as Map<String, dynamic>,
          ),
        )
        .toList();
  }

  Future<String> createAnnouncement(Announcement announcement) async {
    final response = await _client.post(
      _uri(),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode(announcement.toJson()),
    );
    _checkResponse(response);
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final key = body['name'] as String?;
    if (key == null) {
      throw const FormatException(
        'Firebase did not return an announcement key.',
      );
    }
    return key;
  }

  Future<void> updateAnnouncement(Announcement announcement) async {
    final response = await _client.patch(
      _uri('/${announcement.firebaseKey ?? announcement.id}'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode(announcement.toJson()),
    );
    _checkResponse(response);
  }

  Future<void> deleteAnnouncement(String key) async {
    final response = await _client.delete(_uri('/$key'));
    _checkResponse(response);
  }

  void _checkResponse(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Firebase request failed (${response.statusCode}): ${response.body}',
      );
    }
  }

  void close() => _client.close();
}
