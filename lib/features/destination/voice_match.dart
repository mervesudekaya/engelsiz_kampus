import '../../core/text/turkish_text.dart';
import '../../models/campus_graph.dart';
import '../../models/campus_node.dart';

/// Sesle hedef seçmede en fazla bu kadar seçenek gösterilir.
const maxVoiceChoices = 3;

/// Yer adlarında ayırt edici olmayan, tek başına eşleşme sayılmayan sözcükler
/// ve cümlede sık geçen dolgu sözcükleri (sadeleştirilmiş yazımla).
const _ignoredWords = {
  'giris',
  'girisi',
  'kapi',
  'kapisi',
  'bina',
  'binasi',
  'binaya',
  'fakulte',
  'fakultesi',
  'fakulteye',
  'ana',
  'yeni',
  'durak',
  'duragi',
  'gitmek',
  'istiyorum',
  'git',
  'gidelim',
  'gidecegim',
  'lutfen',
  'bana',
  'nereye',
  'nasil',
  'giderim',
  'yol',
  'yolu',
  'rota',
  'tarifi',
  'icin',
  'olan',
  'bir',
  've',
  'ile',
  'da',
  'de',
  'ya',
};

List<String> _words(String text) =>
    normalizeForSearch(text)
        .replaceAll(RegExp(r"[^a-z0-9 ]"), ' ')
        .split(' ')
        .where((w) => w.length >= 3)
        .toList();

/// Söylenen sözcük yer adındaki sözcükle eşleşiyor mu? Türkçe ekler
/// ("kütüphaneye", "yemekhaneye", "spora") için ortak kök yeterli sayılır:
/// en az 4 harf ve kısa olanın tamamı.
bool _wordMatches(String spoken, String name) =>
    _softened(name).any((n) => _stemMatches(spoken, n));

/// Türkçe ünsüz yumuşaması: ek alınca sondaki k/p/t, ğ/b/d olur
/// ("mühendislik" → "mühendisliğe", "kitap" → "kitabı").
/// [normalizeForSearch] ğ'yi g'ye çevirdiği için k → g yeterli.
Iterable<String> _softened(String name) sync* {
  yield name;
  if (name.length < 4) return;
  final stem = name.substring(0, name.length - 1);
  final soft = switch (name[name.length - 1]) {
    'k' => 'g',
    'p' => 'b',
    't' => 'd',
    _ => null,
  };
  if (soft != null) yield '$stem$soft';
}

bool _stemMatches(String spoken, String name) {
  if (spoken == name) return true;
  final shorter = spoken.length < name.length ? spoken : name;
  final longer = spoken.length < name.length ? name : spoken;
  if (shorter.length < 4) return false;
  // "spor" ~ "spora", "kutuphane" ~ "kutuphaneye", "yemekhane" ~ "yemekhanesine"
  return longer.startsWith(shorter) && longer.length - shorter.length <= 5;
}

/// Hedef olabilecek noktalar: bina girişleri ve duraklar.
Iterable<CampusNode> destinationCandidates(CampusGraph graph) => graph
    .nodes
    .values
    .where((n) => n.type == NodeType.entrance || n.type == NodeType.stop);

/// [spoken] cümlesine uyan hedefler, en iyi eşleşen önce. Eşit puanlılar
/// [visits]'e (bu telefonda kaç kez gidildiği) sonra ada göre sıralanır.
/// En fazla [maxVoiceChoices] sonuç; hiç uymuyorsa boş liste.
List<CampusNode> matchDestinations(
  CampusGraph graph,
  String spoken, {
  Map<String, int> visits = const {},
}) {
  final spokenWords = _words(spoken)
      .where((w) => !_ignoredWords.contains(w))
      .toList();
  if (spokenWords.isEmpty) return const [];

  final scored = <(CampusNode, int)>[];
  for (final node in destinationCandidates(graph)) {
    final nameWords = _words(node.name)
        .where((w) => !_ignoredWords.contains(w))
        .toList();
    var score = 0;
    for (final word in nameWords) {
      if (spokenWords.any((s) => _wordMatches(s, word))) score++;
    }
    if (score > 0) scored.add((node, score));
  }
  if (scored.isEmpty) return const [];
  final best = scored.map((e) => e.$2).reduce((a, b) => a > b ? a : b);
  final top = [
    for (final (node, score) in scored)
      if (score == best) node,
  ];
  top.sort((a, b) {
    final byVisits = (visits[b.id] ?? 0).compareTo(visits[a.id] ?? 0);
    return byVisits != 0
        ? byVisits
        : normalizeForSearch(a.name).compareTo(normalizeForSearch(b.name));
  });
  return top.take(maxVoiceChoices).toList();
}
