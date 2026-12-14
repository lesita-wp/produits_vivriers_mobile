// Comptes (mot de passe oublié, vérification, suppression), messagerie, avis,
// reçu PDF, preuve de livraison, gains du livreur, versements aux producteurs.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'core.dart';

// =====================================================================
//  MOT DE PASSE OUBLIÉ
// =====================================================================
class MotDePasseOublie extends StatefulWidget {
  final String? identifiant;
  const MotDePasseOublie({super.key, this.identifiant});
  @override
  State<MotDePasseOublie> createState() => _MdpState();
}

class _MdpState extends State<MotDePasseOublie> {
  late final id = TextEditingController(text: widget.identifiant);
  final code = TextEditingController(), pw = TextEditingController(), pw2 = TextEditingController();
  bool codeEnvoye = false, busy = false;

  Future<void> envoyer() async {
    if (id.text.trim().isEmpty) return snack(context, 'Saisissez votre email ou votre numéro de téléphone', err: true);
    setState(() => busy = true);
    String? msg;
    final ok = await run(context, () async => msg = '${(await Api.i.post('/mot-de-passe/oublie', {'identifiant': id.text.trim()}))['message']}');
    if (!mounted) return;
    setState(() {
      busy = false;
      if (ok) codeEnvoye = true;
    });
    if (ok && msg != null) snack(context, msg!);
  }

  Future<void> valider() async {
    if (code.text.trim().length != 6) return snack(context, 'Le code contient 6 chiffres', err: true);
    if (pw.text.length < 8) return snack(context, 'Le mot de passe doit contenir au moins 8 caractères', err: true);
    if (pw.text != pw2.text) return snack(context, 'Les deux mots de passe ne correspondent pas', err: true);
    setState(() => busy = true);
    final ok = await run(
      context,
      () => Api.i.post('/mot-de-passe/reinitialiser', {'identifiant': id.text.trim(), 'code': code.text.trim(), 'password': pw.text, 'password_confirmation': pw2.text}),
      ok: 'Mot de passe modifié : connectez-vous',
    );
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) Navigator.pop(context, id.text.trim());
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Mot de passe oublié')),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Icon(Icons.lock_reset, size: 56, color: kVert),
                const SizedBox(height: 10),
                Text(
                  codeEnvoye
                      ? 'Saisissez le code à 6 chiffres reçu, puis choisissez un nouveau mot de passe.'
                      : 'Indiquez l’email ou le numéro de téléphone de votre compte. Nous vous envoyons un code pour choisir un nouveau mot de passe.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: kGris),
                ),
                const SizedBox(height: 18),
                TextField(controller: id, enabled: !codeEnvoye, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email ou téléphone', prefixIcon: Icon(Icons.alternate_email))),
                if (codeEnvoye) ...[
                  const SizedBox(height: 12),
                  TextField(controller: code, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'Code reçu', prefixIcon: Icon(Icons.pin))),
                  TextField(controller: pw, obscureText: true, decoration: const InputDecoration(labelText: 'Nouveau mot de passe (8 caractères min.)', prefixIcon: Icon(Icons.lock))),
                  const SizedBox(height: 12),
                  TextField(controller: pw2, obscureText: true, decoration: const InputDecoration(labelText: 'Confirmer le mot de passe', prefixIcon: Icon(Icons.lock_outline))),
                ],
                const SizedBox(height: 18),
                FilledButton(onPressed: busy ? null : (codeEnvoye ? valider : envoyer), child: Text(codeEnvoye ? 'Changer le mot de passe' : 'Recevoir un code')),
                if (codeEnvoye) TextButton(onPressed: busy ? null : envoyer, child: const Text('Renvoyer un code')),
              ]),
            ),
          ),
        ),
      );
}

// =====================================================================
//  VÉRIFICATION DE L'EMAIL / DU TÉLÉPHONE
// =====================================================================
bool emailVerifie(Map<String, dynamic>? u) => u != null && u['email_verifie_le'] != null;

