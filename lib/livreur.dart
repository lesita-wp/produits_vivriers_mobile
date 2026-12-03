import 'package:flutter/material.dart';
import 'core.dart';

class LivreurHome extends StatelessWidget {
  const LivreurHome({super.key});
  @override
  Widget build(BuildContext c) => const Shell([
        ('Mes courses', Icons.local_shipping, Courses(false)),
        ('Historique', Icons.history, Courses(true)),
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
              loader: () async => L((await Api.i.get('/livreur/livraisons', {'historique': histo ? 1 : null}))['data']),
              builder: (x, l, re) => RefreshIndicator(
                onRefresh: re,
                child: l.isEmpty
                    ? ListView(children: [Empty(histo ? 'Aucune livraison effectuée' : 'Aucune course assignée pour le moment.\nL’administrateur vous en attribuera.')])
                    : ListView(padding: const EdgeInsets.all(8), children: [
                        for (final m in l)
                          Card(
                            child: ListTile(
                              title: Text('Commande #${m['commande_id']}'),
                              subtitle: Text('Client : ${nm(M(M(M(m['commande'])['client'])['user']))}\n${M(m['commande'])['adresse_livraison'] ?? ''}'),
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
  @override
  Widget build(BuildContext c) => CmdDetail(
        '/livreur/livraisons/$id',
        'Course #$id',
        pick: (d) => {...M(d['commande']), 'livraison': d},
        (x, d, re) {
          final s = d['statut'];
          final pa = M(M(d['commande'])['paiement']);
          final aEncaisser = pa['mode'] == 'ESPECES' && pa['statut'] == 'EN_ATTENTE';
          return [
            Card(
              color: aEncaisser ? Colors.orange.shade100 : Colors.green.shade50,
              child: ListTile(leading: Icon(aEncaisser ? Icons.payments : Icons.check_circle), title: Text(aEncaisser ? 'À encaisser : ${fcfa(M(d['commande'])['montant_total'])}' : 'Déjà payé en ligne')),
            ),
            if (s == 'ASSIGNEE') FilledButton.icon(icon: const Icon(Icons.two_wheeler), label: const Text('Démarrer la course'), onPressed: () => call(x, () => Api.i.post('/livreur/livraisons/$id/demarrer', {}), re, 'Course démarrée')),
            if (s == 'EN_COURS') ...[
              FilledButton.icon(icon: const Icon(Icons.check), label: const Text('Livré avec succès'), onPressed: () => call(x, () => Api.i.post('/livreur/livraisons/$id/livree', {}), re, 'Livraison confirmée')),
              const SizedBox(height: 8),
              OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: Colors.red), icon: const Icon(Icons.close), label: const Text('Échec de livraison'), onPressed: () async {
                final n = await askText(x, 'Raison de l’échec', label: 'Ex : client injoignable');
                if (n != null && x.mounted) await call(x, () => Api.i.post('/livreur/livraisons/$id/echec', {'note': n}), re, 'Échec enregistré');
              }),
            ],
            if (s == 'ECHOUEE') FilledButton.tonalIcon(icon: const Icon(Icons.refresh), label: const Text('Nouvelle tentative'), onPressed: () => call(x, () => Api.i.post('/livreur/livraisons/$id/relancer', {}), re, 'Nouvelle tentative lancée')),
          ];
        },
      );
}