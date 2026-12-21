// Suivi GPS du livreur, carte de suivi, notifications du téléphone et remboursements.
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'core.dart';

// =====================================================================
//  NOTIFICATIONS DANS LA BARRE DU TÉLÉPHONE
//  Chaque nouvelle notification reçue du serveur s'affiche aussi comme
//  une notification Android (son, bannière, barre d'état).
// =====================================================================
class NotifSysteme {
  NotifSysteme._();
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _pret = false;

  static Future<void> init() async {
    if (_pret || kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
        onDidReceiveNotificationResponse: (_) => ouvrirNotifications(),
      );
      _pret = true;
    } catch (_) {}
  }

  /// Demande l'autorisation d'afficher des notifications (Android 13 et plus).
  static Future<void> demanderAutorisation() async {
    if (!_pret) return;
    try {
      await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    } catch (_) {}
  }

  static Future<void> afficher(int id, String titre, String message) async {
    if (!_pret) return;
    try {
      await _plugin.show(
        id: id,
        title: titre,
        body: message,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'commandes',
            'Commandes et livraisons',
            channelDescription: 'Suivi des commandes, livraisons et remboursements',
            importance: Importance.high,
            priority: Priority.high,
            color: kVert,
            styleInformation: BigTextStyleInformation(message),
          ),
        ),
      );
    } catch (_) {}
  }
}

// =====================================================================
//  PARTAGE DE LA POSITION DU LIVREUR PENDANT LA COURSE
//  Démarre quand la course est « en cours », s'arrête à la livraison.
//  Un service Android garde le GPS actif même écran verrouillé.
// =====================================================================
class SuiviLivreur {
  SuiviLivreur._();
  static final i = SuiviLivreur._();

  StreamSubscription<Position>? _flux;
  dynamic _id;
  DateTime _dernierEnvoi = DateTime(2000);
  final actif = ValueNotifier<bool>(false);
  final derniereMaj = ValueNotifier<DateTime?>(null);
  String? erreur;

  bool suit(dynamic id) => actif.value && '$_id' == '$id';

  /// Renvoie null si le partage a démarré, sinon un message d'erreur lisible.
  Future<String?> demarrer(dynamic id) async {
    if (suit(id)) return null;
    await arreter();
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return 'Activez la localisation (GPS) du téléphone pour que le client vous suive.';
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied) return 'Autorisez la localisation pour partager votre position avec le client.';
      if (p == LocationPermission.deniedForever) return 'La localisation est bloquée : autorisez-la dans les réglages du téléphone.';
    } catch (e) {
      return 'Localisation indisponible : $e';
    }

    _id = id;
    final reglages = defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 15,
            intervalDuration: const Duration(seconds: 10),
            foregroundNotificationConfig: const ForegroundNotificationConfig(
              notificationTitle: 'Course en cours',
              notificationText: 'Votre position est partagée avec le client jusqu’à la livraison.',
              enableWakeLock: true,
            ),
          )
        : const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 15);
    _flux = Geolocator.getPositionStream(locationSettings: reglages).listen((p) => _envoyer(p), onError: (_) {});
    actif.value = true;
    Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high))
        .then((p) => _envoyer(p, force: true))
        .catchError((_) {});
    return null;
  }

  Future<void> _envoyer(Position p, {bool force = false}) async {
    final id = _id;
    if (id == null) return;
    final maintenant = DateTime.now();
    if (!force && maintenant.difference(_dernierEnvoi) < const Duration(seconds: 10)) return;
    _dernierEnvoi = maintenant;
    try {
      await Api.i.post('/livreur/livraisons/$id/position', {
        'latitude': p.latitude,
        'longitude': p.longitude,
        'precision': p.accuracy.round().clamp(0, 65000),
      });
      derniereMaj.value = maintenant;
    } on ApiError catch (e) {
      // Course terminée ou retirée : on arrête de partager.
      if (e.code == 403 || e.code == 404 || e.code == 409) await arreter();
    } catch (_) {
      // Pas de réseau : on réessaiera à la prochaine position.
    }
  }

  Future<void> arreter() async {
    await _flux?.cancel();
    _flux = null;
    _id = null;
    actif.value = false;
    derniereMaj.value = null;
  }
}

