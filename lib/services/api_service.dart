import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:developer' as dev;

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../models/delivery.dart';
import '../models/incoming_order.dart';
import '../models/onboarding.dart';

/// Thrown for anything the rider needs told about.
///
/// [message] is always safe to put on screen: it is either the server's own
/// wording or a sentence written here. The raw body never reaches it --
/// showing a rider a JSON blob at the roadside is useless to them and makes
/// a handled problem look like a crash.
class ApiException implements Exception {
  final String message;
  final int? statusCode;

  /// True when another rider got the job first. The pool screen treats this
  /// as an ordinary outcome rather than an error.
  bool get isTaken => statusCode == 409;

  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ApiService {
  ApiService._();
  static final ApiService instance = ApiService._();

  static const _tokenKey = 'ryda_token';
  static const _refreshKey = 'ryda_refresh';
  static const _nameKey = 'ryda_name';

  String? _token;

  /// One refresh at a time, shared by every caller that hit 401 on the
  /// same dead token.
  Future<bool>? _refreshing;

  Future<String?> get token async {
    if (_token != null) return _token;
    final prefs = await SharedPreferences.getInstance();
    return _token = prefs.getString(_tokenKey);
  }

  Future<bool> get isSignedIn async => (await token)?.isNotEmpty == true;

  Future<void> _store(String token, String name,
      {String? refreshToken}) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    await prefs.setString(_nameKey, name);
    // Kept so an expired access token can be renewed in the background.
    // Sign-in used to drop this on the floor, which made every session end
    // hard the moment the access token aged out -- the rider was bounced to
    // the login screen with no way to avoid it.
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await prefs.setString(_refreshKey, refreshToken);
    }
  }

  Future<void> signOut() async {
    _token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_refreshKey);
    await prefs.remove(_nameKey);
  }

  /// Exchange the refresh token for a new access token.
  ///
  /// Returns false when there is nothing to renew with, or the refresh
  /// token has expired too -- then the rider really does have to sign in.
  Future<bool> _refresh() async {
    final prefs = await SharedPreferences.getInstance();
    final refresh = prefs.getString(_refreshKey) ?? '';
    if (refresh.isEmpty) return false;
    try {
      final res = await http
          .post(_url('token/refresh'),
              headers: const {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
              body: jsonEncode({'refresh': refresh}))
          .timeout(AppConfig.requestTimeout);
      if (res.statusCode != 200) return false;
      final body = jsonDecode(res.body);
      if (body is! Map) return false;
      final token = (body['access'] ?? body['access_token'] ?? '').toString();
      if (token.isEmpty) return false;
      _token = token;
      await prefs.setString(_tokenKey, token);
      return true;
    } catch (_) {
      return false;
    }
  }

  Uri _url(String path) => Uri.parse('${AppConfig.baseUrl}/$path');

  Future<Map<String, String>> _headers({bool auth = true}) async {
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final t = auth ? await token : null;
    return {
      ...headers,
      if (t != null) 'Authorization': 'Bearer $t',
    };
  }

  /// Turns a response into data, or throws something sayable.
  dynamic _unwrap(http.Response response) {
    Map<String, dynamic>? body;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) body = decoded;
    } catch (_) {
      // An HTML error page or a proxy message. Never shown to the rider.
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body?['data'];
    }

    // The backend phrases its own errors for people; prefer them.
    final serverMessage = body?['message'];
    if (serverMessage is String && serverMessage.trim().isNotEmpty) {
      throw ApiException(serverMessage.trim(),
          statusCode: response.statusCode);
    }
    throw ApiException(_forStatus(response.statusCode),
        statusCode: response.statusCode);
  }

  String _forStatus(int status) {
    switch (status) {
      case 400:
        return 'Something about that request was not right. Please try again.';
      case 401:
        return 'Your session has expired. Please sign in again.';
      case 403:
        return 'This account is not set up as a rider.';
      case 404:
        return "We couldn't find that delivery.";
      case 409:
        return 'Another rider has already taken this delivery.';
      case 429:
        return 'Too many attempts. Wait a moment and try again.';
      default:
        if (status >= 500) {
          return "We're having trouble on our end. Please try again shortly.";
        }
        return 'Something went wrong. Please try again.';
    }
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
    bool retrying = false,
  }) async {
    final uri = _url(path);
    try {
      final headers = await _headers(auth: auth);
      late http.Response response;
      switch (method) {
        case 'GET':
          response = await http
              .get(uri, headers: headers)
              .timeout(AppConfig.requestTimeout);
          break;
        default:
          response = await http
              .post(uri, headers: headers, body: jsonEncode(body ?? {}))
              .timeout(AppConfig.requestTimeout);
      }
      // An expired token is routine and the refresh token exists to fix it
      // without sending the rider back to a login screen mid-shift.
      if (response.statusCode == 401 && auth && !retrying) {
        final renewed = await (_refreshing ??= _refresh());
        _refreshing = null;
        if (renewed) {
          return _send(method, path, body: body, auth: auth, retrying: true);
        }
      }
      return _unwrap(response);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
          'That took too long. Check your connection and try again.');
    } catch (e) {
      dev.log('$method $uri failed: $e', name: 'ApiService');
      throw const ApiException(
          'No connection. Check your network and try again.');
    }
  }

  /// Multipart upload. Kept separate from [_send] because that one
  /// JSON-encodes its body, and a document is a file.
  Future<dynamic> _upload(String path, String kind, File file) async {
    final uri = _url(path);
    try {
      final request = http.MultipartRequest('POST', uri)
        ..fields['kind'] = kind
        ..files.add(await http.MultipartFile.fromPath('file', file.path));
      final token = await this.token;
      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      request.headers['Accept'] = 'application/json';
      final streamed = await request.send()
          .timeout(AppConfig.uploadTimeout);
      return _unwrap(await http.Response.fromStream(streamed));
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
          'The upload timed out. Try again on a better connection.');
    } catch (e) {
      dev.log('upload $uri failed: $e', name: 'ApiService');
      throw const ApiException('Could not upload that file.');
    }
  }

  // ── Onboarding ────────────────────────────────────────────────────────

  /// Create a rider account. Admins can also create one; both land in the
  /// same draft application, so there is a single review flow.
  ///
  /// Returns whether the verification code actually went out. The account
  /// is created either way, so a failed send is not an error -- but the
  /// rider needs to know to resend rather than sit waiting for a mail
  /// that is not coming.
  Future<bool> register({
    required String firstname,
    required String lastname,
    required String email,
    required String phone,
    required String password,
  }) async {
    final data = await _send('POST', 'rider/register', auth: false, body: {
      'firstname': firstname.trim(),
      'lastname': lastname.trim(),
      'email': email.trim(),
      'phone_number': phone.trim(),
      'password': password,
    });
    if (data is Map && data['otp_delivered'] == false) return false;
    return true;
  }

  /// Confirm the address the code was sent to.
  ///
  /// Registration leaves the account inactive, so this is not optional --
  /// without it the rider cannot sign in at all.
  Future<void> verifyEmail(String email, String otp) async {
    await _send('POST', 'validate-otp', auth: false, body: {
      'email': email.trim(),
      'otp': otp.trim(),
    });
  }

  /// Send the sign-up code again.
  Future<void> resendVerificationCode(String email) async {
    await _send('POST', 'resend-otp', auth: false,
        body: {'email': email.trim()});
  }

  /// States a rider can pick from. Public: needed before sign-in too.
  Future<List<GeoOption>> states() async {
    final data = await _send('GET', 'states', auth: false);
    return _options(data);
  }

  /// LGAs within one state.
  Future<List<GeoOption>> lgas(int stateId) async {
    final data = await _send('GET', 'lgas?state=$stateId', auth: false);
    return _options(data);
  }

  List<GeoOption> _options(dynamic data) {
    final list = data is List ? data : (data is Map ? data['data'] : null);
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => GeoOption.fromJson(e.cast<String, dynamic>()))
        .where((o) => o.id != 0)
        .toList();
  }

  Future<OnboardingStatus> onboardingStatus() async {
    final data = await _send('GET', 'rider/onboarding');
    return OnboardingStatus.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<OnboardingStatus> saveOnboardingDetails(
      Map<String, dynamic> details) async {
    final data =
        await _send('POST', 'rider/onboarding/details', body: details);
    return OnboardingStatus.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<OnboardingStatus> uploadDocument(String kind, File file) async {
    final data = await _upload('rider/onboarding/documents', kind, file);
    return OnboardingStatus.fromJson((data as Map).cast<String, dynamic>());
  }

  /// Drop one file from a multi-file credential.
  Future<OnboardingStatus> removeDocument(int documentId) async {
    final data = await _send(
        'POST', 'rider/onboarding/documents/$documentId/remove');
    return OnboardingStatus.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<OnboardingStatus> submitApplication() async {
    final data = await _send('POST', 'rider/onboarding/submit');
    return OnboardingStatus.fromJson((data as Map).cast<String, dynamic>());
  }

  // ── Auth ──────────────────────────────────────────────────────────────

  Future<RiderProfile> signIn(String email, String password) async {
    final data = await _send('POST', 'login',
        body: {'email': email.trim(), 'password': password}, auth: false);
    final map = (data as Map).cast<String, dynamic>();

    // Must match Roles.RIDER on the backend. 'logistics' is the DISPATCH
    // MANAGER, who runs the desk in the dashboard and has no rider profile
    // -- letting them in here would strand them on an app with nothing in
    // it, and every call would come back 403.
    final role = (map['role'] ?? '').toString();
    if (role != 'rider') {
      throw ApiException(role == 'logistics'
          ? 'That is a logistics manager account. Riders sign in here; '
              'managers use the dashboard.'
          : 'This account is not a rider account. Contact the logistics '
              'team to have one set up.');
    }

    final token = (map['access_token'] ?? map['token'] ?? '').toString();
    if (token.isEmpty) {
      throw const ApiException('Sign-in failed. Please try again.');
    }
    await _store(token, (map['name'] ?? '').toString(),
        refreshToken: (map['refresh_token'] ?? map['refresh'] ?? '')
            .toString());

    return RiderProfile(
      name: (map['name'] ?? '').toString(),
      phoneNumber: map['phone_number'] as String?,
      email: (map['email'] ?? '').toString(),
      // The real values arrive from rider/me; these are placeholders until
      // that first call returns.
      isVerified: false,
      isOnline: false,
      vehicleType: 'motorcycle',
    );
  }

  /// Hands the device's push token to the backend, which stores it on the
  /// user row and sends to it from notify().
  Future<void> registerPushToken(String token) async {
    await _send('POST', 'fcm-token', body: {'token': token});
  }

  // ── Rider state ───────────────────────────────────────────────────────

  Future<RiderSnapshot> me() async {
    final data = await _send('GET', 'rider/me');
    return RiderSnapshot.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<RiderProfile> setOnline(bool online) async {
    final data = await _send('POST', 'rider/online', body: {'online': online});
    return RiderProfile.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<void> sendLocation(double latitude, double longitude,
      {double? accuracyMetres, double? speedKph}) async {
    await _send('POST', 'rider/location', body: {
      'latitude': latitude,
      'longitude': longitude,
      // Null-aware map entries: omitted entirely when the device gives us
      // no reading, rather than sent as null.
      'accuracy_meters': ?accuracyMetres,
      'speed_kph': ?speedKph,
    });
  }

  // ── Jobs ──────────────────────────────────────────────────────────────

  /// The pool, plus the reason it is empty when it is.
  Future<({List<Delivery> items, String? reason})> pool() async {
    final data = await _send('GET', 'rider/deliveries/pool');
    final map = (data as Map).cast<String, dynamic>();
    final items = ((map['items'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Delivery.fromJson)
        .toList();
    return (items: items, reason: map['reason'] as String?);
  }

  /// Orders coming down the pipeline that nobody can take yet.
  ///
  /// Unlike [pool] this never returns a "reason" -- the backend does not
  /// refuse it for offline or busy riders, because seeing what is coming is
  /// exactly what helps a rider decide to come online.
  Future<List<IncomingOrder>> incoming() async {
    final data = await _send('GET', 'rider/deliveries/incoming');
    final map = (data as Map).cast<String, dynamic>();
    return ((map['items'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(IncomingOrder.fromJson)
        .toList();
  }

  /// Hide one upcoming order from THIS rider's incoming list. Does not
  /// affect other riders, and does not stop it entering the pool.
  Future<void> passIncoming(int orderId) async {
    await _send('POST', 'rider/incoming/$orderId/pass');
  }

  Future<Delivery> accept(int deliveryId) async {
    final data =
        await _send('POST', 'rider/deliveries/$deliveryId/accept');
    return Delivery.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<Delivery?> active() async {
    final data = await _send('GET', 'rider/deliveries/active');
    if (data == null) return null;
    return Delivery.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<Delivery> confirmPickup(int deliveryId) async {
    final data =
        await _send('POST', 'rider/deliveries/$deliveryId/pickup');
    return Delivery.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<Delivery> confirmDelivery(int deliveryId, String code) async {
    final data = await _send(
        'POST', 'rider/deliveries/$deliveryId/delivered',
        body: {'code': code});
    return Delivery.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<Delivery> reportFailure(int deliveryId, String reason) async {
    final data = await _send('POST', 'rider/deliveries/$deliveryId/failed',
        body: {'reason': reason});
    return Delivery.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<List<Delivery>> history() async {
    final data = await _send('GET', 'rider/deliveries/history');
    return ((data as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Delivery.fromJson)
        .toList();
  }
}
