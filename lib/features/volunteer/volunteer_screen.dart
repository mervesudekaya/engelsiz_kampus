import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/auth/access_policy.dart';
import '../../backend/backend_mode.dart';
import '../../backend/backend_providers.dart';
import '../../backend/help/help_eta.dart';
import '../../backend/help/help_service.dart';
import '../../backend/models/app_user.dart';
import '../../backend/models/help_request.dart';
import '../../core/data/campus_graph_provider.dart';
import '../../core/services/service_providers.dart';
import '../../core/widgets/status_line.dart';
import '../../guidance/where_am_i.dart';
import '../../location/geo_utils.dart';
import '../../location/location_service.dart';
import '../account/access_denied_view.dart';

String _ago(DateTime t) {
  final minutes = DateTime.now().difference(t).inMinutes;
  if (minutes < 1) return 'az önce';
  if (minutes < 60) return '$minutes dakika önce';
  return '${minutes ~/ 60} saat önce';
}

/// Bu gönüllüye sorulan açık talepler (kademeli destek: yakın aşamasında
/// yalnızca en yakın gönüllüler görür).
final _offeredRequestsProvider = StreamProvider.autoDispose
    .family<List<HelpRequest>, String>(
      (ref, uid) => ref.watch(helpServiceProvider).watchOfferedTo(uid),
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
    final denial = volunteerAccess(user);
    return Scaffold(
      appBar: AppBar(title: const Text('Gönüllü paneli')),
      body: SafeArea(
        top: false,
        // Rol tek başına yetmez: öğrenci maili + doğrulanmış mail + rol.
        child: denial != null || user == null
            ? AccessDeniedView(
                panel: Panel.volunteer,
                denial: denial ?? AccessDenial.notSignedIn,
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
      // Kademeli destek en yakın gönüllüleri seçebilsin diye yaklaşık
      // (~50 m) konum; kesin konum yazılmaz.
      final fix = value ? ref.read(locationServiceProvider).lastFix : null;
      await ref
          .read(authServiceProvider)
          .setAvailable(
            value,
            latitude: fix?.point.latitude,
            longitude: fix?.point.longitude,
          );
      if (value) {
        final ok = await push.registerVolunteer(widget.user.uid);
        if (!ok && mounted) {
          setState(
            () => _message =
                'Bildirim izni verilmedi. Yeni talepleri '
                'yalnızca bu ekran açıkken görebilirsin.',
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
          'Talebi kabul ettin. Kişinin konumu '
              'paylaşıldığında aşağıda görünecek.',
        AcceptOutcome.alreadyTaken =>
          'Bu talep başka bir gönüllü tarafından alındı ya da kapandı.',
        AcceptOutcome.notOffered =>
          'Bu talep şu an başka gönüllülere soruluyor.',
        AcceptOutcome.notFound => 'Talep bulunamadı.',
      },
    );
  }

  Future<void> _decline(HelpRequest request) async {
    await ref.read(helpServiceProvider).decline(request.id, widget.user.uid);
    if (mounted) {
      setState(
        () => _message =
            'Tamam, talep sıradaki gönüllüye geçiyor. Sana bir daha '
            'gösterilmeyecek.',
      );
    }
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
                'Demo: yalnızca bu telefonda oluşturulan demo talepleri '
                'görünür; gerçek kişilere bildirim gitmez.',
          ),
        SwitchListTile(
          value: user.isAvailable,
          onChanged: _setAvailable,
          title: Text('Müsaitim', style: theme.textTheme.titleLarge),
          subtitle: Text(
            user.isAvailable
                ? 'Açık: yeni yardım taleplerini görüyorsun.'
                : 'Kapalı: yeni talepler sana gösterilmez.',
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
              text: 'Süren yardımın yok.',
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
            text: 'Talepleri görmek için "Müsaitim"i aç.',
          )
        else
          ...switch (ref.watch(_offeredRequestsProvider(user.uid))) {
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
                        if (r.stage == HelpStage.nearby)
                          const StatusLine(
                            kind: StatusKind.info,
                            icon: Icons.near_me_outlined,
                            text:
                                'Yakında olduğun için önce sana ve birkaç '
                                'gönüllüye soruldu.',
                          ),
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
                                ? 'Kendi talebin'
                                : 'Kabul et',
                            semanticsLabel:
                                '${r.type.label}, '
                                '${r.areaLabel}: kabul et',
                          ),
                        ),
                        if (r.requesterUid != user.uid) ...[
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: () => _decline(r),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(56),
                            ),
                            child: Text(
                              'Şu an müsait değilim',
                              semanticsLabel:
                                  '${r.type.label}, ${r.areaLabel}: şu an '
                                  'müsait değilim, sıradaki gönüllüye geçsin',
                            ),
                          ),
                        ],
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
