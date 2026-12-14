import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'core.dart';
import 'echanges.dart';
import 'suivi.dart';

class LivreurHome extends StatelessWidget {
  const LivreurHome({super.key});
  @override
  Widget build(BuildContext c) => const Shell([
        ('Mes courses', Icons.local_shipping, Courses(false)),
        ('Historique', Icons.history, Courses(true)),
        ('Gains', Icons.account_balance_wallet, GainsLivreur()),
        ('Profil', Icons.person, ProfilTab()),
      ]);
}

class Courses extends StatelessWidget {
  final bool histo;
  const Courses(this.histo, {super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
                appBar: AppBar(leading: backBtn(c), title: Text(histo ? 'Livraisons effectuées' : 'Courses à effectuer')),
        body: Column(children: [
          if (!histo) const StatutBanner(),
          Expanded(
            child: AsyncV<List<Map<String, dynamic>>>(
              loader: () async {
                final l = L((await Api.i.get('/livreur/livraisons', {'historique': histo ? 1 : null}))['data']);
                final enCours = l.where((m) => m['statut'] == 'EN_COURS');
                if (!histo && enCours.isNotEmpty) SuiviLivreur.i.demarrer(enCours.first['id']);
                return l;
              },
              builder: (x, l, re) => RefreshIndicator(
                onRefresh: re,
                child: l.isEmpty
                    ? ListView(children: [Empty(histo ? 'Aucune livraison effectuée' : 'Aucune course assignée pour le moment.\nL’administrateur vous en attribuera.')])
                    : ListView(padding: const EdgeInsets.all(8), children: [
                        for (final m in l)
                          Card(
                            child: ListTile(
                              title: Text('Commande #${m['commande_id']}'),
                              subtitle: Text('Client : ${nm(M(M(M(m['commande'])['client'])['user']))}\n${M(m['commande'])['adresse_livraison'] ?? ''}\n'
                                  '${m['perissable'] == true ? '❄ Périssable · ' : ''}Gain : ${fcfa(m['gain_estime'])}'),
                              isThreeLine: true,
                              trailing: SChip('${m['statut']}'),
                              onTap: () async {
                                await Navigator.push(x, MaterialPageRoute(builder: (_) => LivDetail(m['id'])));
                                re();
                              },
                            ),
                          ),
                      ]),
              ),
            ),
          ),
        ]),
      );
}

class LivDetail extends StatelessWidget {
  final dynamic id;
  const LivDetail(this.id, {super.key});

  /// Démarre (ou relance) le partage de position, et prévient le livreur si le GPS est refusé.
  static Future<void> partager(BuildContext x, dynamic id) async {
    final err = await SuiviLivreur.i.demarrer(id);
    if (err != null && x.mounted) snack(x, err, err: true);
  }

  @override
  Widget build(BuildContext c) => CmdDetail(
        '/livreur/livraisons/$id',
        'Course #$id',
        pick: (d) => {...M(d['commande']), 'livraison': d},
        (x, d, re) {
          final s = d['statut'];
          final cmd = M(d['commande']);
          final pa = M(cmd['paiement']);
          final aEncaisser = pa['mode'] == 'ESPECES' && pa['statut'] == 'EN_ATTENTE';
          final adresse = '${cmd['adresse_livraison'] ?? ''}';

          // La position n'est partagée que pendant la course.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (s == 'EN_COURS' && !SuiviLivreur.i.suit(id)) {
              partager(x, id);
            } else if (s != 'EN_COURS' && SuiviLivreur.i.suit(id)) {
              SuiviLivreur.i.arreter();
            }
          });

          return [
            Card(
              child: ListTile(
                leading: Icon(aEncaisser ? Icons.payments : Icons.check_circle),
                title: Text(aEncaisser ? 'À encaisser : ${fcfa(cmd['montant_total'])}' : 'Déjà payé en ligne'),
                subtitle: Text('Votre gain pour cette course : ${fcfa(d['gain_estime'])}'),
              ),
            ),
            if (d['perissable'] == true)
              const Card(
                color: Color(0xFFE3F2FD),
                child: ListTile(
                  leading: Icon(Icons.ac_unit, color: Colors.blue),
                  title: Text('Produits périssables'),
                  subtitle: Text('Gardez-les au frais (glacière) et livrez sans détour.'),
                ),
              ),
            if (s == 'EN_COURS') BandeauPartage(id),
            if (adresse.isNotEmpty && (s == 'ACCEPTEE' || s == 'EN_COURS'))
              OutlinedButton.icon(
                icon: const Icon(Icons.directions),
                label: const Text('Itinéraire vers le client'),
                onPressed: () => launchUrl(
                  Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(adresse)}'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            const SizedBox(height: 8),
            if (s == 'ASSIGNEE' || s == 'PLANIFIEE')
              FilledButton.icon(
                icon: const Icon(Icons.thumb_up),
                label: const Text('Accepter la course'),
                onPressed: () => call(x, () => Api.i.post('/livreur/livraisons/$id/accepter', {}), re, 'Course acceptée'),
              ),
            if (s == 'ACCEPTEE')
              FilledButton.icon(
                icon: const Icon(Icons.two_wheeler),
                label: const Text('Démarrer la course'),
                onPressed: () async {
                  await call(x, () => Api.i.post('/livreur/livraisons/$id/demarrer', {}), re, 'Course démarrée : le client vous suit sur la carte');
                  if (x.mounted) await partager(x, id);
                },
              ),
            if (s == 'EN_COURS') ...[
              FilledButton.icon(
                icon: const Icon(Icons.check),
                label: const Text('Livré avec succès'),
                onPressed: () async {
                  if (await livrerAvecPreuve(x, id)) {
                    await SuiviLivreur.i.arreter();
                    await re();
                  }
                },
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(icon: const Icon(Icons.close), label: const Text('Échec de livraison'), onPressed: () async {
                final n = await askText(x, 'Raison de l’échec', label: 'Ex : client injoignable');
                if (n != null && x.mounted) {
                  await call(x, () => Api.i.post('/livreur/livraisons/$id/echec', {'note': n}), re, 'Échec enregistré');
                  await SuiviLivreur.i.arreter();
                }
              }),
            ],
            if (s != 'LIVREE') boutonDiscussion(x, d['commande_id']),
            if (s == 'ECHOUEE')
              FilledButton.tonalIcon(
                icon: const Icon(Icons.refresh),
                label: const Text('Nouvelle tentative'),
                onPressed: () async {
                  await call(x, () => Api.i.post('/livreur/livraisons/$id/relancer', {}), re, 'Nouvelle tentative lancée');
                  if (x.mounted) await partager(x, id);
                },
              ),
          ];
        },
      );
}
