import 'package:material_ui/material_ui.dart';

import '../../core/widgets/status_line.dart';
import 'route_simulator.dart';

/// Aktif navigasyon ekranının altındaki simülasyon kontrolleri.
class SimulationPanel extends StatelessWidget {
  final RouteSimulator simulator;

  const SimulationPanel({super.key, required this.simulator});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: simulator,
      builder: (context, _) {
        final running = simulator.isRunning;
        Widget button(String label, IconData icon, VoidCallback onPressed) =>
            OutlinedButton.icon(
              onPressed: onPressed,
              icon: Icon(icon),
              label: Text(label),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
            );

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader('Simülasyon kontrolleri'),
                Text(
                  'Sahte konum gerçek navigasyon motoruna verilir; sesli '
                  'talimatlar gerçek kullanımdaki gibi çalışır.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: running ? simulator.pause : simulator.start,
                  icon: Icon(running ? Icons.pause : Icons.play_arrow),
                  label: Text(
                    running ? 'Simülasyonu duraklat' : 'Simülasyonu başlat',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                  ),
                ),
                const SizedBox(height: 12),
                Semantics(
                  header: true,
                  child: Text(
                    'Yürüme hızı',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 4),
                SegmentedButton<double>(
                  segments: [
                    for (final s in RouteSimulator.speedOptions)
                      ButtonSegment(
                        value: s,
                        label: Text(
                          '${s.toStringAsFixed(0)}x',
                          semanticsLabel: 'Hız ${s.toStringAsFixed(0)} kat',
                        ),
                      ),
                  ],
                  selected: {simulator.speed},
                  onSelectionChanged: (v) => simulator.setSpeed(v.first),
                  showSelectedIcon: false,
                ),
                const SizedBox(height: 12),
                button(
                  'Sonraki düğüme atla',
                  Icons.skip_next,
                  simulator.skipToNextNode,
                ),
                const SizedBox(height: 8),
                button(
                  'Rotadan sapma oluştur',
                  Icons.call_split,
                  simulator.createDeviation,
                ),
                const SizedBox(height: 8),
                button(
                  simulator.lowAccuracy
                      ? 'GPS doğruluğunu düzelt'
                      : 'GPS doğruluğunu düşür',
                  simulator.lowAccuracy ? Icons.gps_fixed : Icons.gps_off,
                  () => simulator.setLowAccuracy(!simulator.lowAccuracy),
                ),
                const SizedBox(height: 8),
                button('Önümdeki yolu kapat', Icons.block, () {
                  simulator.closeRoad();
                }),
                if (simulator.lastAction != null) ...[
                  const SizedBox(height: 12),
                  StatusLine(
                    kind: StatusKind.info,
                    icon: Icons.science_outlined,
                    text: simulator.lastAction!,
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
