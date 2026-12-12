import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../guidance/tts_service.dart';

/// Kullanıcı ayarları. shared_preferences ile cihazda saklanır.
class AppSettings {
  /// "Merdivenden kesinlikle kaçın": merdivenli yollar rotada hiç kullanılmaz.
  final bool avoidStairs;

  /// Sistem yazı boyutunun üzerine uygulanan çarpan (1.0 = sistemdeki gibi).
  final double textScale;

  final bool highContrast;

  /// Açıkken aktif navigasyon GPS yerine simüle konumla çalışır.
  final bool simulationMode;

  /// Titreşimli geri bildirim (dönüş, sapma, varış).
  final bool vibrationEnabled;

  /// Sesli yönlendirmenin konuşma hızı.
  final SpeechRate speechRate;

  const AppSettings({
    this.avoidStairs = false,
    this.textScale = 1.0,
    this.highContrast = false,
    this.simulationMode = false,
    this.vibrationEnabled = true,
    this.speechRate = SpeechRate.normal,
  });

  AppSettings copyWith({
    bool? avoidStairs,
    double? textScale,
    bool? highContrast,
    bool? simulationMode,
    bool? vibrationEnabled,
    SpeechRate? speechRate,
  }) => AppSettings(
    avoidStairs: avoidStairs ?? this.avoidStairs,
    textScale: textScale ?? this.textScale,
    highContrast: highContrast ?? this.highContrast,
    simulationMode: simulationMode ?? this.simulationMode,
    vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
    speechRate: speechRate ?? this.speechRate,
  );
}

/// Ayarlar ekranında sunulan yazı boyutu seçenekleri.
final textScaleOptions = <double, String>{
  1.0: 'Normal',
  1.15: 'Biraz büyük',
  1.3: 'Büyük',
  1.5: 'Çok büyük',
};

/// main() içinde gerçek örnekle, testlerde sahte örnekle değiştirilir.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError(
    'sharedPreferencesProvider main() içinde override edilmeli.',
  ),
);

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);

class SettingsController extends Notifier<AppSettings> {
  static const _avoidStairsKey = 'avoidStairs';
  static const _textScaleKey = 'textScale';
  static const _highContrastKey = 'highContrast';
  static const _simulationModeKey = 'simulationMode';
  static const _vibrationKey = 'vibrationEnabled';
  static const _speechRateKey = 'speechRate';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  AppSettings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final savedScale = prefs.getDouble(_textScaleKey) ?? 1.0;
    return AppSettings(
      avoidStairs: prefs.getBool(_avoidStairsKey) ?? false,
      // Eski/bozuk bir değer kaydedilmişse normale dön.
      textScale: textScaleOptions.containsKey(savedScale) ? savedScale : 1.0,
      highContrast: prefs.getBool(_highContrastKey) ?? false,
      simulationMode: prefs.getBool(_simulationModeKey) ?? false,
      vibrationEnabled: prefs.getBool(_vibrationKey) ?? true,
      speechRate: SpeechRate.fromName(prefs.getString(_speechRateKey)),
    );
  }

  Future<void> setAvoidStairs(bool value) async {
    state = state.copyWith(avoidStairs: value);
    await _prefs.setBool(_avoidStairsKey, value);
  }

  Future<void> setTextScale(double value) async {
    state = state.copyWith(textScale: value);
    await _prefs.setDouble(_textScaleKey, value);
  }

  Future<void> setHighContrast(bool value) async {
    state = state.copyWith(highContrast: value);
    await _prefs.setBool(_highContrastKey, value);
  }

  Future<void> setSimulationMode(bool value) async {
    state = state.copyWith(simulationMode: value);
    await _prefs.setBool(_simulationModeKey, value);
  }

  Future<void> setVibrationEnabled(bool value) async {
    state = state.copyWith(vibrationEnabled: value);
    await _prefs.setBool(_vibrationKey, value);
  }

  Future<void> setSpeechRate(SpeechRate value) async {
    state = state.copyWith(speechRate: value);
    await _prefs.setString(_speechRateKey, value.name);
  }
}
