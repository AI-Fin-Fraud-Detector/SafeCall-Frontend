// lib/services/api_service.dart
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../config/api_config.dart';
import '../models/fraud_models.dart';
import '../models/login_models.dart';
import 'debug_logger.dart';

/// 後端 /api/chat/ 回傳的情緒分類值。
class Sentiment {
  Sentiment._();

  static const positive = 'positive';
  static const neutral = 'neutral';
  static const negative = 'negative';
}

class ChatResult {
  final Uint8List? audioBytes;
  final String text;
  final String conversationId;
  final String messageId;

  /// 這句回覆的情緒，值為 [Sentiment] 其中之一。
  ///
  /// null 表示後端沒給：分類服務未啟用、呼叫失敗，或 label 無法辨識。
  final String? sentiment;

  ChatResult({
    this.audioBytes,
    required this.text,
    required this.conversationId,
    required this.messageId,
    this.sentiment,
  });
}

/// 將後端的 label 對應到 [Sentiment]。
///
/// 後端不驗證 label 內容，實際字串由外部分類服務決定，因此採寬鬆比對並記錄原值。
/// 無法辨識時回 null。
String? _readSentiment(String? raw) {
  if (raw == null || raw.trim().isEmpty) {
    DebugLogger.I.log('[Chat] 無情緒分類');
    return null;
  }

  final s = raw.trim().toLowerCase();
  DebugLogger.I.log('[Chat] sentiment=$raw');

  if (s.contains('pos') || s.contains('正面') || s.contains('正向')) {
    return Sentiment.positive;
  }
  if (s.contains('neg') || s.contains('負面') || s.contains('負向')) {
    return Sentiment.negative;
  }
  if (s.contains('neu') || s.contains('中立') || s.contains('中性')) {
    return Sentiment.neutral;
  }

  DebugLogger.I.log('[Chat] 無法辨識的 sentiment：$raw');
  return null;
}

class ApiService {
  ApiService() {
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConfig.baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 60),
        headers: {'Content-Type': 'application/json'},
        validateStatus: (s) => s != null && s < 500,
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final skipAuth = options.extra['skipAuth'] == true;

          if (!skipAuth && _accessToken != null && _accessToken!.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $_accessToken';
          }
          options.headers[ApiConfig.installationIdHeader] =
              ApiConfig.defaultInstallationId;

