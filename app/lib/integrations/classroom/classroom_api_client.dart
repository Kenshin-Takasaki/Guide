import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../features/classroom/domain/classroom_assignment.dart';

/// Google Classroom API 通信エラー。
class ClassroomApiException implements Exception {
  const ClassroomApiException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Google Classroom API クライアントの抽象インターフェース（テスト差し替え用）。
abstract interface class ClassroomApiClient {
  Future<List<ClassroomRemotePayload>> fetchAllAssignments(String accessToken);
}

/// Google Classroom REST API v1 実装（読み取り専用）。
class HttpClassroomApiClient implements ClassroomApiClient {
  HttpClassroomApiClient({http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  final http.Client _http;
  static const _base = 'https://classroom.googleapis.com/v1';

  @override
  Future<List<ClassroomRemotePayload>> fetchAllAssignments(
    String accessToken,
  ) async {
    final headers = {'Authorization': 'Bearer $accessToken'};

    // 1. 参加中の授業を取得
    final courses = await _fetchActiveCourses(headers);
    final results = <ClassroomRemotePayload>[];

    // 2. 各授業の課題と自分の提出状態を取得
    for (final course in courses) {
      final courseId = course['id'] as String?;
      final courseName = (course['name'] as String?) ?? '無題の授業';
      if (courseId == null || courseId.isEmpty) continue;

      final works = await _fetchCourseWork(headers, courseId);
      if (works.isEmpty) continue;

      final submissionMap = await _fetchSubmissionStates(headers, courseId);

      for (final work in works) {
        final workId = work['id'] as String?;
        if (workId == null || workId.isEmpty) continue;
        final title = (work['title'] as String?) ?? '無題の課題';
        final description = (work['description'] as String?) ?? '';
        final url = (work['alternateLink'] as String?) ?? '';
        final dueDate = parseGoogleDueDate(
          work['dueDate'] as Map<String, dynamic>?,
          work['dueTime'] as Map<String, dynamic>?,
        );
        final subStatus = ClassroomSubmissionStatus.fromApi(
          submissionMap[workId],
        );

        results.add(
          ClassroomRemotePayload(
            courseId: courseId,
            courseName: courseName,
            workId: workId,
            title: title,
            description: description,
            dueDate: dueDate,
            url: url,
            submissionStatus: subStatus,
          ),
        );
      }
    }

    return results;
  }

  Future<List<Map<String, dynamic>>> _fetchActiveCourses(
    Map<String, String> headers,
  ) async {
    final list = <Map<String, dynamic>>[];
    String? pageToken;

    do {
      final uri = Uri.parse('$_base/courses').replace(
        queryParameters: {
          'courseStates': 'ACTIVE',
          'pageSize': '50',
          'pageToken': ?pageToken,
        },
      );
      final data = await _getJson(uri, headers);
      final courses = (data['courses'] as List<dynamic>?) ?? const [];
      for (final c in courses) {
        if (c is Map<String, dynamic>) list.add(c);
      }
      pageToken = data['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty);

    return list;
  }

  Future<List<Map<String, dynamic>>> _fetchCourseWork(
    Map<String, String> headers,
    String courseId,
  ) async {
    final list = <Map<String, dynamic>>[];
    String? pageToken;

    do {
      final uri = Uri.parse('$_base/courses/$courseId/courseWork').replace(
        queryParameters: {
          'pageSize': '50',
          'pageToken': ?pageToken,
        },
      );
      final data = await _getJson(uri, headers);
      final works = (data['courseWork'] as List<dynamic>?) ?? const [];
      for (final w in works) {
        if (w is Map<String, dynamic>) list.add(w);
      }
      pageToken = data['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty);

    return list;
  }

  Future<Map<String, String>> _fetchSubmissionStates(
    Map<String, String> headers,
    String courseId,
  ) async {
    final map = <String, String>{};
    String? pageToken;

    do {
      final uri = Uri.parse(
        '$_base/courses/$courseId/courseWork/-/studentSubmissions',
      ).replace(
        queryParameters: {
          'userId': 'me',
          'pageSize': '100',
          'pageToken': ?pageToken,
        },
      );
      final data = await _getJson(uri, headers);
      final subs = (data['studentSubmissions'] as List<dynamic>?) ?? const [];
      for (final s in subs) {
        if (s is Map<String, dynamic>) {
          final workId = s['courseWorkId'] as String?;
          final state = s['state'] as String?;
          if (workId != null && state != null) {
            map[workId] = state;
          }
        }
      }
      pageToken = data['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty);

    return map;
  }

  Future<Map<String, dynamic>> _getJson(
    Uri uri,
    Map<String, String> headers,
  ) async {
    try {
      final response = await _http.get(uri, headers: headers);
      if (response.statusCode == 401) {
        throw const ClassroomApiException(
          'Google アカウントの認証が切れています。もう一度接続してください。',
        );
      }
      if (response.statusCode == 403) {
        throw const ClassroomApiException(
          'Google Classroom へのアクセス権限がありません。学校アカウントの制限をご確認ください。',
        );
      }
      if (response.statusCode != 200) {
        throw ClassroomApiException(
          'Google Classroom から課題を取得できませんでした（HTTP ${response.statusCode}）。時間をおいて再度お試しください。',
        );
      }
      return jsonDecode(response.body) as Map<String, dynamic>;
    } on SocketException {
      throw const ClassroomApiException(
        'インターネットに接続できませんでした。接続状態を確認して再度お試しください。',
      );
    }
  }

  /// Google Classroom API の dueDate / dueTime（UTC）をローカル DateTime に変換する。
  static DateTime? parseGoogleDueDate(
    Map<String, dynamic>? dueDate,
    Map<String, dynamic>? dueTime,
  ) {
    if (dueDate == null) return null;
    final year = (dueDate['year'] as num?)?.toInt();
    final month = (dueDate['month'] as num?)?.toInt();
    final day = (dueDate['day'] as num?)?.toInt();
    if (year == null || month == null || day == null) return null;

    if (dueTime == null) {
      return DateTime(year, month, day, 23, 59);
    }
    final hours = (dueTime['hours'] as num?)?.toInt() ?? 23;
    final minutes = (dueTime['minutes'] as num?)?.toInt() ?? 59;
    return DateTime.utc(year, month, day, hours, minutes).toLocal();
  }
}
