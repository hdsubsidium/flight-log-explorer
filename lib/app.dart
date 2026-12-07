import 'package:material_ui/material_ui.dart';

import 'data/bundled_flight_logs.dart';
import 'domain/flight_log.dart';
import 'ui/dashboard_screen.dart';
import 'ui/theme.dart';

/// Offline viewer for bundled, simulated flight logs.
class FlightLogExplorerApp extends StatelessWidget {
  const FlightLogExplorerApp({super.key, this.loader});

  /// Override for tests; defaults to the bundled asset loader.
  final Future<BundledFlightLogBundle> Function()? loader;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flight Log Explorer',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: FlightLogBootstrap(loader: loader),
    );
  }
}

class FlightLogBootstrap extends StatefulWidget {
  const FlightLogBootstrap({super.key, this.loader});

  final Future<BundledFlightLogBundle> Function()? loader;

  @override
  State<FlightLogBootstrap> createState() => _FlightLogBootstrapState();
}

class _FlightLogBootstrapState extends State<FlightLogBootstrap> {
  late Future<BundledFlightLogBundle> _future;

  @override
  void initState() {
    super.initState();
    _future = (widget.loader ?? BundledFlightLogs.load)();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<BundledFlightLogBundle>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _MessageScreen(
            title: 'SAMPLE LOGS UNAVAILABLE',
            message: '${snapshot.error}',
          );
        }
        if (!snapshot.hasData) {
          return const _LoadingScreen();
        }
        final bundle = snapshot.data!;
        if (bundle.isEmpty) {
          return _MessageScreen(
            title: 'NO USABLE SAMPLE LOGS',
            message: bundle.failures.map((f) => f.toString()).join('\n'),
          );
        }
        return DashboardScreen(
          logs: bundle.logs,
          loadFailures: bundle.failures,
          initialIndex: resolveInitialLogIndex(bundle.logs, Uri.base),
        );
      },
    );
  }
}

/// Supports deep links such as `?log=ridge_inspection` or `?log=degraded_link`
/// so a specific recording can be shared straight into the dashboard.
int resolveInitialLogIndex(List<FlightLog> logs, Uri uri) {
  final requested = uri.queryParameters['log'];
  if (requested == null || requested.trim().isEmpty) return 0;
  final needle = requested
      .trim()
      .toLowerCase()
      .replaceAll('-', '_')
      .replaceAll(' ', '_');
  for (var i = 0; i < logs.length; i++) {
    final name = logs[i].name.toLowerCase().replaceAll(' ', '_');
    final file = logs[i].source
        .split('/')
        .last
        .replaceAll('.csv', '')
        .toLowerCase();
    if (name == needle || file == needle) return i;
  }
  return 0;
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'FLIGHT LOG EXPLORER',
              style: TextStyle(
                color: AppColors.text,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                letterSpacing: 2.4,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'LOADING BUNDLED TELEMETRY',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 9.5,
                letterSpacing: 1.2,
              ),
            ),
            SizedBox(height: 22),
            SizedBox(
              width: 180,
              child: LinearProgressIndicator(
                minHeight: 2,
                backgroundColor: AppColors.border,
                color: AppColors.altitude,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageScreen extends StatelessWidget {
  const _MessageScreen({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.satellite_alt_rounded,
                size: 28,
                color: AppColors.critical,
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.8,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: monoText(
                  size: 10.5,
                  color: AppColors.muted,
                ).copyWith(height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