/// Envoie un code puis demande de le saisir. [canal] : 'email' ou 'telephone'.
Future<void> verifierCompte(BuildContext c, String canal) async {
  final auth = c.read<Auth>();
  String info = '';
  try {
    info = '${(await Api.i.post('/me/verification/envoyer', {'canal': canal}))['message']}';
  } on ApiError catch (e) {
    if (e.code != 429) {
      if (c.mounted) snack(c, e.message, err: true);
      return;
    }
    info = e.message;
  }
  if (!c.mounted) return;
  final code = TextEditingController();
  final saisi = await showDialog<String>(
    context: c,
    builder: (x) => AlertDialog(
      title: Text(canal == 'email' ? 'Vérifier mon email' : 'Vérifier mon téléphone'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(info, style: const TextStyle(color: kGris)),
        const SizedBox(height: 10),
        TextField(controller: code, autofocus: true, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'Code à 6 chiffres')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(x), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(x, code.text.trim()), child: const Text('Valider')),
      ],
    ),
  );
  if (saisi == null || saisi.isEmpty || !c.mounted) return;
  await run(c, () async {
    final r = await Api.i.post('/me/verification/confirmer', {'canal': canal, 'code': saisi});
    auth.rafraichir(M(r['data']));
  }, ok: canal == 'email' ? 'Email vérifié' : 'Téléphone vérifié');
}

/// Bandeau affiché tant que l'email n'est pas vérifié (obligatoire pour commander).
class BandeauVerification extends StatelessWidget {
  const BandeauVerification({super.key});
  @override
  Widget build(BuildContext c) {
    final u = c.watch<Auth>().user;
    if (u == null || emailVerifie(u)) return const SizedBox.shrink();
    return Card(
      color: const Color(0xFFFFF3E0),
      child: ListTile(
        leading: const Icon(Icons.mark_email_unread_outlined, color: Colors.orange),
        title: const Text('Vérifiez votre adresse email'),
        subtitle: Text('Un code a été envoyé à ${u['email']}. Il faut le saisir pour pouvoir commander.'),
        trailing: TextButton(onPressed: () => verifierCompte(c, 'email'), child: const Text('Vérifier')),
      ),
    );
  }
}

// =====================================================================
//  SUPPRESSION DU COMPTE
// =====================================================================
Future<void> supprimerCompte(BuildContext c) async {
  final pw = TextEditingController();
  final ok = await showDialog<bool>(
    context: c,
    builder: (x) => AlertDialog(
      title: const Text('Supprimer mon compte'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Vos informations personnelles (nom, email, téléphone, adresse) seront effacées et vous ne pourrez plus vous connecter. '
            'L’historique de vos commandes est conservé de façon anonyme pour la comptabilité. Cette action est définitive.'),
        const SizedBox(height: 12),
        TextField(controller: pw, obscureText: true, decoration: const InputDecoration(labelText: 'Votre mot de passe pour confirmer')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Annuler')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.pop(x, true), child: const Text('Supprimer')),
      ],
    ),
  );
  if (ok != true || !c.mounted) return;
  final auth = c.read<Auth>();
  final fait = await run(c, () => Api.i.post('/me/supprimer', {'password': pw.text}), ok: 'Votre compte a été supprimé');
  if (fait) await auth.oublier();
}

// =====================================================================
//  MESSAGERIE D'UNE COMMANDE
// =====================================================================
class DiscussionScreen extends StatefulWidget {
  final dynamic idCommande;
  const DiscussionScreen(this.idCommande, {super.key});
  @override
  State<DiscussionScreen> createState() => _DiscussionState();
}

class _DiscussionState extends State<DiscussionScreen> {
  List<Map<String, dynamic>> msgs = [];
  dynamic moi;
  String? err;
  bool envoi = false;
  Timer? t;
  final champ = TextEditingController();
  final defil = ScrollController();

