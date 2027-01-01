import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'features/scanner/plate_reader.dart';

void main() => runApp(
  MaterialApp(
    title: 'PlateExplorer',
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(),
    home: const ScannerPage(),
  ),
);

class ScannerPage extends StatefulWidget {
  const ScannerPage({super.key});
  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> with WidgetsBindingObserver {
  static const channel = MethodChannel('plate_explorer/camera');
  PlateReader reader = PlateReader();
  bool active = false, busy = false, foreground = true;
  int? viewId;
  String? error, last;
  String status = 'Rikta kameran mot en svensk skylt';

  @override
  void initState() {
    super.initState();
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
    reader = PlateReader();
    viewId = null;
    status = 'Rikta kameran mot en svensk skylt';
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
        if (!active) {
          error = 'Tillåt kamera i appens inställningar och försök igen.';
        }
      });
    } on PlatformException {
      if (mounted) {
        setState(() => error = 'Kunde inte begära kamerabehörighet.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> onEvent(MethodCall call) async {
    final data = call.arguments as Map;
    if (!mounted ||
        !foreground ||
        !active ||
        viewId == null ||
        data['id'] != viewId) {
      return;
    }
    if (call.method == 'failure') {
      setState(() {
        active = false;
        error = data['message'] as String;
        resetStream();
      });
      return;
    }
    if (call.method != 'frame') return;
    final plates = reader.accept(
      (data['lines'] as List).cast<String>(),
      data['ms'] as int,
    );
    final hits = reader.progress;
    final label = hits >= PlateReader.requiredHits
        ? 'Bekräftad i tre bildrutor'
        : hits > 0
        ? 'Kontrollerar skylt · $hits/3'
        : data['detected'] == true
        ? 'Skylt hittad · försöker läsa numret'
        : 'Söker efter ABC 123 eller ABC 12X';
    if (plates.isNotEmpty || status != label) {
      setState(() {
        status = label;
        if (plates.isNotEmpty) last = plates.join('  ·  ');
      });
    }
  }

  @override
  void dispose() {
    channel.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const mint = Color(0xff64e5bd);
    return Scaffold(
      backgroundColor: const Color(0xff0e1821),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'PlateExplorer',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    active ? 'SKANNAR' : 'PAUS',
                    style: const TextStyle(color: mint, letterSpacing: 1.2),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ColoredBox(
                color: Colors.black,
                child: SizedBox.expand(
                  child: active && foreground
                      ? AndroidView(
                          viewType: 'plate_explorer/camera',
                          onPlatformViewCreated: (id) {
                            viewId = id;
                          },
                        )
                      : Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              error ?? 'Bakre kamera · lokal avläsning\nInga bilder sparas',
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
                  const Text(
                    'Senast bekräftad',
                    style: TextStyle(color: Colors.white70),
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
                  Text(
                    active ? status : 'Testa med en stillastående skylt',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: mint,
                        foregroundColor: Colors.black,
                      ),
                      onPressed: busy
                          ? null
                          : active
                          ? () => setState(() {
                              active = false;
                              resetStream();
                            })
                          : start,
                      child: Text(active ? 'Pausa kameran' : 'Starta kameran'),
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
