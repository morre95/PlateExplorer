import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'features/scanner/plate_reader.dart';
import 'features/settings/app_settings.dart';
import 'features/settings/settings_page.dart';
import 'l10n/app_localizations.dart';

const mint = Color(0xff64e5bd);
const background = Color(0xff0e1821);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await AppSettings.load(SharedPreferencesAsync());
  runApp(PlateExplorer(settings: settings));
}

class PlateExplorer extends StatelessWidget {
  const PlateExplorer({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) => MaterialApp(
      title: 'PlateExplorer',
      debugShowCheckedModeBanner: false,
      locale: settings.language.locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: background,
        colorScheme: const ColorScheme.dark(primary: mint, surface: background),
      ),
      home: ScannerPage(settings: settings),
    ),
  );
}

enum _ScannerError {
  permissionDenied,
  permissionFailed,
  camera,
  engine,
  analysis;

  String message(AppLocalizations strings) => switch (this) {
    permissionDenied => strings.permissionDenied,
    permissionFailed => strings.permissionFailed,
    camera => strings.cameraFailed,
    engine => strings.engineFailed,
    analysis => strings.analysisFailed,
  };
}

class ScannerPage extends StatefulWidget {
  const ScannerPage({super.key, required this.settings});
  final AppSettings settings;

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> with WidgetsBindingObserver {
  static const channel = MethodChannel('plate_explorer/camera');
  late PlateReader reader;
  bool active = false, busy = false, foreground = true, configuring = false;
  int? viewId;
  _ScannerError? error;
  String? last;
  bool? detected;
  String? rejection;

  bool get showCamera => active && foreground && !configuring;
  int get displayedHits => reader.progress.clamp(0, PlateReader.requiredHits);

  @override
  void initState() {
    super.initState();
    resetStream();
    WidgetsBinding.instance.addObserver(this);
    channel.setMethodCallHandler(onEvent);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (foreground == resumed) return;
    setState(() {
      foreground = resumed;
      if (!resumed) resetStream();
    });
  }

  void resetStream() {
    reader = PlateReader(
      mode: widget.settings.confirmation,
      extended: widget.settings.extended,
    );
    viewId = null;
    detected = null;
    rejection = null;
  }

  Future<void> openSettings() async {
    final previous = widget.settings.engine;
    final previousConfirmation = widget.settings.confirmation;
    final previousExtended = widget.settings.extended;
    // Dispose the platform view while settings are open. Frames from the old
    // session must never count towards a confirmation in the new session.
    setState(() {
      configuring = true;
      resetStream();
    });
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SettingsPage(settings: widget.settings),
      ),
    );
    if (!mounted) return;
    setState(() {
      configuring = false;
      resetStream();
      if (previous != widget.settings.engine ||
          previousConfirmation != widget.settings.confirmation ||
          previousExtended != widget.settings.extended) {
        last = null;
        error = null;
      }
    });
  }

  Future<void> start() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final granted = await channel.invokeMethod<bool>('requestCamera');
      if (!mounted) return;
      setState(() {
        active = granted == true;
        if (!active) error = _ScannerError.permissionDenied;
      });
    } on PlatformException {
      if (mounted) setState(() => error = _ScannerError.permissionFailed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> onEvent(MethodCall call) async {
    final data = call.arguments as Map;
    if (!mounted || !showCamera || viewId == null || data['id'] != viewId) {
      return;
    }
    if (call.method == 'failure') {
      setState(() {
        active = false;
        error = switch (data['code']) {
          'camera' => _ScannerError.camera,
          'engine' => _ScannerError.engine,
          _ => _ScannerError.analysis,
        };
        resetStream();
      });
      return;
    }
    if (call.method != 'frame') return;
    final previous = displayedHits;
    final ms = data['ms'] as int;
    final plates = reader.mode == ConfirmationMode.weighted
        ? reader.acceptFrame(
            (data['observations'] as List)
                .cast<Map>()
                .map(PlateObservation.fromMap)
                .toList(),
            ms,
          )
        : reader.accept((data['lines'] as List).cast<String>(), ms);
    final found = data['detected'] == true;
    final reason = data['rejection'] as String?;
    if (plates.isNotEmpty ||
        detected != found ||
        previous != displayedHits ||
        rejection != reason) {
      setState(() {
        detected = found;
        rejection = reason;
        if (plates.isNotEmpty) last = plates.join('  ·  ');
      });
    }
  }

  String status(AppLocalizations strings) {
    if (!active) return strings.tryStationary;
    if (detected == null) {
      return reader.extended ? strings.aimExtended : strings.aimCamera;
    }
    if (rejection == 'corners') return strings.cornersFailed;
    if (rejection == 'quality') return strings.qualityFailed;
    final hits = displayedHits;
    if (reader.mode == ConfirmationMode.weighted) {
      if (hits >= PlateReader.requiredHits) return strings.confirmedWeighted;
      if (hits > 0) return strings.voting(hits, PlateReader.requiredHits);
    }
    if (hits >= PlateReader.requiredHits) return strings.confirmed;
    if (hits > 0) return strings.checking(hits, PlateReader.requiredHits);
    if (detected!) return strings.detected;
    return reader.extended ? strings.searchingExtended : strings.searching;
  }

  @override
  void dispose() {
    channel.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'PlateExplorer',
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          widget.settings.engine.label(strings),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Text(
                          widget.settings.confirmation.label(strings),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: mint),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    active ? strings.scanning : strings.paused,
                    style: const TextStyle(color: mint, letterSpacing: 1.2),
                  ),
                  IconButton(
                    tooltip: strings.settings,
                    onPressed: busy || configuring ? null : openSettings,
                    icon: const Icon(Icons.settings_outlined),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ColoredBox(
                color: Colors.black,
                child: SizedBox.expand(
                  child: showCamera
                      ? AndroidView(
                          viewType: channel.name,
                          creationParams: widget.settings.engine.name,
                          creationParamsCodec: const StandardMessageCodec(),
                          onPlatformViewCreated: (id) {
                            if (mounted && showCamera) viewId = id;
                          },
                        )
                      : Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              error?.message(strings) ?? strings.cameraInfo,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(
                    strings.lastConfirmed,
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    child: Text(
                      last ?? '—',
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 3,
                      ),
                    ),
                  ),
                  Text(status(strings), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: mint,
                        foregroundColor: Colors.black,
                      ),
                      onPressed: busy || configuring
                          ? null
                          : active
                          ? () => setState(() {
                              active = false;
                              resetStream();
                            })
                          : start,
                      child: Text(
                        active ? strings.pauseCamera : strings.startCamera,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