  @override
  void initState() {
    super.initState();
    charger();
    t = Timer.periodic(const Duration(seconds: 8), (_) => charger());
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  void appliquer(dynamic r) {
    final avant = msgs.length;
    setState(() {
      msgs = L(r['data']);
      moi = r['moi'];
      err = null;
    });
    if (msgs.length != avant) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (defil.hasClients) defil.animateTo(defil.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });
    }
  }

  Future<void> charger() async {
    try {
      final r = await Api.i.get('/discussions/${widget.idCommande}');
      if (mounted) appliquer(r);
    } on ApiError catch (e) {
      if (mounted && msgs.isEmpty) setState(() => err = e.message);
    }
  }

  Future<void> envoyer() async {
    final txt = champ.text.trim();
    if (txt.isEmpty || envoi) return;
    setState(() => envoi = true);
    try {
      final r = await Api.i.post('/discussions/${widget.idCommande}', {'texte': txt});
      champ.clear();
      if (mounted) appliquer(r);
    } on ApiError catch (e) {
      if (mounted) snack(context, e.message, err: true);
    } finally {
      if (mounted) setState(() => envoi = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    const roles = {'client': 'Client', 'producteur': 'Producteur', 'livreur': 'Livreur', 'admin': 'Administrateur'};
    return Scaffold(
      appBar: AppBar(title: Text('Discussion · commande #${widget.idCommande}')),
      body: Column(children: [
        Expanded(
          child: err != null
              ? ErrV(err!, charger)
              : msgs.isEmpty
                  ? const Empty('Aucun message. Écrivez ici pour préciser une adresse, un horaire ou une question sur la commande.')
                  : ListView.builder(
                      controller: defil,
                      padding: const EdgeInsets.all(12),
                      itemCount: msgs.length,
                      itemBuilder: (_, i) {
                        final m = msgs[i];
                        final mien = '${m['id_auteur']}' == '$moi';
                        return Align(
                          alignment: mien ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 300),
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                            decoration: BoxDecoration(
                              color: mien ? kVert : Colors.white,
                              border: mien ? null : Border.all(color: kBord),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              if (!mien)
                                Text('${m['prenom']} · ${roles[m['role']] ?? ''}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kVertFonce)),
                              Text('${m['texte']}', style: TextStyle(color: mien ? Colors.white : null)),
                              const SizedBox(height: 2),
                              Text(dt(m['created_at']), style: TextStyle(fontSize: 10, color: mien ? Colors.white70 : kGris)),
                            ]),
                          ),
                        );
                      },
                    ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: champ,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => envoyer(),
                  decoration: const InputDecoration(hintText: 'Votre message…'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(onPressed: envoi ? null : envoyer, icon: const Icon(Icons.send)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Bouton « Discussion » à placer dans le détail d'une commande.
Widget boutonDiscussion(BuildContext c, dynamic idCommande) => OutlinedButton.icon(
      icon: const Icon(Icons.chat_bubble_outline),
      label: const Text('Discussion sur la commande'),
      onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => DiscussionScreen(idCommande))),
    );

// =====================================================================
//  AVIS ET NOTES
// =====================================================================
class Etoiles extends StatelessWidget {
  final num note;
  final int? nombre;
  final double taille;
  const Etoiles(this.note, {super.key, this.nombre, this.taille = 16});
  @override
  Widget build(BuildContext c) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          Icon(note >= i ? Icons.star : (note >= i - .5 ? Icons.star_half : Icons.star_border), size: taille, color: const Color(0xFFFFB300)),
        if (nombre != null) ...[const SizedBox(width: 4), Text('${note.toStringAsFixed(1)} ($nombre avis)', style: TextStyle(fontSize: taille * .8, color: kGris))],
      ]);
}

/// Résumé des avis (produit ou producteur) renvoyé par l'API dans « avis ».
class ResumeAvis extends StatelessWidget {
  final Map<String, dynamic> avis;
  const ResumeAvis(this.avis, {super.key});
  @override
  Widget build(BuildContext c) {
    final nb = n(avis['nombre']).toInt();
    if (nb == 0) return const Text('Pas encore d’avis', style: TextStyle(color: kGris));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Etoiles(n(avis['moyenne']), nombre: nb),
      for (final a in L(avis['derniers']))
        if ('${a['commentaire'] ?? ''}'.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('« ${a['commentaire']} » — ${a['prenom']}', style: const TextStyle(fontStyle: FontStyle.italic)),
          ),
    ]);
  }
}

class NoterCommande extends StatefulWidget {
  final dynamic id;
  const NoterCommande(this.id, {super.key});
  @override
  State<NoterCommande> createState() => _NoterState();
}

class _NoterState extends State<NoterCommande> {
  List<Map<String, dynamic>> cibles = [];
  final notes = <int, int>{};
  final commentaires = <int, TextEditingController>{};
  bool charge = false, busy = false;

  @override
  void initState() {
    super.initState();
    Api.i.get('/commandes/${widget.id}/avis').then((r) {
      if (!mounted) return;
      setState(() {
        cibles = L(M(r['data'])['cibles']);
        for (var i = 0; i < cibles.length; i++) {
          if (cibles[i]['note'] != null) notes[i] = n(cibles[i]['note']).toInt();
          commentaires[i] = TextEditingController(text: '${cibles[i]['commentaire'] ?? ''}');
        }
        charge = true;
      });
    }).catchError((e) {
      if (mounted) snack(context, '$e', err: true);
    });
  }

  Future<void> envoyer() async {
    if (notes.isEmpty) return snack(context, 'Donnez au moins une note', err: true);
    setState(() => busy = true);
    final ok = await run(context, () => Api.i.post('/commandes/${widget.id}/avis', {
          'avis': [
            for (final e in notes.entries)
              {'cible': cibles[e.key]['cible'], 'id_cible': cibles[e.key]['id_cible'], 'note': e.value, 'commentaire': commentaires[e.key]!.text.trim()},
          ],
        }), ok: 'Merci pour votre avis !');
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext c) {
    const icones = {'PRODUIT': Icons.eco, 'PRODUCTEUR': Icons.agriculture, 'LIVREUR': Icons.delivery_dining};
    return Scaffold(
      appBar: AppBar(title: const Text('Donner mon avis')),
      body: !charge
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              const Text('Vos notes aident les autres clients et permettent aux producteurs de s’améliorer.', style: TextStyle(color: kGris)),
              for (var i = 0; i < cibles.length; i++)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Icon(icones[cibles[i]['cible']] ?? Icons.star, color: kVert),
                        const SizedBox(width: 8),
                        Expanded(child: Text('${cibles[i]['nom']}', style: const TextStyle(fontWeight: FontWeight.w700))),
                      ]),
                      Row(children: [
                        for (var s = 1; s <= 5; s++)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(() => notes[i] = s),
                            icon: Icon((notes[i] ?? 0) >= s ? Icons.star : Icons.star_border, color: const Color(0xFFFFB300), size: 30),
                          ),
                      ]),
                      TextField(controller: commentaires[i], decoration: const InputDecoration(hintText: 'Un commentaire ? (facultatif)')),
                    ]),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(onPressed: busy ? null : envoyer, child: const Text('Envoyer mes avis')),
            ]),
    );
  }
}

