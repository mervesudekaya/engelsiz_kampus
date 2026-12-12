import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/auth/access_policy.dart';
import '../../backend/backend_mode.dart';
import '../../backend/backend_providers.dart';
import '../../backend/help/help_eta.dart';
import '../../backend/help/help_service.dart';
import '../../backend/models/app_user.dart';
import '../../backend/models/help_request.dart';
import '../../core/services/service_providers.dart';
import '../../core/widgets/status_line.dart';
import '../../guidance/where_am_i.dart';
import '../../location/geo_utils.dart';
import '../../location/location_service.dart';
import '../account/access_denied_view.dart';
import 'volunteer_route_map.dart';

/// "3 dakikadır bekliyor".
String waitingText(DateTime createdAt, {DateTime? now}) {
  final minutes = (now ?? DateTime.now()).difference(createdAt).inMinutes;
  if (minutes < 1) return 'Az önce geldi';
  if (minutes < 60) return '$minutes dakikadır bekliyor';
  return '${minutes ~/ 60} saattir bekliyor';
}

/// Gönüllü kabul ettiği yerden bu kadar uzaklaşınca "yola çıktı" sayılır.
const departureThresholdMeters = 25.0;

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

/// Gönüllünün kendi konumu (uzaklık, süre ve harita için).
final _myFixProvider = StreamProvider.autoDispose<LocationFix?>((ref) async* {
  final location = ref.watch(locationServiceProvider);
  yield location.lastFix;
  yield* location.fixes;
});

