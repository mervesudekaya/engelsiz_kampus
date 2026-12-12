import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/campus_graph_provider.dart';
import 'demo_mode_banner.dart';

/// Tüm ekranları saran kabuk: üstte her zaman Demo Modu etiketi, altında
/// kampüs verisi hazırsa uygulamanın ekranları, değilse yükleniyor ya da
/// hata ekranı.
class AppShell extends ConsumerWidget {
  final Widget child;

  const AppShell({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final graph = ref.watch(campusGraphProvider);
    final Widget body = switch (graph) {
      AsyncData() => child,
      AsyncError(:final error) => GraphErrorScreen(error: error),
      _ => const _LoadingScreen(),
    };
    return Column(
      children: [
        const DemoModeBanner(),
        Expanded(
          // Ekranlar ayrı bir semantik kapsayıcıda: sayfaların modal
          // bariyeri (BlockSemantics) yalnızca önceki sayfaları gizlesin,
          // üstteki Demo Modu etiketini ekran okuyucudan saklamasın.
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            // Etiket durum çubuğunun payını kullandı; alttaki ekranlar
            // aynı boşluğu ikinci kez bırakmasın.
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: body,
            ),
          ),
        ),
      ],
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        // Çok büyük yazıda da taşmasın diye kaydırılabilir.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Semantics(
            liveRegion: true,
            label: 'Kampüs haritası yükleniyor',
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                ExcludeSemantics(
                  child: Text(
                    'Kampüs haritası yükleniyor…',
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kampüs verisi yüklenemediğinde ya da doğrulamadan geçemediğinde
/// gösterilen anlaşılır Türkçe hata ekranı.
class GraphErrorScreen extends ConsumerWidget {
  final Object error;

  const GraphErrorScreen({super.key, required this.error});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final (message, details) = switch (error) {
      GraphLoadException(:final message, :final details) => (message, details),
      _ => (
        'Kampüs verisi dosyası açılamadı. Uygulama yeniden kurulursa '
            'sorun düzelebilir.',
        [error.toString()],
      ),
    };

    return Scaffold(
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Icon(
                    Icons.error_outline,
                    size: 36,
                    color: theme.colorScheme.error,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Kampüs haritası yüklenemedi',
                      style: theme.textTheme.headlineSmall,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(message, style: theme.textTheme.bodyLarge),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 16),
              Semantics(
                header: true,
                child: Text('Ayrıntılar', style: theme.textTheme.titleMedium),
              ),
              const SizedBox(height: 8),
              for (final line in details)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('• $line', style: theme.textTheme.bodyMedium),
                ),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () {
                ref.invalidate(campusGraphJsonProvider);
                ref.invalidate(campusGraphProvider);
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Kampüs haritasını yeniden yükle'),
            ),
          ],
        ),
      ),
    );
  }
}
