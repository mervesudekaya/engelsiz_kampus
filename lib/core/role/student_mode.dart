import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../backend/backend_providers.dart';
import '../../backend/models/app_user.dart';

/// Öğrenci (anonim ya da giriş yapmış standart kullanıcı) sade arayüzü
/// kullanır; gönüllü ve yönetici sekmeli zengin arayüzü. Oturum henüz
/// açılmadıysa öğrenci sayılır.
bool isStudentRole(AppUser? user) => user == null || !user.role.canVolunteer;

final isStudentProvider = Provider<bool>(
  (ref) => isStudentRole(ref.watch(currentUserProvider).value),
);