// =====================================================================
//  REÇU PDF
// =====================================================================
Future<void> ouvrirRecu(BuildContext c, dynamic id) async {
  await run(c, () async {
    final url = '${(await Api.i.get('/commandes/$id/recu'))['url']}';
    if (!await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) throw ApiError('Impossible d’ouvrir le reçu');
  });
}

// =====================================================================
//  PREUVE DE LIVRAISON (livreur)
// =====================================================================
/// Demande le code du client (ou une photo de la remise) puis confirme la livraison.
Future<bool> livrerAvecPreuve(BuildContext c, dynamic idLivraison) async {
  final code = TextEditingController();
  final choix = await showDialog<String>(
    context: c,
    builder: (x) => AlertDialog(
      title: const Text('Confirmer la livraison'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Demandez au client le code à 4 chiffres affiché dans son application.'),
        const SizedBox(height: 10),
        TextField(
          controller: code,
          autofocus: true,
          keyboardType: TextInputType.number,
          maxLength: 4,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, letterSpacing: 10, fontWeight: FontWeight.w700),
          decoration: const InputDecoration(hintText: '••••', counterText: ''),
        ),
        TextButton.icon(
          onPressed: () => Navigator.pop(x, 'photo'),
          icon: const Icon(Icons.photo_camera),
          label: const Text('Le client n’a pas le code : photo de la remise'),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(x), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(x, 'code'), child: const Text('Valider')),
      ],
    ),
  );
  if (choix == null || !c.mounted) return false;
  if (choix == 'code') {
    if (code.text.trim().length != 4) {
      snack(c, 'Le code contient 4 chiffres', err: true);
      return false;
    }
    return run(c, () => Api.i.post('/livreur/livraisons/$idLivraison/livree', {'code': code.text.trim()}), ok: 'Livraison confirmée par le code du client');
  }
  final photo = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 55, maxWidth: 1280);
  if (photo == null || !c.mounted) return false;
  return run(c, () => Api.i.multi('/livreur/livraisons/$idLivraison/livree', {}, {'photo': photo}), ok: 'Livraison enregistrée avec la photo');
}

