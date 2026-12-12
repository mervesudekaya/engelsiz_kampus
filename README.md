# Engelsiz Kampüs

Görme engelli ve hareket kısıtlı kullanıcılar için erişilebilir kampüs navigasyonu (Flutter, Android ve iOS).

> **Bu uygulama beyaz baston veya refakatçinin yerine geçmez; GPS hatalı olabilir.**
> Depodaki kampüs verisi **uydurma demo verisidir**; gerçek bir kampüsü temsil etmez.

## Özellikler

- **Rota motoru:** Dijkstra ile en kısa ve erişilebilir rota. Kapalı yollar ve tek yönlü geçişler dikkate alınır; istenirse merdivenli yollar tamamen yasaklanır.
- **Rota karşılaştırma ve adımlar:** iki rota yan yana; her adımda yer işareti ve engeller.
- **Aktif navigasyon:** sesli talimat, pusula, titreşim, sapma uyarısı, "Neredeyim?", simülasyon modu.
- **Engel bildirimi:** kullanıcı bildirir. Yönetici onaylarsa yol, verilen süre boyunca rotalardan çıkar. İnternet yoksa bildirim telefonda kuyrukta bekler.
- **Gönüllü desteği:** kullanıcı yardım ister, müsait bir gönüllü kabul eder. Kesin konum yalnızca eşleşen gönüllüyle ve yardım süresince paylaşılır.
- **Rota Analizi:** iki algoritmayı birçok nokta çifti için toplu çalıştırır. Katsayılar ve hazır profiller denenebilir, sonuçlar CSV veya JSON olarak dışa aktarılır.
- **Uygulama Hakkında:** algoritma, veri kaynakları, OpenStreetMap atfı ve bilinen sınırlılıklar.
- **Erişilebilirlik:** ekran okuyucu etiketleri, büyük dokunma alanları, yüksek kontrast teması ve uygulama içi yazı boyutu. Ekranlar sistem yazısı 2 katı ile uygulama yazısı 1,5 katı birlikteyken de taşmadan çalışır.

## Kurulum

Gerekenler:

- Flutter SDK. Proje Flutter 3.50.1 ile geliştirildi; `pubspec.yaml` Dart `^3.14.0` ister.
- Android Studio (Android SDK) ya da Xcode (iOS için).

```bash
git clone <depo-adresi>
cd engelsiz_kampus
flutter pub get
flutter run
```

Uygulamanın istediği izinler:

- **Konum:** navigasyon ve "Neredeyim?" için.
- **Bildirim:** yalnızca gönüllüler "Müsaitim" dediğinde istenir.

Simülasyon modunda ve rota ekranlarında izin gerekmez.

## Demo modu

Uygulama iki ayrı anlamda "demo" olabilir.

**1. Demo kampüs verisi.** `assets/data/campus_graph_demo.json` elle yazılmış uydurma bir kampüstür.

- Her ekranın üstünde "Demo Modu · Uydurma kampüs verisi" etiketi durur.
- Rota Analizi sonuçları ve dışa aktarılan dosyalar "Demo veri" olarak etiketlenir.

**2. Demo sunucu modu.** Firebase yapılandırma dosyaları yoksa, ya da uygulama masaüstü veya web'de çalışıyorsa, bildirim ve yardım akışları yalnızca o telefonun belleğinde çalışır. Hiç kimseye bir şey gitmez.

- Ayarlar → "Hesap ve veri" bölümünden demo rolü seçilir: kullanıcı, gönüllü veya yönetici.
- Aynı bölümde "internet yokmuş gibi davran" anahtarı var.

Firebase yapılandırılmış olsa bile demo sunucu modunu zorlamak için:

```bash
flutter run --dart-define=DEMO_MODE=true
```

## Kampüs graf dosyası (JSON) nasıl hazırlanır?

Kampüs bir graftır:

- **Düğümler (`nodes`):** girişler, kavşaklar, duraklar.
- **Kenarlar (`edges`):** düğümler arasındaki yürünebilir yol parçaları.

Uygulama `assets/data/campus_graph_demo.json` dosyasını okur. Kendi verinizi kullanmak için iki yol var:

- Bu dosyayı değiştirin.
- Ya da yeni dosyayı `pubspec.yaml`'daki `assets` listesine ekleyip `lib/core/data/campus_graph_provider.dart` içindeki `demoGraphAssetPath` sabitini güncelleyin.

```json
{
  "nodes": [
    {"id": "n01", "name": "Ana Giriş", "type": "entrance",
     "latitude": 39.90000, "longitude": 32.86000,
     "landmark": "Turnikelerin solunda güvenlik masası",
     "isAccessibleEntrance": true}
  ],
  "edges": [
    {"id": "e01", "fromNodeId": "n01", "toNodeId": "n02",
     "lengthMeters": 60, "stairsCount": 0, "curbCount": 0,
     "hasRamp": false, "tactileSurface": "full", "slope": "flat",
     "hasVehicleCrossing": false, "isClosed": false,
     "isBidirectional": true}
  ]
}
```

### Düğüm alanları

| Alan | Zorunlu | Açıklama |
|---|---|---|
| `id` | evet | Benzersiz kimlik. |
| `name` | evet | Ekranda ve sesli talimatta söylenen ad. |
| `type` | evet | `entrance`, `junction` veya `stop`. |
| `latitude`, `longitude` | evet | WGS84 derece. |
| `landmark` | hayır | Yer işareti; sesli talimatta okunur. |
| `isAccessibleEntrance` | hayır | Varsayılan `false`. |

### Kenar alanları

Hepsi zorunludur.

| Alan | Açıklama |
|---|---|
| `id` | Benzersiz kimlik. |
| `fromNodeId`, `toNodeId` | Var olan düğümler. |
| `lengthMeters` | Uzunluk; 0 veya pozitif. |
| `stairsCount` | Basamak sayısı. |
| `curbCount` | Bordür sayısı. |
| `hasRamp` | Rampa var mı. |
| `tactileSurface` | Hissedilebilir yüzey: `full`, `broken` (kesintili), `none` veya `unknown`. |
| `slope` | Eğim: `flat`, `mild`, `steep` veya `unknown`. |
| `hasVehicleCrossing` | Araç geçişi var mı. |
| `isClosed` | Kapalı yollar rotada hiç kullanılmaz. |
| `isBidirectional` | `false` ise yol yalnızca `fromNodeId` → `toNodeId` yönünde kullanılır. |

### Doğrulama

Uygulama açılırken dosya `GraphValidator` ile denetlenir. Aşağıdakilerden biri varsa harita **kullanılmaz** ve hatalar listelenir:

- eksik alan;
- yanlış tür;
- bilinmeyen enum değeri;
- negatif sayı;
- tekrarlanan kimlik;
- var olmayan düğüme bağlanan kenar;
- ana graftan kopuk düğüm.

Eksik bir merdiven sayısının sessizce 0 sayılması görme engelli bir kullanıcı için tehlikeli olabilir; bu yüzden hiçbir erişilebilirlik alanı varsayılana düşmez.

### Demo veri işareti ve kaynak

- En dış nesnede `"_demo_notu"` alanı ya da `"isDemo": true` varsa veri demo sayılır ve sonuçlar "Demo veri" diye etiketlenir. Gerçek veride ikisini de **kaldırın**. "Demo Modu" etiketi ise her ekranda durur.
- Koordinatları ve yolları OpenStreetMap'ten türetirseniz uygulamada ve dağıtımda "© OpenStreetMap katkıcıları" atfı ve ODbL lisansı zorunludur (https://www.openstreetmap.org/copyright).
- Merdiven, bordür, yüzey ve eğim bilgisi OSM'de çoğu zaman eksiktir; sahada ölçülüp doğrulanmalıdır.

