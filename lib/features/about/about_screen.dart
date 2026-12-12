import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend_mode.dart';
import '../../core/data/campus_graph_provider.dart';
import '../../core/widgets/status_line.dart';
import '../../routing/route_cost.dart';

/// OpenStreetMap atıf metni (ODbL gereği).
const osmAttribution = '© OpenStreetMap katkıcıları';
const osmCopyrightUrl = 'https://www.openstreetmap.org/copyright';

/// Uygulama hakkında: algoritma, veri kaynakları, atıf ve sınırlılıklar.
class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDemo = ref.watch(campusGraphIsDemoProvider);
    final backend = ref.watch(backendModeProvider);
    const d = RouteCostSettings();
    String n(double v) => v.round().toString();

    Widget p(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: theme.textTheme.bodyLarge),
    );
    Widget bullet(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Text('•  ', style: theme.textTheme.bodyLarge),
          ),
          Expanded(child: Text(text, style: theme.textTheme.bodyLarge)),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Uygulama Hakkında')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            p(
              'Engelsiz Kampüs, görme engelli ve hareket kısıtlı kullanıcılar '
              'için kampüs içi rota önerir ve sesli yönlendirme yapar.',
            ),
            const StatusLine(
              kind: StatusKind.warning,
              text:
                  'Bu uygulama beyaz baston veya refakatçinin yerine geçmez; '
                  'GPS hatalı olabilir.',
            ),
            const SectionHeader('Rota algoritması'),
            p(
              'Kampüs, noktalar (giriş, kavşak, durak) ve aralarındaki yol '
              'parçalarından oluşan bir graftır. Rota, Dijkstra algoritmasıyla '
              'en düşük toplam maliyetli yol olarak bulunur. Kapalı yollar ve '
              'tek yönlü geçişlerin ters yönü hiç kullanılmaz.',
            ),
            p('İki maliyet fonksiyonu vardır:'),
            bullet('En kısa rota: maliyet = yalnızca uzunluk (metre).'),
            bullet(
              'Erişilebilir rota: maliyet = uzunluk + ${n(d.stairPenalty)} × '
              'basamak + ${n(d.curbPenalty)} × bordür + '
              '${n(d.brokenTactilePenalty)} × (kesintili kılavuz yüzey) + '
              '${n(d.vehicleCrossingPenalty)} × (araç geçişi).',
            ),
            p(
              'Cezalar "bu engelden kaçınmak için kaç metre fazladan yürümeye '
              'değer?" sorusunun cevabıdır. "Merdivenden kesinlikle kaçın" '
              'ayarı açıkken merdivenli yollar ceza almaz, hiç kullanılmaz.',
            ),
            p(
              'Rota Analizi ekranında katsayıları ve hazır profilleri (görme '
              'engelli, hareket kısıtlılığı, özel) deneyebilirsiniz; orada '
              'eğim cezası da vardır. Navigasyon her zaman yukarıdaki '
              'varsayılan katsayıları kullanır.',
            ),
            const SectionHeader('Veri kaynakları'),
            bullet(
              isDemo
                  ? 'Kampüs grafı: UYDURMA demo verisi. Gerçek bir kampüsü, '
                        'gerçek koordinatları veya ölçülmüş erişilebilirlik '
                        'bilgisini temsil etmez.'
                  : 'Kampüs grafı: uygulamayla gelen kampüs veri dosyası.',
            ),
            bullet(
              'Engel bildirimleri: kullanıcılar bildirir, bir yönetici '
              'onaylarsa ilgili yol süre boyunca rotalardan çıkarılır. '
              'Onaylanmamış bildirim rotayı değiştirmez.',
            ),
            bullet('Konum ve yön: telefonun GPS ve pusula sensörleri.'),
            bullet(
              backend.isDemo
                  ? 'Sunucu: demo modu. Bildirim ve yardım talepleri yalnızca '
                        'bu telefonda tutulur.'
                  : 'Sunucu: Firebase (Authentication, Cloud Firestore, '
                        'Cloud Messaging).',
            ),
            const SectionHeader('OpenStreetMap atfı'),
            p(
              'Kampüs verisi OpenStreetMap\'ten türetildiğinde şu atıf '
              'zorunludur: "$osmAttribution". Veriler Open Database '
              'License (ODbL) ile lisanslanır; ayrıntılar: $osmCopyrightUrl',
            ),
            p(
              isDemo
                  ? 'Şu anki demo graf OpenStreetMap\'ten alınmamıştır; elle '
                        'yazılmış uydurma veridir.'
                  : 'Kampüs grafınız OpenStreetMap verisi içeriyorsa bu '
                        'atıf geçerlidir.',
            ),
            const SectionHeader('Bilinen sınırlılıklar'),
            bullet(
              'GPS birkaç metreden birkaç on metreye kadar sapabilir; yüksek '
              'binaların arasında hata büyür. Telefon nerede olduğunuzu '
              'yanlış sanabilir.',
            ),
            bullet(
              'Uygulama trafiği, ışıkları veya yaya geçidinin güvenli olup '
              'olmadığını bilemez; karşıya geçmenin güvenli olduğunu asla '
              'söylemez.',
            ),
            bullet(
              'Grafta yalnızca kaydedilmiş yollar vardır. Geçici engeller '
              '(park etmiş araç, kazı) ancak bildirilip onaylanırsa hesaba '
              'katılır; onay gecikebilir.',
            ),
            bullet(
              'Erişilebilirlik bilgisi (merdiven, bordür, yüzey, eğim) veri '
              'dosyasındaki kadar doğrudur; eğim yalnızca düz / hafif / dik '
              'olarak tutulur, yüzde olarak ölçülmez.',
            ),
            bullet(
              'Tekerlekli sandalye ile kullanılabilirlik garanti edilmez: '
              'rampa eğimi, kapı genişliği ve zemin kaplaması ölçülmemiştir.',
            ),
            bullet('Bina içi yönlendirme ve kat bilgisi yoktur.'),
            bullet(
              'Gönüllü desteği, müsait bir gönüllü olmasına bağlıdır; '
              'yardımın geleceği garanti değildir.',
            ),
            bullet(
              'Pusula, yakındaki metal ve elektronik cihazlardan etkilenebilir.',
            ),
          ],
        ),
      ),
    );
  }
}