/// Gönüllü paneli: müsaitlik anahtarı, sürmekte olan yardım (harita ve
/// düğmeler), gelen talepler.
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

  /// "Öğrenci konumunu paylaşınca…" mesajı bu talep için gösteriliyor;
  /// konum gelince mesaj kaldırılır.
  String? _awaitingLocationFor;

  /// "Kaç dakikadır bekliyor" yazısı güncel kalsın.
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  void _say(String message, {String? awaitingLocationFor}) {
    setState(() {
      _message = message;
      _awaitingLocationFor = awaitingLocationFor;
    });
  }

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
          _say(
            'Bildirim izni verilmedi. Yeni talepleri yalnızca bu ekran '
            'açıkken görebilirsin.',
          );
        }
      } else {
        // Ders / sınav: bildirimler de kapanır.
        await push.unregisterVolunteer(widget.user.uid);
      }
    } catch (e) {
      if (mounted) _say('Durum değiştirilemedi: $e');
    }
  }

  Future<void> _accept(HelpRequest request) async {
    // Talep sahibine "Ayşe kabul etti, yaklaşık 3 dakikada yanında"
    // diyebilmek için: gönüllünün yalnızca adı ve kendi konumundan tahmini
    // süre. Telefon numarası gibi iletişim bilgisi PAYLAŞILMAZ.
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
    _say(
      awaitingLocationFor: outcome == AcceptOutcome.accepted
          ? request.id
          : null,
      switch (outcome) {
        AcceptOutcome.accepted =>
          'Talebi kabul ettin. Öğrenci konumunu paylaşınca yol haritada '
              'çizilecek.',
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
      _say(
        'Tamam, talep sıradaki gönüllüye geçiyor. Sana bir daha '
        'gösterilmeyecek.',
      );
    }
  }

  /// Beklenen konum geldi mi? Geldiyse "paylaşınca çizilecek" mesajı artık
  /// doğru değil: gösterilmez.
  bool _locationArrived() {
    final id = _awaitingLocationFor;
    return id != null && ref.watch(_helpLocationProvider(id)).value != null;
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final demo = ref.watch(backendModeProvider).isDemo;
    final accepted = ref.watch(_myAcceptedProvider(user.uid));
    final fix = ref.watch(_myFixProvider).value;
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (demo)
          const StatusLine(
            kind: StatusKind.info,
            icon: Icons.science_outlined,
            text:
                'Demo: talepler ve öğrenci simüle edilir; gerçek kişilere '
                'bildirim gitmez.',
          ),
        SwitchListTile(
          value: user.isAvailable,
          onChanged: _setAvailable,
          title: Text('Müsaitim', style: theme.textTheme.titleLarge),
          subtitle: Text(
            user.isAvailable
                ? 'Şu an: Müsaitim. Sana yakın yardım talepleri ve '
                      'bildirimler gelir.'
                : 'Şu an: Müsait değilim. Talep ve bildirim gelmez. Ders ya '
                      'da sınav sırasında kapalı tutabilirsin.',
          ),
        ),
        if (_message != null && !_locationArrived())
          Semantics(
            liveRegion: true,
            child: StatusLine(kind: StatusKind.info, text: _message!),
          ),
        ...switch (accepted) {
          AsyncData(:final value) when value.isNotEmpty => [
            const SectionHeader('Sürmekte olan yardım'),
            for (final r in value)
              _ActiveHelpCard(
                request: r,
                volunteerUid: user.uid,
                fix: fix,
                demo: demo,
                onMessage: _say,
              ),
          ],
          AsyncError(:final error) => [
            StatusLine(kind: StatusKind.warning, text: 'Okunamadı: $error'),
          ],
          _ => const <Widget>[],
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
                _IncomingRequestCard(
                  request: r,
                  fix: fix,
                  own: r.requesterUid == user.uid,
                  onAccept: () => _accept(r),
                  onDecline: () => _decline(r),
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

/// Gelen talep: tür, yaklaşık konum, uzaklık, tahmini süre, bekleme
/// süresi; iki büyük düğme.
class _IncomingRequestCard extends StatelessWidget {
  final HelpRequest request;
  final LocationFix? fix;
  final bool own;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  const _IncomingRequestCard({
    required this.request,
    required this.fix,
    required this.own,
    required this.onAccept,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = request;
    final lat = r.approxLatitude, lon = r.approxLongitude;
    final meters = fix == null || lat == null || lon == null
        ? null
        : haversineDistance(fix!.point, GeoPoint(lat, lon));
    final eta = estimateEtaMinutes(fix?.point, lat, lon);
    final distanceText = meters == null
        ? 'Uzaklık: konumun alınamadı.'
        : 'Uzaklık: ${approximateDistance(meters)}'
              '${eta == null ? '' : ', yürüyerek yaklaşık $eta dakika'}.';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              r.type.label,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            StatusLine(
              kind: StatusKind.info,
              icon: Icons.place_outlined,
              text: 'Yaklaşık konum: ${r.areaLabel}',
            ),
            StatusLine(
              kind: StatusKind.info,
              icon: Icons.directions_walk,
              text: distanceText,
            ),
            StatusLine(
              kind: StatusKind.info,
              icon: Icons.schedule,
              text: waitingText(r.createdAt),
            ),
            if (r.note != null)
              Text('“${r.note}”', style: theme.textTheme.bodyLarge),
            if (r.stage == HelpStage.nearby)
              const StatusLine(
                kind: StatusKind.info,
                icon: Icons.near_me_outlined,
                text:
                    'Yakında olduğun için önce sana ve birkaç gönüllüye '
                    'soruldu.',
              ),
            const SizedBox(height: 12),
            if (own)
              const StatusLine(
                kind: StatusKind.info,
                text: 'Bu senin kendi talebin.',
              )
            else ...[
              FilledButton.icon(
                onPressed: onAccept,
                icon: const Icon(Icons.check),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(64),
                  textStyle: theme.textTheme.titleLarge,
                ),
                label: Text(
                  'Talebi Kabul Et',
                  semanticsLabel:
                      '${r.type.label}, ${r.areaLabel}: talebi kabul et',
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onDecline,
                icon: const Icon(Icons.do_not_disturb_on_outlined),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(64),
                  textStyle: theme.textTheme.titleLarge,
                ),
                label: Text(
                  'Şu an müsait değilim',
                  semanticsLabel:
                      '${r.type.label}, ${r.areaLabel}: şu an müsait '
                      'değilim, sıradaki gönüllüye geçsin',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Kabul edilen talep: öğrenciye giden yol haritada; "vardım",
/// "tamamlandı", "bırak". Öğrencinin kesin konumu yalnızca talep bu
/// gönüllüde ve "kabul edildi" durumundayken görünür; yardım bitince ya da
/// talep bırakılınca konum belgesi silinir ve kart kaybolur.
class _ActiveHelpCard extends ConsumerStatefulWidget {
  final HelpRequest request;
  final String volunteerUid;
  final LocationFix? fix;
  final bool demo;
  final void Function(String) onMessage;

  const _ActiveHelpCard({
    required this.request,
    required this.volunteerUid,
    required this.fix,
    required this.demo,
    required this.onMessage,
  });

  @override
  ConsumerState<_ActiveHelpCard> createState() => _ActiveHelpCardState();
}

class _ActiveHelpCardState extends ConsumerState<_ActiveHelpCard> {
  /// Kabul edildiği andaki konum: buradan uzaklaşınca "yola çıktı".
  GeoPoint? _startPoint;

  HelpService get _help => ref.read(helpServiceProvider);
  HelpRequest get _r => widget.request;

  @override
  void didUpdateWidget(covariant _ActiveHelpCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkDeparture();
  }

  @override
  void initState() {
    super.initState();
    _checkDeparture();
  }

  void _checkDeparture() {
    final point = widget.fix?.point;
    if (point == null || _r.departedAt != null) return;
    final start = _startPoint ??= point;
    if (haversineDistance(start, point) >= departureThresholdMeters) {
      _help.markDeparted(_r.id, widget.volunteerUid);
    }
  }

  Future<void> _release() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Talebi bırakmak istiyor musun?'),
        content: const Text(
          'Talep yeniden sıraya döner ve öğrenciye sesli olarak haber '
          'verilir. Öğrencinin konumu senden hemen gizlenir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            style: TextButton.styleFrom(minimumSize: const Size(64, 56)),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(minimumSize: const Size(64, 56)),
            child: const Text('Evet, bırak'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _help.release(_r.id, widget.volunteerUid);
    widget.onMessage(
      'Talebi bıraktın. Talep yeniden sıraya döndü ve öğrenciye haber '
      'verildi.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final graph = ref.watch(routingGraphProvider);
    final location = ref.watch(_helpLocationProvider(_r.id)).value;
    final precise = location != null;
    final lat = _r.approxLatitude, lon = _r.approxLongitude;
    final student = precise
        ? GeoPoint(location.latitude, location.longitude)
        : lat == null || lon == null
        ? null
        : GeoPoint(lat, lon);
    final me = widget.fix?.point;
    final route = me == null || student == null
        ? null
        : volunteerRoute(graph, me, student);

    final where = !precise
        ? 'Öğrencinin kesin konumu henüz paylaşılmadı. Yaklaşık konum: '
              '${_r.areaLabel}.'
        : switch (nearestNode(graph, student!)) {
            (final node, final d) =>
              'Öğrenci ${node.name} noktasına ${approximateDistance(d)}'
                  '${location.accuracyMeters == null ? '' : ' (konum ±${location.accuracyMeters!.round()} metre)'}.',
            null => 'Öğrencinin konumu paylaşıldı.',
          };
    final routeText = route == null
        ? null
        : 'Yol: ${approximateDistance(route.meters)}, yürüyerek yaklaşık '
              '${route.minutes} dakika.';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _r.type.label,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            if (_r.note != null)
              Text('“${_r.note}”', style: theme.textTheme.bodyLarge),
            const SizedBox(height: 8),
            if (student != null)
              VolunteerRouteMap(
                graph: graph,
                volunteer: me,
                student: student,
                precise: precise,
                route: route,
              ),
            StatusLine(
              kind: StatusKind.info,
              icon: Icons.my_location,
              text: where,
            ),
            if (routeText != null)
              StatusLine(
                kind: StatusKind.info,
                icon: Icons.directions_walk,
                text: routeText,
              ),
            const StatusLine(
              kind: StatusKind.info,
              icon: Icons.lock_outline,
              text:
                  'Öğrenci yalnızca adını görür; telefon numaran '
                  'paylaşılmaz. Yardım bitince öğrencinin konumu senden '
                  'gizlenir.',
            ),
            const SizedBox(height: 12),
            if (widget.demo && _r.departedAt == null) ...[
              OutlinedButton.icon(
                onPressed: () => _help.markDeparted(_r.id, widget.volunteerUid),
                icon: const Icon(Icons.science_outlined),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                label: const Text('Demo: yola çıkmış say'),
              ),
              const SizedBox(height: 12),
            ],
            if (_r.arrivedAt == null)
              FilledButton.icon(
                onPressed: () => _help.markArrived(_r.id, widget.volunteerUid),
                icon: const Icon(Icons.where_to_vote_outlined),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(64),
                  textStyle: theme.textTheme.titleLarge,
                ),
                label: const Text('Öğrencinin yanına vardım'),
              )
            else
              const StatusLine(
                kind: StatusKind.good,
                text: 'Öğrencinin yanına vardın; öğrenciye haber verildi.',
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => _help.finish(_r.id, HelpStatus.completed),
              icon: const Icon(Icons.check),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
                textStyle: theme.textTheme.titleLarge,
              ),
              label: const Text('Yardım tamamlandı'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _release,
              icon: const Icon(Icons.undo),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                foregroundColor: theme.colorScheme.error,
              ),
              label: const Text('Talebi bırak'),
            ),
          ],
        ),
      ),
    );
  }
}