/// Bandeau affiché au livreur pendant la course.
class BandeauPartage extends StatelessWidget {
  final dynamic id;
  const BandeauPartage(this.id, {super.key});
  @override
  Widget build(BuildContext c) => ValueListenableBuilder<bool>(
        valueListenable: SuiviLivreur.i.actif,
        builder: (_, actif, _) {
          final ok = actif && SuiviLivreur.i.suit(id);
          return Card(
            color: ok ? kVertClair : kAccentClair,
            child: ListTile(
              leading: Icon(ok ? Icons.my_location : Icons.location_disabled, color: ok ? kVert : kAccentFonce),
              title: Text(ok ? 'Position partagée avec le client' : 'Position non partagée'),
              subtitle: ok
                  ? ValueListenableBuilder<DateTime?>(
                      valueListenable: SuiviLivreur.i.derniereMaj,
                      builder: (_, d, _) => Text(d == null ? 'Recherche du signal GPS…' : 'Dernier envoi à ${_heure(d)}'),
                    )
                  : const Text('Le client ne voit pas où vous êtes.'),
              trailing: ok
                  ? null
                  : TextButton(
                      onPressed: () async {
                        final err = await SuiviLivreur.i.demarrer(id);
                        if (err != null && c.mounted) snack(c, err, err: true);
                      },
                      child: const Text('Activer'),
                    ),
            ),
          );
        },
      );
}

String _heure(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}:${d.second.toString().padLeft(2, '0')}';

// =====================================================================
//  CARTE DE SUIVI (client et administrateur)
// =====================================================================
class CarteLivreur extends StatefulWidget {
  /// La commande telle que renvoyée par l'API (avec « livraison »).
  final Map<String, dynamic> commande;
  const CarteLivreur(this.commande, {super.key});
  @override
  State<CarteLivreur> createState() => _CarteLivreurState();
}

class _CarteLivreurState extends State<CarteLivreur> {
  final _carte = MapController();
  bool _suivre = true;

  Map<String, dynamic> get _liv => M(widget.commande['livraison']);
  LatLng? get _pos {
    final lat = num.tryParse('${_liv['latitude']}'), lng = num.tryParse('${_liv['longitude']}');
    return lat == null || lng == null ? null : LatLng(lat.toDouble(), lng.toDouble());
  }

  @override
  void didUpdateWidget(CarteLivreur old) {
    super.didUpdateWidget(old);
    final p = _pos;
    if (p != null && _suivre) {
      try {
        _carte.move(p, _carte.camera.zoom);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext c) {
    final p = _pos;
    final livreur = M(M(_liv['livreur'])['user']);
    final trajet = [
      for (final t in (_liv['trajet'] is List ? _liv['trajet'] as List : const []))
        if (t is List && t.length == 2) LatLng(n(t[0]).toDouble(), n(t[1]).toDouble()),
    ];
    final maj = DateTime.tryParse('${_liv['date_position'] ?? ''}');

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
          child: Row(children: [
            const Icon(Icons.delivery_dining, color: kVert),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(livreur.isEmpty ? 'Votre livreur est en route' : '${nm(livreur)} est en route', style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  p == null ? 'En attente de la position du livreur…' : 'Position mise à jour ${_depuis(maj)}',
                  style: const TextStyle(fontSize: 12, color: kGris),
                ),
              ]),
            ),
            if ('${livreur['telephone'] ?? ''}'.isNotEmpty)
              IconButton.filledTonal(
                tooltip: 'Appeler le livreur',
                icon: const Icon(Icons.call),
                onPressed: estMonNumero(c, '${livreur['telephone'] ?? ''}') ? null : () => launchUrl(Uri.parse('tel:${livreur['telephone']}')),
              ),
          ]),
        ),
        SizedBox(
          height: 240,
          child: p == null
              ? Container(
                  color: kFond,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(24),
                  child: const Text('La carte apparaîtra dès que le livreur partagera sa position.', textAlign: TextAlign.center, style: TextStyle(color: kGris)),
                )
              : Stack(children: [
                  FlutterMap(
                    mapController: _carte,
                    options: MapOptions(
                      initialCenter: p,
                      initialZoom: 15,
                      onPositionChanged: (_, geste) {
                        if (geste && _suivre) setState(() => _suivre = false);
                      },
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.example.produits_vivriers_mobile',
                      ),
                      if (trajet.length > 1)
                        PolylineLayer(polylines: [Polyline(points: trajet, strokeWidth: 4, color: kVert.withValues(alpha: .7))]),
                      MarkerLayer(markers: [
                        Marker(
                          point: p,
                          width: 46,
                          height: 46,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(color: kVert, width: 3),
                              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6)],
                            ),
                            child: const Icon(Icons.two_wheeler, color: kVert, size: 24),
                          ),
                        ),
                      ]),
                      SimpleAttributionLayer.singleLink(
                        text: 'OpenStreetMap',
                        onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
                      ),
                    ],
                  ),
                  if (!_suivre)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: FloatingActionButton.small(
                        heroTag: null,
                        tooltip: 'Recentrer sur le livreur',
                        onPressed: () {
                          setState(() => _suivre = true);
                          _carte.move(p, 15);
                        },
                        child: const Icon(Icons.center_focus_strong),
                      ),
                    ),
                ]),
        ),
      ]),
    );
  }
}

