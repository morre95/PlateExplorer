import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../scanner/plate_reader.dart';
import 'app_settings.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.settings});

  final AppSettings settings;

  Future<void> _save(BuildContext context, Future<void> write) async {
    try {
      await write;
    } on Exception {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).saveFailed)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.settings)),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: settings,
          builder: (context, _) => ListView(
            children: [
              ListTile(
                title: Text(strings.language),
                trailing: DropdownButton<AppLanguage>(
                  value: settings.language,
                  items: [
                    for (final language in AppLanguage.values)
                      DropdownMenuItem(
                        value: language,
                        child: Text(language.label(strings)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      _save(context, settings.setLanguage(value));
                    }
                  },
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(
                  strings.developerSettings,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  strings.plateEngine,
                  style: theme.textTheme.titleLarge,
                ),
              ),
              RadioGroup<ScannerEngine>(
                groupValue: settings.engine,
                onChanged: (value) {
                  if (value != null) _save(context, settings.setEngine(value));
                },
                child: Column(
                  children: [
                    for (final engine in ScannerEngine.values)
                      RadioListTile<ScannerEngine>(
                        value: engine,
                        enabled: engine.available,
                        title: Text(engine.label(strings)),
                        subtitle: Text(engine.description(strings)),
                      ),
                  ],
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(
                  strings.confirmation,
                  style: theme.textTheme.titleLarge,
                ),
              ),
              RadioGroup<ConfirmationMode>(
                groupValue: settings.confirmation,
                onChanged: (value) {
                  if (value != null) {
                    _save(context, settings.setConfirmation(value));
                  }
                },
                child: Column(
                  children: [
                    for (final mode in ConfirmationMode.values)
                      RadioListTile<ConfirmationMode>(
                        value: mode,
                        enabled:
                            mode == ConfirmationMode.consecutive ||
                            settings.engine.supportsVoting,
                        title: Text(mode.label(strings)),
                        subtitle: Text(
                          mode == ConfirmationMode.weighted &&
                                  !settings.engine.supportsVoting
                              ? strings.requiresFastPlate
                              : mode.description(strings),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
