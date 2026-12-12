import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../backend/auth/access_policy.dart';
import '../../backend/backend_providers.dart';
import '../../backend/models/app_user.dart';

/// Öğrenci (anonim ya da giriş yapmış standart kullanıcı) sade arayüzü
/// kullanır; gönüllü ve yönetici sekmeli zengin arayüzü. Sekmeli arayüz
/// yalnızca panele gerçekten girebilen hesaba açılır: rolü olsa da maili
/// doğrulanmamış ya da uzantısı yanlış hesap öğrenci arayüzünde kalır.
bool isStudentRole(AppUser? user) => !canUseVolunteerPanel(user);

final isStudentProvider = Provider<bool>(
  (ref) => isStudentRole(ref.watch(currentUserProvider).value),
);