## Maliyet fonksiyonu

Rota, Dijkstra algoritmasıyla en düşük toplam maliyetli yol olarak bulunur. Kapalı kenarlar ve tek yönlü kenarların ters yönü hiç kullanılmaz.

```
En kısa rota:       maliyet = uzunluk

Erişilebilir rota:  maliyet = uzunluk
                            + 50 × basamak sayısı
                            + 15 × bordür sayısı
                            + 20 × (yüzey kesintiliyse)
                            + 25 × (araç geçişi varsa)
                            +  0 × (dik eğim) + 0 × (hafif eğim)
```

- Cezalar metre cinsindendir ve "bu engelden kaçınmak için kaç metre fazladan yürümeye değer?" sorusunun cevabıdır. Örneğin 12 basamaklı 40 m'lik bir merdiven 40 + 600 = 640 maliyet alır; 150 m'lik rampalı yol tercih edilir.
- **"Merdivenleri asla kullanma"** ayarı açıkken merdivenli kenarlar ceza almaz, aramadan tamamen çıkarılır. Merdivensiz bir yol yoksa "rota yok" denir.
- Navigasyon her zaman yukarıdaki varsayılan katsayıları kullanır. Katsayılar `lib/routing/route_cost.dart` içindeki `RouteCostSettings` sınıfındadır.

## Rota Analizi ekranı

Ana sayfa → **Rota Analizi**.

- **Çiftler:** birden fazla başlangıç-hedef çifti seçilir ya da bir başlangıçtan tüm noktalara çift eklenir. İki algoritma tüm çiftler için toplu çalışır.
- **Tablo:** başlangıç, hedef, en kısa mesafe ve engel sayısı, erişilebilir mesafe ve engel sayısı, mesafe farkı, engel farkı, rota bulundu mu. Farklar "erişilebilir − en kısa" olarak hesaplanır.
- **Özet:** ortalama mesafe farkı, ortalama engel farkı, aynı rotanın çıktığı çift sayısı, rota bulunamayan çift sayısı. Ortalamalar yalnızca rota bulunan çiftler üzerindendir. Katsayı değişince bir önceki özet de gösterilir.
- **Engel sayısı:** merdivenli bölüm + bordür + kesintili yüzey bölümü + araç geçişi + dik eğimli bölüm. Merdiven, basamak sayısından bağımsız olarak bölüm başına 1 sayılır.
- **Kenar bazlı döküm:** seçilen rotanın her kenarı için uzunluk ile merdiven, bordür, yüzey, araç ve eğim cezası ve toplam.
- **Profiller:**

  | Profil | Merdiven | Bordür | Kesintili yüzey | Araç geçişi | Dik / hafif eğim |
  |---|---|---|---|---|---|
  | Görme engelli | 50 | 15 | **60** | **80** | 0 / 0 |
  | Hareket kısıtlılığı | **yasak** | 40 | 0 | 25 | **80** / 15 |
  | Özel (başlangıç) | 50 | 15 | 20 | 25 | 0 / 0 |

  Hareket kısıtlılığı profili tekerlekli sandalye ile kullanılabilirliği **garanti etmez**: veride eğim yüzdesi, rampa eğimi, kapı genişliği ve zemin kaplaması yoktur.
- **Profilin etki alanı:** profiller ve katsayılar yalnızca erişilebilir algoritmayı etkiler. En kısa algoritma karşılaştırma tabanıdır ve her zaman yalnızca uzunluğa bakar. Analizdeki değişiklikler navigasyonu etkilemez.
- **Dışa aktarma:** "CSV olarak dışa aktar" ve "JSON olarak dışa aktar" sistem paylaşım penceresini açar; dosya kaydedilebilir ya da e-posta veya Drive ile gönderilebilir.
  - CSV virgülle ayrılır, ondalık ayırıcı noktadır, UTF-8 BOM'ludur.
  - JSON katsayıları, özeti ve her çiftin düğüm listesini içerir.
  - Demo grafla üretilen dosyalarda "Demo veri" etiketi ve uyarı bulunur; dosya adı `rota_analizi_demo_...` olur.