String _depuis(DateTime? d) {
  if (d == null) return '';
  final s = DateTime.now().difference(d).inSeconds;
  if (s < 0 || s < 20) return 'à l’instant';
  if (s < 60) return 'il y a $s s';
  if (s < 3600) return 'il y a ${s ~/ 60} min';
  return 'à ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

// =====================================================================
//  REMBOURSEMENTS
// =====================================================================

/// Le client peut demander un remboursement sur une commande livrée (48 h) ou dont la livraison a échoué.
bool peutDemanderRemboursement(Map<String, dynamic> d) {
  if (M(d['remboursement']).isNotEmpty) return false;
  if (M(d['paiement'])['statut'] != 'ACCEPTE') return false;
  if (d['statut'] == 'ECHOUEE') return true;
  if (d['statut'] != 'LIVREE') return false;
  final livreLe = DateTime.tryParse('${M(d['livraison'])['date_effective'] ?? ''}');
  return livreLe == null || DateTime.now().difference(livreLe) < const Duration(hours: 48);
}

/// État de la demande, affiché au client et à l'administrateur.
class CarteRemboursement extends StatelessWidget {
  final Map<String, dynamic> r;
  const CarteRemboursement(this.r, {super.key});
  @override
  Widget build(BuildContext c) {
    final s = '${r['statut']}';
    final (couleur, icone, titre) = switch (s) {
      'ACCEPTE' => (kVert, Icons.check_circle, 'Remboursement accepté'),
      'REFUSE' => (kRouge, Icons.cancel, 'Remboursement refusé'),
      _ => (kAccentFonce, Icons.hourglass_top, 'Demande de remboursement en examen'),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icone, color: couleur),
            const SizedBox(width: 8),
            Expanded(child: Text(titre, style: TextStyle(fontWeight: FontWeight.w700, color: couleur))),
            Text(fcfa(r['montant']), style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 8),
          Text('Motif : ${r['motif']}'),
          if (r['retour_produits'] == 1 || r['retour_produits'] == true) const Text('Le client souhaite rendre les produits.', style: TextStyle(fontWeight: FontWeight.w600)),
          if ('${r['reponse'] ?? ''}'.isNotEmpty) ...[const SizedBox(height: 4), Text('Réponse : ${r['reponse']}')],
          if ('${r['reference'] ?? ''}'.isNotEmpty) ...[const SizedBox(height: 4), Text('Référence : ${r['reference']}', style: const TextStyle(color: kGris, fontSize: 12))],
          if (s == 'DEMANDE') const Padding(padding: EdgeInsets.only(top: 6), child: Text('Réponse sous 48 h. Vous serez prévenu par notification et par email.', style: TextStyle(color: kGris, fontSize: 12))),
        ]),
      ),
    );
  }
}

