// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../shared/providers/theme_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Text('Appearance',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Card(
            child: RadioGroup<ThemeMode>(
              groupValue: mode,
              onChanged: (value) {
                if (value != null) {
                  ref.read(themeModeProvider.notifier).setMode(value);
                }
              },
              child: Column(
                children: [
                  for (final option in [
                    (
                      ThemeMode.system,
                      'System',
                      Icons.brightness_auto_outlined
                    ),
                    (ThemeMode.light, 'Light', Icons.light_mode_outlined),
                    (ThemeMode.dark, 'Dark', Icons.dark_mode_outlined),
                  ])
                    RadioListTile<ThemeMode>(
                      value: option.$1,
                      title: Text(option.$2),
                      secondary: Icon(option.$3),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Privacy and storage',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const Card(
              child: ListTile(
                  leading: Icon(Icons.shield_outlined),
                  title: Text('On-device by default'),
                  subtitle: Text('FileFlow does not upload your documents.'))),
          const Card(
              child: ListTile(
                  leading: Icon(Icons.storage_outlined),
                  title: Text('Local storage'),
                  subtitle: Text(
                      'Imported files remain in their original location.'))),
          const SizedBox(height: 24),
          Text('About',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const Card(
              child: ListTile(
                  leading: Icon(Icons.description_outlined),
                  title: Text('FileFlow'),
                  subtitle: Text(
                      'A personal document toolkit by Jaranis · Version 1.0.0'))),
          const Card(
              child: ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('Offline document toolkit'),
                  subtitle: Text(
                      'Conversions and PDF page organization run on this device.'))),
        ]));
  }
}
