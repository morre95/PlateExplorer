import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/app_localizations.dart';
import '../scanner/plate_reader.dart';

enum AppLanguage {
  system(null),
  sv(Locale('sv')),
  en(Locale('en'));

  const AppLanguage(this.locale);
  final Locale? locale;

  String label(AppLocalizations strings) => switch (this) {
    system => strings.systemLanguage,
    sv => 'Svenska',
    en => 'English',
  };
}

// The enabled names are also the IDs accepted by PlateScanner.create on Android.
enum ScannerEngine {
  mlKit,
  yoloMlKit,
  yoloFastPlate,
  yoloPerspective,
  custom,
  customOcr;

  bool get supportsVoting => this == yoloFastPlate || this == yoloPerspective;

  bool get available => this != custom && this != customOcr;

  String label(AppLocalizations strings) => switch (this) {
    mlKit => 'Google ML Kit',
    yoloMlKit => 'YOLO + Google ML Kit',
    yoloFastPlate => 'YOLO + Fast Plate OCR',
    yoloPerspective => strings.perspectiveEngine,
    custom => strings.customModel,
    customOcr => strings.customModelAndOcr,
  };

  String description(AppLocalizations strings) => switch (this) {
    mlKit => strings.mlKitDescription,
    yoloMlKit => strings.yoloMlKitDescription,
    yoloFastPlate => strings.yoloFastDescription,
    yoloPerspective => strings.perspectiveDescription,
    custom || customOcr => strings.unavailable,
  };
}

extension ConfirmationLabels on ConfirmationMode {
  String label(AppLocalizations strings) => switch (this) {
    ConfirmationMode.consecutive => strings.consecutive,
    ConfirmationMode.weighted => strings.weighted,
  };

  String description(AppLocalizations strings) => switch (this) {
    ConfirmationMode.consecutive => strings.consecutiveDescription,
    ConfirmationMode.weighted => strings.weightedDescription,
  };
}

class AppSettings extends ChangeNotifier {
  AppSettings._(
    this._preferences,
    this._language,
    this._engine,
    this._confirmation,
  );

  final SharedPreferencesAsync _preferences;
  AppLanguage _language;
  ScannerEngine _engine;
  ConfirmationMode _confirmation;

  AppLanguage get language => _language;
  ScannerEngine get engine => _engine;
  ConfirmationMode get confirmation =>
      _engine.supportsVoting ? _confirmation : ConfirmationMode.consecutive;

  static Future<AppSettings> load(SharedPreferencesAsync preferences) async {
    Map<String, Object?> values;
    try {
      values = await preferences.getAll(
        allowList: {'language', 'engine', 'confirmation'},
      );
    } on Exception {
      // The scanner can still run with defaults if storage is unavailable.
      values = {};
    }
    return AppSettings._(
      preferences,
      AppLanguage.values.firstWhere(
        (value) => value.name == values['language'],
        orElse: () => AppLanguage.system,
      ),
      ScannerEngine.values.firstWhere(
        (value) => value.available && value.name == values['engine'],
        orElse: () => ScannerEngine.mlKit,
      ),
      ConfirmationMode.values.firstWhere(
        (value) => value.name == values['confirmation'],
        orElse: () => ConfirmationMode.consecutive,
      ),
    );
  }

  Future<void> setLanguage(AppLanguage language) async {
    if (language == _language) return;
    _language = language;
    notifyListeners();
    await _preferences.setString('language', language.name);
  }

  Future<void> setEngine(ScannerEngine engine) async {
    if (!engine.available || engine == _engine) return;
    _engine = engine;
    notifyListeners();
    await _preferences.setString('engine', engine.name);
  }

  Future<void> setConfirmation(ConfirmationMode mode) async {
    if (!_engine.supportsVoting || mode == _confirmation) return;
    _confirmation = mode;
    notifyListeners();
    await _preferences.setString('confirmation', mode.name);
  }
}