/// Formulaire de demande de remboursement (client).
Future<void> demanderRemboursement(BuildContext c, dynamic idCommande, Future<void> Function() reload) async {
  const raisons = ['Produits abîmés ou pas frais', 'Produits manquants', 'Produits différents de la commande', 'Commande jamais reçue'];
  String? choix;
  bool retour = false;
  final details = TextEditingController();
  final ok = await showModalBottomSheet<bool>(
    context: c,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (x) => StatefulBuilder(
      builder: (x, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(x).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Signaler un problème', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('L’administrateur examine votre demande et vous rembourse sur le numéro utilisé pour payer.', style: TextStyle(color: kGris)),
          const SizedBox(height: 12),
          RadioGroup<String>(
            groupValue: choix,
            onChanged: (v) => set(() => choix = v),
            child: Column(children: [
              for (final r in raisons) RadioListTile<String>(contentPadding: EdgeInsets.zero, dense: true, value: r, title: Text(r)),
            ]),
          ),
          TextField(controller: details, maxLines: 2, decoration: const InputDecoration(labelText: 'Précisions (facultatif)')),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: retour,
            onChanged: (v) => set(() => retour = v ?? false),
            title: const Text('Je souhaite rendre les produits'),
            subtitle: const Text('L’administrateur organisera la reprise avec le livreur.'),
          ),
          const SizedBox(height: 14),
          FilledButton(onPressed: choix == null ? null : () => Navigator.pop(x, true), child: const Text('Envoyer la demande')),
        ]),
      ),
    ),
  );
  if (ok != true || !c.mounted) return;
  final motif = [choix!, if (details.text.trim().isNotEmpty) details.text.trim()].join(' — ');
  await call(c, () => Api.i.post('/commandes/$idCommande/remboursement', {'motif': motif, 'retour_produits': retour}), reload, 'Demande envoyée');
}

/// Écran de l'administrateur : demandes à traiter et historique.
class RemboursementsScreen extends StatelessWidget {
  const RemboursementsScreen({super.key});
  @override
  Widget build(BuildContext c) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(title: const Text('Remboursements'), bottom: const TabBar(tabs: [Tab(text: 'À traiter'), Tab(text: 'Traités')])),
          body: const TabBarView(children: [_ListeRemb('DEMANDE'), _ListeRemb('TRAITE')]),
        ),
      );
}

class _ListeRemb extends StatelessWidget {
  final String statut;
  const _ListeRemb(this.statut);
  @override
  Widget build(BuildContext c) => AsyncV<List<Map<String, dynamic>>>(
        loader: () async => L((await Api.i.get('/admin/remboursements', {'statut': statut}))['data']),
        builder: (x, l, re) => RefreshIndicator(
          onRefresh: re,
          child: l.isEmpty
              ? ListView(children: [Empty(statut == 'DEMANDE' ? 'Aucune demande en attente' : 'Aucun remboursement traité')])
              : ListView(padding: const EdgeInsets.all(10), children: [
                  for (final r in l) _CarteAdminRemb(r, re),
                ]),
        ),
      );
}

class _CarteAdminRemb extends StatelessWidget {
  final Map<String, dynamic> r;
  final Future<void> Function() re;
  const _CarteAdminRemb(this.r, this.re);
  @override
  Widget build(BuildContext c) {
    final cmd = M(r['commande']);
    final client = M(M(cmd['client'])['user']);
    final id = r['id'];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 2),
        child: Text(
          '${nm(client)} → ${M(cmd['producteur'])['nom_exploitation'] ?? ''}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      CarteRemboursement(r),
      if (r['statut'] == 'DEMANDE')
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.close),
                label: const Text('Refuser'),
                onPressed: () async {
                  final m = await askText(c, 'Motif du refus', label: 'Ex : produits conformes à la livraison');
                  if (m != null && m.isNotEmpty && c.mounted) {
                    await call(c, () => Api.i.post('/admin/remboursements/$id/refuser', {'reponse': m}), re, 'Demande refusée');
                  }
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(Icons.check),
                label: const Text('Rembourser'),
                onPressed: () async {
                  if (await confirm(c, 'Rembourser ${fcfa(r['montant'])} au client ?') && c.mounted) {
                    await call(c, () => Api.i.post('/admin/remboursements/$id/accepter', {}), re, 'Client remboursé');
                  }
                },
              ),
            ),
          ]),
        ),
    ]);
  }
}