## Testleri çalıştırma

```bash
flutter analyze
flutter test
```

| Klasör | İçerik |
|---|---|
| `test/core/` | Graf dosyasını yükleme ve doğrulama, Türkçe metin yardımcıları. |
| `test/routing/` | Dijkstra, maliyet fonksiyonu, profiller, karşılaştırma, graf doğrulayıcı, demo graf senaryoları. |
| `test/guidance/`, `test/location/` | Talimat üretimi, sapma algılama, ses ve titreşim, "Neredeyim?". |
| `test/backend/` | Bildirim kuyruğu, onay akışı, yardım oturumu. Firebase servisleri sahte Firestore ile denenir. |
| `test/features/` | Ekran testleri: navigasyon, engel bildirimi, yönetici ve gönüllü ekranları, rota analizi, hakkında. Büyük yazı taşması ve erişilebilirlik kuralları (dokunma alanı, etiket, kontrast) da burada. |
| `test/widget_test.dart` | Ana akış ve erişilebilirlik testleri. |
| `emulator_test/` | Firestore güvenlik kuralları. `flutter test` bunları çalıştırmaz; Firebase Emulator gerekir. Aşağıdaki "Güvenlik kurallarını test etme" bölümüne bakın. |

## APK oluşturma

```bash
flutter build apk
```

- Çıktı: `build/app/outputs/flutter-apk/app-release.apk`.
- Cihaza kurmak için: `flutter install` ya da `adb install build/app/outputs/flutter-apk/app-release.apk`.
- Daha küçük, işlemci mimarisine özel APK'lar için: `flutter build apk --split-per-abi`.
- Hata ayıklama sürümü için: `flutter build apk --debug`.
- Demo sunucu moduna sabitlenmiş APK için: `flutter build apk --dart-define=DEMO_MODE=true`.
- `google-services.json` yoksa APK demo sunucu modunda çalışır; derleme yine başarılı olur.

> **İmzalama:** `android/app/build.gradle.kts` sürüm derlemesini şimdilik **hata ayıklama anahtarıyla** imzalar. Bu APK denemek için uygundur ama Google Play'e yüklenemez. Yayından önce kendi yükleme anahtarınızı oluşturup `signingConfigs` ayarlayın (Flutter belgelerinde "Build and release an Android app"). Anahtar dosyasını ve şifreleri depoya koymayın. Paket adını da (`com.example.engelsiz_kampus`) değiştirin.

## Firebase kurulumu

API anahtarları koda gömülmez. Aşağıdaki dosyalar `.gitignore`'dadır ve depoya **girmemelidir**:

- `android/app/google-services.json`
- `ios/Runner/GoogleService-Info.plist`
- `lib/firebase_options.dart`
- `.firebaserc`

Uygulama Firebase'i `Firebase.initializeApp()` ile, platformun kendi yapılandırma dosyasından başlatır. Bu yüzden `lib/firebase_options.dart` kullanılmaz.

### 1. Araçlar

- Node.js LTS ve Firebase CLI: `npm install -g firebase-tools`
- FlutterFire CLI: `dart pub global activate flutterfire_cli`
- Emulator testleri için Java 21 veya daha yenisi. Android Studio'nun JBR'ı da olur: `JAVA_HOME` değişkenini `C:\Program Files\Android\Android Studio\jbr` yapın.

### 2. Yapılandırma dosyalarını üretme

```bash
firebase login
flutterfire configure --project=<firebase-proje-id> --platforms=android,ios
```

Bu komut:

- Firebase projesinde Android ve iOS uygulamalarını kaydeder. Paket adları: Android `com.example.engelsiz_kampus`, iOS `com.example.engelsizKampus`.
- `google-services.json` ve `GoogleService-Info.plist` dosyalarını indirir.
- `lib/firebase_options.dart` dosyasını üretir. Bu dosya kullanılmaz ve git'e girmez; silebilirsiniz.