          handler.next(options);
        },
      ),
    );
  }

  late final Dio _dio;

  /// 供其他 service 共用同一個帶 auth interceptor 的 Dio instance
  Dio get dio => _dio;

  String? _accessToken;

  void setAccessToken(String? token) {
    _accessToken = token;
  }

  /// 登入：成功回傳 LoginResponse，失敗丟 Exception
  /// 後端 /api/auth/login 使用 JSON body（email + password），僅回傳 access_token。
  /// 需再呼叫 /api/auth/status 取得 uuid / name / email / phone_number。
  Future<LoginResponse> login(LoginRequest req) async {
    if (ApiConfig.mockLogin) return _mockLogin(req);

    DebugLogger.I.log('[API] POST ${_dio.options.baseUrl}${ApiConfig.loginPath}');

    // Step 1: 取得 access_token（JSON body）
    final loginResp = await _dio.post(
      ApiConfig.loginPath,
      data: {
        'email': req.email,
        'password': req.password,
      },
      options: Options(extra: const {'skipAuth': true}),
    );

    if (loginResp.statusCode != 200) {
      final body = loginResp.data is String
          ? loginResp.data
          : jsonEncode(loginResp.data);
      throw Exception('Login failed (${loginResp.statusCode}) $body');
    }

    final accessToken =
        (loginResp.data as Map)['access_token'] as String;

    // Step 2: 注入 token，讓下一個請求帶上 Authorization header
    setAccessToken(accessToken);

    // Step 3: 取得使用者資訊（uuid / name / email / phone_number）
    DebugLogger.I.log('[API] GET ${_dio.options.baseUrl}${ApiConfig.statusPath}');
    final statusResp = await _dio.get(ApiConfig.statusPath);

    if (statusResp.statusCode != 200) {
      throw Exception(
          'Failed to get user info (${statusResp.statusCode})');
    }

    final info = Map<String, dynamic>.from(statusResp.data as Map);
    return LoginResponse(
      accessToken: accessToken,
      uuid: info['uuid'] as String,
      name: info['name'] as String? ?? '',
      email: info['email'] as String,
      phoneNumber: info['phone_number'] as String? ?? '',
    );
  }

  Future<LoginResponse> _mockLogin(LoginRequest req) async {
    await Future.delayed(ApiConfig.mockDelay);
    return LoginResponse(
      accessToken: 'dev-token-${DateTime.now().millisecondsSinceEpoch}',
      uuid: 'u-mock',
      name: 'Mock User',
      email: req.email.isEmpty ? 'guest@example.com' : req.email,
      phoneNumber: '',
    );
  }

  /// Butler chat：傳文字 → 回傳 MP3 bytes + 文字
  Future<ChatResult> sendChat({
    required String prompt,
    String? conversationId,
  }) async {
    final resp = await _dio.post(
      ApiConfig.chatPath,
      data: {
        'prompt': prompt,
        'initiate_conversation': conversationId == null,
      },
      options: Options(responseType: ResponseType.bytes),
    );

    if (resp.statusCode != 200) {
      throw Exception('Chat failed (${resp.statusCode})');
    }

    final contentType = resp.headers.value('content-type') ?? '';
    if (contentType.contains('audio')) {
      final rawText = resp.headers.value('x-response-text') ?? '';
      final text = Uri.decodeComponent(rawText);
      return ChatResult(
        audioBytes: Uint8List.fromList(resp.data as List<int>),
        text: text,
        conversationId: resp.headers.value('x-conversation-id') ?? '',
        messageId: resp.headers.value('x-message-id') ?? '',
        sentiment: _readSentiment(resp.headers.value('x-sentiment-label')),
      );
    }

    // TTS 失敗 fallback → JSON
    final json = jsonDecode(
      utf8.decode(resp.data as List<int>),
    ) as Map<String, dynamic>;
    return ChatResult(
      audioBytes: null,
      text: json['message'] as String? ?? '',
      conversationId: json['conversation_id'] as String? ?? '',
      messageId: json['message_id'] as String? ?? '',
      sentiment: _readSentiment(
        (json['sentiment'] as Map?)?['label'] as String?,
      ),
    );
  }

  /// 詐騙偵測對話：傳文字 → 回傳 AI 回覆 + SSCI 分數
  Future<FraudResult> sendFraud({
    required String prompt,
    required String phoneNumber,
    bool isFirst = false,
  }) async {
    final resp = await _dio.post(
      '${ApiConfig.fraudPath}?text_only=true',
      data: {
        'prompt': prompt,
        'phone_number': phoneNumber,
        'initiate_conversation': isFirst,
      },
    );

    if (resp.statusCode != 200) {
      throw Exception('Fraud chat failed (${resp.statusCode})');
    }

    return FraudResult.fromJson(resp.data as Map<String, dynamic>);
  }

  /// FCM token 註冊：登入後呼叫，讓後端可以發推播
  /// zh-TW / en language mode stored on the server (users.language_mode).
  Future<String> getLanguageMode() async {
    final resp = await _dio.get('/api/auth/language');
    if (resp.statusCode != 200) {
      throw Exception('Failed to load language mode (${resp.statusCode})');
    }
    return (resp.data as Map)['language_mode'] as String? ?? 'en';
  }

  Future<String> setLanguageMode(String mode) async {
    final resp = await _dio.put('/api/auth/language', data: {'language_mode': mode});
    if (resp.statusCode != 200) {
      throw Exception('Failed to set language mode (${resp.statusCode})');
    }
    return (resp.data as Map)['language_mode'] as String? ?? mode;
  }

  Future<void> registerFcmToken(String fcmToken) async {
    DebugLogger.I.log('subscribe/kebbi → token=${fcmToken.substring(0, 20)}...');
    try {
      final resp = await _dio.post(
        ApiConfig.pushSubscribePath,
        data: {
          'platform': 'fcm',
          'fcm_token': fcmToken,
        },
      );
      DebugLogger.I.log('[API] FCM token registered');
      DebugLogger.I.log('subscribe/kebbi ← ${resp.statusCode} ${resp.data}');
    } catch (e) {
      DebugLogger.I.log('[API] FCM token registration failed: $e');
      DebugLogger.I.log('subscribe/kebbi ERROR: $e');
    }
  }

  /// Food recognition：上傳圖片 → 回傳 detect_url
  Future<String> uploadFoodImage(XFile file) async {
    final bytes = await file.readAsBytes();
    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(
        bytes,
        filename: file.name.isNotEmpty ? file.name : 'photo.jpg',
      ),
    });

    final resp = await _dio.post(ApiConfig.foodRecognitionPath, data: formData);

    if (resp.statusCode != 200) {
      throw Exception('Food recognition failed (${resp.statusCode})');
    }

    final map = Map<String, dynamic>.from(resp.data as Map);

    // Backend signals explicit failure
    if (map.containsKey('error')) {
      throw Exception('Food recognition unavailable. Please try again later.');
    }

    final url = map['detect_url'] as String? ?? '';

    // food_service fallback — external Flask API failed (e.g. DB error)
    if (url.isEmpty || url == 'https://food.bestweiwei.dpdns.org') {
      throw Exception(
          'Food recognition failed. Please try a clearer photo or check service status.');
    }

    return url;
  }

  Future<void> answerCall() async {
    try {
      await _dio.post('/api/fraud/answer-call');
    } catch (_) {}
  }

  /// Fetch the edge WebRTC SDP offer, or null if it isn't ready yet.
  Future<String?> getWebrtcOffer() async {
    try {
      final resp = await _dio.get('/api/fraud/webrtc/offer');
      if (resp.statusCode == 200 && resp.data is Map) {
        final m = resp.data as Map;
        if (m['status'] == 'ready') return m['sdp'] as String?;
      }
    } catch (e) {
      DebugLogger.I.log('[API] getWebrtcOffer failed: $e');
    }
    return null;
  }

  /// Send kebbi's WebRTC SDP answer to the fraud service (relayed to edge).
  Future<void> postWebrtcAnswer(String sdp) async {
    try {
      await _dio.post('/api/fraud/webrtc/answer', data: {'sdp': sdp});
    } catch (e) {
      DebugLogger.I.log('[API] postWebrtcAnswer failed: $e');
    }
  }

  Future<void> callEnd() async {
    try {
      await _dio.post('/api/fraud/call-end');
    } catch (_) {}
  }

  Future<void> hangup({required String callId}) async {
    try {
      await _dio.post(
        ApiConfig.hangupPath,
        data: {'call_id': callId},
      );
    } on DioException catch (e) {
      final data = e.response?.data;

      final msg = (data is Map && data['message'] != null)
          ? data['message'].toString()
          : 'Hangup failed';

      throw Exception(msg);
    } catch (e) {
      throw Exception(e.toString());
    }
  }
}
