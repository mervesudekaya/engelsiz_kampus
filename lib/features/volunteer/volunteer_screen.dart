import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend_mode.dart';
import '../../backend/backend_providers.dart';
import '../../backend/help/help_eta.dart';
import '../../backend/help/help_service.dart';
import '../../backend/models/app_user.dart';
import '../../backend/models/help_request.dart';
import '../../core/data/campus_graph_provider.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/service_providers.dart';
import '../../core/widgets/status_line.dart';
import '../../guidance/where_am_i.dart';
import '../../location/geo_utils.dart';
import '../../location/location_service.dart';

String _ago(DateTime t) {
  final minutes = DateTime.now().difference(t).inMinutes;
  if (minutes < 1) return 'az önce';
  if (minutes < 60) return '$minutes dakika önce';
  return '${minutes ~/ 60} saat önce';
}

final _openRequestsProvider = StreamProvider.autoDispose<List<HelpRequest>>(
  (ref) => ref.watch(helpServiceProvider).watchOpen(),
);

final _myAcceptedProvider = StreamProvider.autoDispose
    .family<List<HelpRequest>, String>(
      (ref, uid) => ref.watch(helpServiceProvider).watchAcceptedBy(uid),
    );

final _helpLocationProvider = StreamProvider.autoDispose
    .family<HelpLocation?, String>(
      (ref, id) => ref.watch(helpServiceProvider).watchLocation(id),
    );

/// Gönüllü: Müsaitim anahtarı, gelen talepler, kabul et, tamamla.
class VolunteerScreen extends ConsumerWidget {
  const VolunteerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Gönüllü paneli')),
      body: SafeArea(
        top: false,
        child: user == null || !user.role.canVolunteer
            ? ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const StatusLine(
                    kind: StatusKind.warning,
                    icon: Icons.lock_outline,
                    text:
                        'Bu ekran gönüllüler içindir. Gönüllü hesabıyla '
                        'giriş yapın.',
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => context.push(AppRoutes.signIn),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                    ),
                    child: const Text('Giriş ekranına git'),
                  ),
                ],
              )
            : _VolunteerBody(user: user),
      ),
    );
  }
}

class _VolunteerBody extends ConsumerStatefulWidget {
  final AppUser user;

  const _VolunteerBody({required this.user});

  @override
  ConsumerState<_VolunteerBody> createState() => _VolunteerBodyState();
}

class _VolunteerBodyState extends ConsumerState<_VolunteerBody> {
  String? _message;

  Future<void> _setAvailable(bool value) async {
    final push = ref.read(pushServiceProvider);
    try {
      await ref.read(authServiceProvider).setAvailable(value);
      if (value) {
        final ok = await push.registerVolunteer(widget.user.uid);
        if (!ok && mounted) {
          setState(
            () => _message =
                'Bildirim izni verilmedi. Yeni talepleri '
                'yalnızca bu ekran açıkken görebilirsiniz.',
          );
        }
      } else {
        await push.unregisterVolunteer(widget.user.uid);
      }
    } catch (e) {
      if (mounted) setState(() => _message = 'Durum değiştirilemedi: $e');
    }
  }