Paket adını yayından önce `com.example` dışında bir adla değiştirirseniz, `flutterfire configure`'ı yeniden çalıştırın.

Komuttan sonra `git diff android/` ile Gradle dosyalarını kontrol edin:

- Projede Google Services eklentisi zaten **koşullu** eklidir. `android/app/build.gradle.kts` eklentiyi yalnızca `google-services.json` varsa uygular; dosya yoksa derleme demo modunda sorunsuz geçer.
- FlutterFire eklentiyi `plugins { }` bloğuna koşulsuz eklediyse o satırı kaldırın, mevcut koşullu satırı bırakın.

iOS için:

- `pod install` minimum iOS sürümü hatası verirse `ios/Podfile`'daki `platform :ios` satırını hatanın istediği sürüme yükseltin.
- Push bildirimleri için Xcode'da Runner hedefine **Push Notifications** ve **Background Modes → Remote notifications** yeteneklerini ekleyin.

### 3. Kuralları yayınlama

```bash
firebase use --add            # projeyi seçin (.firebaserc oluşur, git'e girmez)
firebase deploy --only firestore:rules,firestore:indexes
```

## Giriş ve yetkiler

| Ne | Giriş |
|---|---|
| Navigasyon, Neredeyim, Engel Bildir | Gerekmez (arka planda görünmez anonim oturum). |
| Yardım İste | `@ogr.kastamonu.edu.tr` öğrenci maili ile giriş. Giriş yoksa sade, sesli giriş ekranı açılır; giriş bitince yardım akışına geçilir. |
| Gönüllü paneli | `@ogr.kastamonu.edu.tr` + **doğrulanmış mail** + `users/{uid}.role == 'volunteer'`. |
| Yönetici paneli | `@kastamonu.edu.tr` + **doğrulanmış mail** + `users/{uid}.role == 'admin'`. Uzantı tek başına yetmez. |

- Uzantı kontrolü hem uygulamada (`lib/backend/auth/access_policy.dart`) hem `firestore.rules` içinde yapılır; büyük/küçük harf ve boşluklar güvenli karşılaştırılır.
- Firebase konsolunda **Authentication → Sign-in method** altında *Anonymous* ve *Email/Password* açık olmalı.
- Firebase Auth başka uzantıyla hesap açılmasını kendi başına engellemez; böyle bir hesap uygulamada reddedilir ve kurallar gereği hiçbir veriye erişemez. Kaydı sunucuda da engellemek için Identity Platform'un *blocking functions* özelliği kullanılabilir.
- Demo modunda (Firebase yok) giriş simüle edilir ve ekranda "Demo" yazar.

## Kademeli destek ve Güvenliği Ara

1. Yardım talebi önce en yakın 3 müsait gönüllüye gider. Biri "Şu an müsait değilim" derse sıradaki en yakın gönüllü eklenir.
2. 60 saniye içinde kimse kabul etmezse (ya da sorulanların hepsi reddederse) tüm müsait gönüllülere gider.
3. Yine kabul gelmezse Engelli Öğrenci Birimi'ne haber verilir; talep gönüllülere açık kalır. Hiç müsait gönüllü yoksa birime hemen haber verilir.

- Öğrenci her aşamada sesli bilgilendirilir. Aynı talebi iki gönüllü kabul edemez (Firestore transaction + kural).
- Aşamaları talep sahibinin telefonu yürütür (sunucu kodu yok). Gönüllünün yalnızca ~50 metreye yuvarlanmış konumu `volunteer_presence` belgesine yazılır.
- Yardım ekranlarının altında her zaman büyük **Güvenliği Ara** düğmesi vardır.
- Telefon numarası, birim bilgisi ve süreler tek dosyadadır: `lib/config/support_config.dart`. Numara `null` iken arama, birim kanalı yokken bildirim **simüle edilir** ve ekranda "Demo" yazar. Numara girilince düğme telefonun arama ekranını açar.