// =====================================================================
//  GAINS DU LIVREUR
// =====================================================================
class GainsLivreur extends StatelessWidget {
  const GainsLivreur({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(leading: backBtn(c), title: const Text('Mes gains')),
        body: AsyncV<Map<String, dynamic>>(
          loader: () async => M((await Api.i.get('/livreur/gains'))['data']),
          builder: (x, d, re) => RefreshIndicator(
            onRefresh: re,
            child: ListView(padding: const EdgeInsets.all(12), children: [
              GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: 2, childAspectRatio: 1.6, children: [
                Kpi('Ce mois-ci', fcfa(d['mois']), Icons.calendar_month),
                Kpi('Total gagné', fcfa(d['total']), Icons.account_balance_wallet),
                Kpi('Courses livrées', '${d['nb_courses']}', Icons.local_shipping),
                Kpi('Ma note', n(d['nb_avis']) == 0 ? '—' : '${d['note_moyenne']} / 5', Icons.star),
              ]),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('Vous touchez ${n(d['part_pct']).round()} % des frais de livraison de chaque course livrée.', style: const TextStyle(color: kGris)),
              ),
              const Text('Dernières courses', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              if (L(d['courses']).isEmpty) const Empty('Aucune course livrée pour le moment'),
              for (final cr in L(d['courses']))
                ListTile(
                  leading: const Icon(Icons.check_circle, color: kVert),
                  title: Text('Commande #${cr['id_commande']}'),
                  subtitle: Text('${M(cr['commande'])['adresse_livraison'] ?? ''}\n${dt(cr['date_effective'])}'),
                  isThreeLine: true,
                  trailing: Text(fcfa(cr['gain_livreur']), style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
            ]),
          ),
        ),
      );
}

// =====================================================================
//  VERSEMENTS (producteur)
// =====================================================================
const modesVersement = {'AIRTEL_MONEY': 'Airtel Money', 'MOOV_MONEY': 'Moov Money', 'VIREMENT': 'Virement', 'ESPECES': 'Espèces'};

class VersementsProducteur extends StatelessWidget {
  const VersementsProducteur({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Mes versements')),
        body: AsyncV<Map<String, dynamic>>(
          loader: () async => M((await Api.i.get('/producteur/versements'))['data']),
          builder: (x, d, re) => RefreshIndicator(
            onRefresh: re,
            child: ListView(padding: const EdgeInsets.all(12), children: [
              GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: 2, childAspectRatio: 1.6, children: [
                Kpi('Reste à recevoir', fcfa(d['reste_a_recevoir']), Icons.hourglass_bottom),
                Kpi('Déjà reçu', fcfa(d['deja_verse']), Icons.savings),
                Kpi('Ventes livrées', fcfa(d['ventes_livrees']), Icons.local_shipping),
                Kpi('Net après commission', fcfa(d['net_du']), Icons.payments),
              ]),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('La plateforme garde ${n(d['commission_pct']).round()} % de commission. Les commandes remboursées au client ne sont pas reversées.', style: const TextStyle(color: kGris)),
              ),
              const Text('Ce que pensent vos clients', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: ResumeAvis(M(d['note']))),
              const Text('Versements reçus', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              if (L(d['versements']).isEmpty) const Empty('Aucun versement pour le moment'),
              for (final v in L(d['versements']))
                ListTile(
                  leading: const Icon(Icons.call_received, color: kVert),
                  title: Text(fcfa(v['montant'])),
                  subtitle: Text('${modesVersement[v['mode']] ?? v['mode']}${'${v['reference'] ?? ''}'.isEmpty ? '' : ' · réf. ${v['reference']}'}\n${dt(v['created_at'])}'),
                  isThreeLine: true,
                ),
            ]),
          ),
        ),
      );
}

// =====================================================================
//  VERSEMENTS (administrateur)
// =====================================================================
class VersementsAdmin extends StatelessWidget {
  const VersementsAdmin({super.key});

  Future<void> verser(BuildContext c, Map<String, dynamic> p, Future<void> Function() re) async {
    final montant = TextEditingController(text: '${n(p['reste_a_verser']).round()}');
    final ref = TextEditingController();
    String mode = 'AIRTEL_MONEY';
    final ok = await showDialog<bool>(
      context: c,
      builder: (x) => StatefulBuilder(
        builder: (x, set) => AlertDialog(
          title: Text('Verser à ${p['nom_exploitation']}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: montant, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Montant versé (FCFA)')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: mode,
              decoration: const InputDecoration(labelText: 'Moyen de paiement'),
              items: [for (final e in modesVersement.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => set(() => mode = v ?? mode),
            ),
            const SizedBox(height: 10),
            TextField(controller: ref, decoration: const InputDecoration(labelText: 'Référence de la transaction (facultatif)')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Enregistrer')),
          ],
        ),
      ),
    );
    if (ok != true || !c.mounted) return;
    await call(
      c,
      () => Api.i.post('/admin/versements', {'id_producteur': p['id_producteur'], 'montant': num.tryParse(montant.text.trim()) ?? 0, 'mode': mode, 'reference': ref.text.trim()}),
      re,
      'Versement enregistré : le producteur est prévenu',
    );
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Versements aux producteurs')),
        body: AsyncV<Map<String, dynamic>>(
          loader: () async => M((await Api.i.get('/admin/finances'))['data']),
          builder: (x, d, re) {
            final ps = L(d['producteurs']);
            final t = M(d['totaux']);
            return RefreshIndicator(
              onRefresh: re,
              child: ListView(padding: const EdgeInsets.all(12), children: [
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.account_balance, color: kVert),
                    title: Text('Reste à verser : ${fcfa(t['reste_a_verser'])}'),
                    subtitle: Text('Déjà versé : ${fcfa(t['deja_verse'])}'),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text('Faites le transfert (Airtel Money, Moov Money, virement…), puis enregistrez-le ici : le producteur voit son solde et reçoit une notification.', style: TextStyle(color: kGris)),
                ),
                if (ps.isEmpty) const Empty('Aucune vente pour le moment'),
                for (final p in ps)
                  Card(
                    child: ListTile(
                      title: Text('${p['nom_exploitation']}'),
                      subtitle: Text('Net dû : ${fcfa(p['net_a_reverser'])} · versé : ${fcfa(p['deja_verse'])}'),
                      trailing: n(p['reste_a_verser']) > 0
                          ? FilledButton.tonal(onPressed: () => verser(x, p, re), child: Text(fcfa(p['reste_a_verser'])))
                          : const Icon(Icons.check_circle, color: kVert),
                    ),
                  ),
              ]),
            );
          },
        ),
      );
}
