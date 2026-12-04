/// Kampüs grafındaki bir nokta: bina girişi, yol kavşağı veya durak.
enum NodeType { entrance, junction, stop }

class CampusNode {
  final String id;
  final String name;
  final NodeType type;
  final double latitude;
  final double longitude;

  /// Kullanıcıya yönlendirmede söylenecek yer işareti
  /// (ör. "Sağda bank, önünde çeşme"). Kavşaklarda boş olabilir.
  final String? landmark;

  /// Bu giriş tekerlekli sandalye / görme engelli kullanıcı için
  /// uygun mu (eşiksiz, otomatik kapı vb.). Giriş olmayan düğümlerde false.
  final bool isAccessibleEntrance;

  const CampusNode({
    required this.id,
    required this.name,
    required this.type,
    required this.latitude,
    required this.longitude,
    this.landmark,
    this.isAccessibleEntrance = false,
  });

  /// JSON'dan okur. Eksik alan veya geçersiz enum değerinde hata fırlatır;
  /// veriyi önce GraphValidator ile kontrol etmek daha okunur hata verir.
  factory CampusNode.fromJson(Map<String, dynamic> json) {
    return CampusNode(
      id: json['id'] as String,
      name: json['name'] as String,
      type: NodeType.values.byName(json['type'] as String),
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      landmark: json['landmark'] as String?,
      isAccessibleEntrance: json['isAccessibleEntrance'] as bool? ?? false,
    );
  }

  @override
  String toString() => 'CampusNode($id, $name)';
}