## Veri modeli (Firestore)

### users/{uid}

| Alan | Açıklama |
|---|---|
| `role` | `user`, `volunteer` veya `admin`. **İstemci değiştiremez**; yalnızca Firebase konsolundan verilir. Rol tek başına panel açmaz: mail uzantısı ve doğrulama da gerekir. |
| `displayName` | Görünen ad. |
| `isAvailable` | Gönüllünün "Müsaitim" durumu. |
| `pushId` | Bildirim kimliği. |
| `createdAt`, `updatedAt` | Zaman damgaları. |

### reports/{id}

Engel bildirimi; her zaman `pending` olarak oluşturulur.

| Alan | Açıklama |
|---|---|
| `reporterUid`, `createdAt` | Bildiren (anonim kimlik) ve bildirim zamanı. |
| `category` | Engel türü. |
| `description` | İsteğe bağlı açıklama. |
| `latitude`, `longitude`, `accuracyMeters` | Konum ve doğruluğu. |
| `edgeId`, `edgeLabel`, `distanceToEdgeMeters` | En yakın yol parçası. |
| `status`, `reviewedBy`, `reviewedAt` | Durum (`pending` / `approved` / `rejected`), onaylayan ve onay zamanı. |
| `expiresAt`, `closesEdge` | Engelin bitiş zamanı ve yolu tamamen kapatıp kapatmadığı. |

### active_obstacles/{reportId}

Yönetici onayladığında yazılır; yalnızca yönetici yazabilir.

| Alan | Açıklama |
|---|---|
| `edgeId`, `edgeLabel`, `category` | Kapanan yol parçası ve engel türü. |
| `approvedBy`, `createdAt`, `expiresAt` | Onaylayan, başlangıç ve bitiş zamanı. |
| `active` | Uygulama yalnızca `active == true` ve `expiresAt` gelecekteyse yolu kapalı sayar. Süresi dolan engel kendiliğinden pasif sayılır. |

### help_requests/{id}

Yardım talebi. **Kesin konum yoktur**; yalnızca yaklaşık 200 m'lik bölge saklanır.

| Alan | Açıklama |
|---|---|
| `requesterUid`, `type`, `note` | Talep sahibi, yardım türü, not. |
| `status` | `open`, `accepted`, `completed`, `cancelled` veya `expired`. |
| `areaLabel`, `approxLatitude`, `approxLongitude` | Yaklaşık bölge. |
| `acceptedBy`, `acceptedAt`, `closedAt` | Kabul eden gönüllü ve zamanlar. |

### help_locations/{requestId}

Kesin konum. Yalnızca talep sahibi ve kabul eden gönüllü okuyabilir. Yardım bitince veya iptal edilince silinir.

| Alan | Açıklama |
|---|---|
| `requesterUid`, `volunteerUid` | Konumu görebilen iki kişi. |
| `latitude`, `longitude`, `accuracyMeters`, `updatedAt` | Konum, doğruluğu ve güncelleme zamanı. |

Gönüllü kabulü bir Firestore **transaction**'ı ile yapılır. Kurallar da yalnızca `open` durumundaki talebin kabul edilmesine izin verir; böylece iki gönüllü aynı talebi alamaz.

## Güvenlik kurallarını test etme (Firebase Emulator)

Kurallar `firestore.rules` dosyasındadır. Testler `emulator_test/firestore_rules_test.dart` dosyasındadır ve emülatörün REST arayüzünü kullanır. Node test kütüphanesi gerekmez.

```bash
firebase emulators:exec --only firestore --project demo-engelsiz-kampus "flutter test emulator_test"
```

Emülatör çalışmıyorsa testler hata vermez, "atlandı" olarak görünür.

Denetlenen durumlar:

- Anonim kullanıcı da yönetici de kendi `role` alanını değiştiremez.
- Kullanıcı kendine `admin` rolüyle belge oluşturamaz.
- Yardım talebi yalnızca öğrenci maili ile açılır; anonim, başka uzantılı ya da sahte uzantılı hesap açamaz.
- Maili doğrulanmamış ya da öğrenci maili olmayan "gönüllü" talepleri göremez.
- Rolü olmayan personel, öğrenci mailli "admin" ve maili doğrulanmamış yönetici bildirim onaylayamaz.
- Aynı talebi aynı anda iki gönüllü kabul edemez; yakın aşamasında yalnızca sorulan gönüllü kabul eder.
- Gönüllü yalnızca kendini "müsait değilim" listesine ekler; aşamayı yalnızca talep sahibi ilerletir.
- Standart kullanıcı ve gönüllü bildirimi onaylayamaz; `active_obstacles`'a yazamaz.
- Başkasının `help_locations` belgesi okunamaz; kabul edilmemiş talebe konum yazılamaz.
- İki gönüllü aynı talebi kabul edemez.

## Push bildirimleri (sonraki adım)

Gönüllü "Müsaitim" dediğinde cihazın bildirim kimliği `users/{uid}.pushId` alanına kaydedilir. Gerçek bildirimi gönderecek sunucu kodu bu aşamada **yok**.

Bunun için bir Cloud Function gerekir:

- `help_requests` için onCreate tetikleyicisi yazılır.
- Bu tetikleyici `isAvailable == true` olan gönüllülere FCM ile yalnızca yaklaşık bölgeyi gönderir.
- Cloud Functions için Firebase projesinin Blaze (kullandıkça öde) planında olması gerekir.

O zamana kadar gönüllüler talepleri uygulamayı açıkken "Gelen talepler" listesinde görür.

## Sınırlılıklar

- **Konum ve pusula:** GPS birkaç metreden birkaç on metreye kadar sapabilir; yüksek binalar arasında hata büyür. Pusula metal ve elektronik cihazlardan etkilenir. Sapma uyarısı geç gelebilir ya da yanlış alarm verebilir.
- **Trafik:** uygulama trafiği, trafik ışıklarını veya yaya geçidinin güvenliğini bilemez; karşıya geçmenin güvenli olduğunu asla söylemez.
- **Veri:** rota yalnızca kayıtlı yolları kullanır. Erişilebilirlik bilgisi veri dosyası kadar doğrudur. Eğim yalnızca düz, hafif veya dik diye tutulur; yüzde olarak ölçülmez. Depodaki demo veri uydurmadır.
- **Geçici engeller:** park etmiş araç ya da kazı ancak bildirilip yönetici tarafından onaylanınca rotaya yansır; onay gecikebilir. Onaylanmamış bildirim rotayı değiştirmez.
- **Tekerlekli sandalye:** kullanılabilirlik garanti edilmez. Rampa eğimi, kapı genişliği ve zemin kaplaması ölçülmemiştir.
- **Bina içi:** bina içi yönlendirme ve kat bilgisi yoktur.
- **Gönüllü desteği:** müsait bir gönüllüye bağlıdır; yardımın geleceği garanti değildir. Gönüllüye push bildirimi gönderen sunucu kodu henüz yoktur (bkz. "Push bildirimleri").
- **Platform:** sesli talimat, pusula, titreşim ve Firebase yalnızca Android ve iOS için hazırlandı. Masaüstü ve web derlemeleri yalnızca geliştirme amaçlıdır.
- **Analiz:** Rota Analizi katsayı denemesi içindir; sonuçlar klinik ya da saha doğrulaması değildir.

## Atıf

Kampüs verisi OpenStreetMap'ten türetildiğinde: **© OpenStreetMap katkıcıları**, Open Database License (ODbL), https://www.openstreetmap.org/copyright. Depodaki demo veri OpenStreetMap'ten alınmamıştır.