  Future<void> _accept(HelpRequest request) async {
    // Talep sahibine "Ayşe kabul etti, yaklaşık 3 dakikada yanınızda"
    // diyebilmek için: gönüllünün adı ve kendi konumundan tahmini süre.
    final location = ref.read(locationServiceProvider);
    LocationFix? fix = location.lastFix;
    if (fix == null && (await location.ensureAvailable()).isAvailable) {
      fix = await location.currentFix(timeout: const Duration(seconds: 5));
    }
    if (!mounted) return;
    final outcome = await ref
        .read(helpServiceProvider)
        .accept(
          request.id,
          widget.user.uid,
          volunteerName: volunteerFirstName(widget.user.displayName),
          etaMinutes: estimateEtaMinutes(
            fix?.point,
            request.approxLatitude,
            request.approxLongitude,
          ),
        );
    if (!mounted) return;
    setState(
      () => _message = switch (outcome) {
        AcceptOutcome.accepted =>
          'Talebi kabul ettiniz. Kişinin konumu '
              'paylaşıldığında aşağıda görünecek.',
        AcceptOutcome.alreadyTaken =>
          'Bu talep başka bir gönüllü tarafından alındı ya da kapandı.',
        AcceptOutcome.notFound => 'Talep bulunamadı.',
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final demo = ref.watch(backendModeProvider).isDemo;
    final accepted = ref.watch(_myAcceptedProvider(user.uid));
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (demo)
          const StatusLine(
            kind: StatusKind.info,
            icon: Icons.science_outlined,
            text:
                'Demo modu: yalnızca bu telefonda oluşturulan demo talepleri '
                'görünür; gerçek kişilere bildirim gitmez.',
          ),
        SwitchListTile(
          value: user.isAvailable,
          onChanged: _setAvailable,
          title: Text('Müsaitim', style: theme.textTheme.titleLarge),
          subtitle: Text(
            user.isAvailable
                ? 'Açık: yeni yardım taleplerini görüyorsunuz.'
                : 'Kapalı: yeni talepler size gösterilmez.',
          ),
        ),
        if (_message != null)
          Semantics(
            liveRegion: true,
            child: StatusLine(kind: StatusKind.info, text: _message!),
          ),
        const SectionHeader('Kabul ettiğim talepler'),
        ...switch (accepted) {
          AsyncData(:final value) when value.isEmpty => [
            const StatusLine(
              kind: StatusKind.info,
              text: 'Süren yardımınız yok.',
            ),
          ],
          AsyncData(:final value) => [
            for (final r in value) _AcceptedCard(request: r),
          ],
          AsyncError(:final error) => [
            StatusLine(kind: StatusKind.warning, text: 'Okunamadı: $error'),
          ],
          _ => [const LinearProgressIndicator()],
        },
        const SectionHeader('Gelen talepler'),
        if (!user.isAvailable)
          const StatusLine(
            kind: StatusKind.info,
            text: 'Talepleri görmek için "Müsaitim"i açın.',
          )
        else
          ...switch (ref.watch(_openRequestsProvider)) {
            AsyncData(:final value) when value.isEmpty => [
              const StatusLine(
                kind: StatusKind.good,
                text: 'Bekleyen talep yok.',
              ),
            ],
            AsyncData(:final value) => [
              for (final r in value)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(r.type.label, style: theme.textTheme.titleLarge),
                        StatusLine(
                          kind: StatusKind.info,
                          icon: Icons.place_outlined,
                          text: 'Yaklaşık bölge: ${r.areaLabel}',
                        ),
                        StatusLine(
                          kind: StatusKind.info,
                          icon: Icons.schedule,
                          text: _ago(r.createdAt),
                        ),
                        if (r.note != null)
                          Text('“${r.note}”', style: theme.textTheme.bodyLarge),
                        const SizedBox(height: 8),
                        FilledButton(
                          onPressed: r.requesterUid == user.uid
                              ? null
                              : () => _accept(r),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(56),
                          ),
                          child: Text(
                            r.requesterUid == user.uid
                                ? 'Kendi talebiniz'
                                : 'Kabul et',
                            semanticsLabel:
                                '${r.type.label}, '
                                '${r.areaLabel}: kabul et',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            AsyncError(:final error) => [
              StatusLine(
                kind: StatusKind.warning,
                text: 'Talepler okunamadı: $error',
              ),
            ],
            _ => [const LinearProgressIndicator()],
          },
      ],
    );
  }
}

/// Kabul edilen talep: kesin konum (yalnızca bu gönüllü görür) ve Tamamla.
class _AcceptedCard extends ConsumerWidget {
  final HelpRequest request;

  const _AcceptedCard({required this.request});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final location = ref.watch(_helpLocationProvider(request.id)).value;
    final graph = ref.watch(campusGraphProvider).requireValue;
    String locationText;
    if (location == null) {
      locationText =
          'Kişinin konumu henüz paylaşılmadı. Yaklaşık bölge: '
          '${request.areaLabel}.';
    } else {
      final point = GeoPoint(location.latitude, location.longitude);
      final nearest = nearestNode(graph, point);
      final accuracy = location.accuracyMeters;
      locationText = [
        if (nearest != null)
          '${nearest.$1.name} noktasına ${approximateDistance(nearest.$2)}.',
        'Koordinat: ${location.latitude.toStringAsFixed(5)}, '
            '${location.longitude.toStringAsFixed(5)}'
            '${accuracy == null ? '' : ' (±${accuracy.round()} metre)'}.',
        'Güncelleme: ${_ago(location.updatedAt)}.',
      ].join(' ');
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(request.type.label, style: theme.textTheme.titleLarge),
            if (request.note != null)
              Text('“${request.note}”', style: theme.textTheme.bodyLarge),
            StatusLine(
              kind: StatusKind.info,
              icon: Icons.my_location,
              text: locationText,
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => ref
                  .read(helpServiceProvider)
                  .finish(request.id, HelpStatus.completed),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              child: const Text('Tamamla'),
            ),
          ],
        ),
      ),
    );
  }
}
