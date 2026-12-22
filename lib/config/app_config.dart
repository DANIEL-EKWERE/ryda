/// Where the app points and how hard it tries.
class AppConfig {
  AppConfig._();

  /// Same backend as the customer and vendor apps -- the rider API lives
  /// under the existing `jaram` prefix rather than on its own service.
  static const String baseUrl = String.fromEnvironment(
    'JARA_API_BASE',
    defaultValue: 'https://api.jaramarket.com.ng/jaram',
  );

  static const Duration requestTimeout = Duration(seconds: 20);


  /// Document uploads carry a photo over a Nigerian mobile

  /// connection, so they need far longer than an API call. Failing

  /// a licence upload at 20 seconds would be a dead end for the

  /// rider -- the screen they cannot get past.

  static const Duration uploadTimeout = Duration(seconds: 90);

  /// How often to report position while carrying a job.
  ///
  /// A compromise, not a default: continuous streaming drains a rider's
  /// battery over an eight-hour shift and burns mobile data they pay for,
  /// while a slower interval leaves the dashboard guessing. Tracking runs
  /// ONLY during an active delivery -- never while merely online.
  static const Duration locationInterval = Duration(seconds: 45);

  /// Don't bother reporting a move smaller than this; it's GPS jitter.
  static const int locationDistanceFilterMetres = 50;

  /// How often the pool refreshes while the rider is looking at it.
  static const Duration poolRefreshInterval = Duration(seconds: 15);
}
