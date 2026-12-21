// Comptes (mot de passe oublié, vérification, suppression), messagerie, avis,
// reçu PDF, preuve de livraison, gains du livreur, abonnement et portefeuille (producteurs, livreurs).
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
    if (id.text.trim().isEmpty) return snack(context, 'Saisissez l’adresse email de votre compte', err: true);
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
                      ? 'Saisissez le code à 6 chiffres reçu dans votre boîte email (regardez aussi dans les spams), puis choisissez un nouveau mot de passe.'
                      : 'Indiquez l’email de votre compte. Nous vous envoyons par email un code pour choisir un nouveau mot de passe.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: kGris),
                ),
                const SizedBox(height: 18),
                TextField(controller: id, enabled: !codeEnvoye, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Adresse email du compte', prefixIcon: Icon(Icons.alternate_email))),
                if (codeEnvoye) ...[
                  const SizedBox(height: 12),
                  TextField(controller: code, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'Code reçu par email', prefixIcon: Icon(Icons.pin))),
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
        FilledButton(style: FilledButton.styleFrom(backgroundColor: kRouge), onPressed: () => Navigator.pop(x, true), child: const Text('Supprimer')),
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
      appBar: AppBar(title: const Text('Discussion')),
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
          Icon(note >= i ? Icons.star : (note >= i - .5 ? Icons.star_half : Icons.star_border), size: taille, color: kAccent),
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
    if (nb == 0) return const SizedBox.shrink(); // aucun avis : on n'affiche rien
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
    const icones = {'PRODUIT': Icons.shopping_basket_outlined, 'PRODUCTEUR': Icons.agriculture, 'LIVREUR': Icons.delivery_dining};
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
                            icon: Icon((notes[i] ?? 0) >= s ? Icons.star : Icons.star_border, color: kAccent, size: 30),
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
                child: Text('Vous touchez ${n(d['part_pct']).round()} % des frais de livraison de chaque course livrée : l’argent arrive dans votre portefeuille.', style: const TextStyle(color: kGris)),
              ),
              const BandeauAbonnement(),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.account_balance_wallet, color: kVert),
                  title: const Text('Mon portefeuille'),
                  subtitle: const Text('Retirer mon argent, reverser les espèces encaissées'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(x, MaterialPageRoute(builder: (_) => const PortefeuilleScreen())),
                ),
              ),
              const Text('Dernières courses', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              if (L(d['courses']).isEmpty) const Empty('Aucune course livrée pour le moment'),
              for (final cr in L(d['courses']))
                ListTile(
                  leading: const Icon(Icons.check_circle, color: kVert),
                  title: Text('Livraison du ${dt(cr['date_effective'])}'),
                  subtitle: Text('${M(cr['commande'])['adresse_livraison'] ?? ''}'),
                  trailing: Text(fcfa(cr['gain_livreur']), style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
            ]),
          ),
        ),
      );
}

// =====================================================================
//  ABONNEMENT (producteur : 20 000 FCFA / mois, livreur : 10 000 FCFA / mois)
// =====================================================================
const modesMobile = {'AIRTEL_MONEY': 'Airtel Money', 'MOOV_MONEY': 'Moov Money'};

/// Bandeau rappelant l'état de l'abonnement (rien pour les clients et l'admin).
class BandeauAbonnement extends StatelessWidget {
  const BandeauAbonnement({super.key});
  @override
  Widget build(BuildContext c) {
    final u = M(c.watch<Auth>().user);
    final ab = M(u['abonnement']);
    final profil = M(u[u['role']]);
    if (ab.isEmpty || profil['statut'] != 'VALIDE') return const SizedBox.shrink();
    final ok = ab['a_jour'] == true;
    final bientot = ok && n(ab['jours_restants']) <= 5;
    if (ok && !bientot) return const SizedBox.shrink();
    return Card(
      color: ok ? kAccentClair : kRougeClair,
      child: ListTile(
        leading: Icon(Icons.workspace_premium, color: ok ? kAccentFonce : kRouge),
        title: Text(ok ? 'Abonnement : plus que ${n(ab['jours_restants']).round()} jour(s)' : 'Abonnement pas à jour', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(ok ? 'Pensez à le renouveler pour garder l’accès.' : 'Vous n’avez plus accès à la plateforme. Payez votre abonnement pour continuer.'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const AbonnementScreen())),
      ),
    );
  }
}

class AbonnementScreen extends StatefulWidget {
  const AbonnementScreen({super.key});
  @override
  State<AbonnementScreen> createState() => _AbonnementState();
}

class _AbonnementState extends State<AbonnementScreen> {
  int r = 0, mois = 1;
  String mode = 'AIRTEL_MONEY';
  final tel = TextEditingController();
  bool busy = false;

  Future<void> payer(num tarif) async {
    if (tel.text.trim().isEmpty) return snack(context, 'Saisissez le numéro qui paie', err: true);
    final auth = context.read<Auth>();
    setState(() => busy = true);
    final ok = await run(context, () async {
      await Api.i.post('/me/abonnement', {'nb_mois': mois, 'mode': mode, 'telephone': tel.text.trim()});
      auth.rafraichir(M((await Api.i.get('/me'))['data']));
    }, ok: 'Abonnement payé : merci !');
    if (!mounted) return;
    setState(() {
      busy = false;
      if (ok) r++;
    });
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Mon abonnement')),
        body: AsyncV<Map<String, dynamic>>(
          key: ValueKey(r),
          loader: () async => M((await Api.i.get('/me/abonnement'))['data']),
          builder: (x, d, re) {
            final tarif = n(d['tarif_mensuel']);
            final ok = d['a_jour'] == true;
            final durees = L(d['durees']).isEmpty ? [1, 2, 3, 5, 6, 12] : (d['durees'] as List).map((e) => n(e).toInt()).toList();
            return ListView(padding: const EdgeInsets.all(16), children: [
              Card(
                color: ok ? kVertClair : kRougeClair,
                child: ListTile(
                  leading: Icon(ok ? Icons.verified : Icons.block, color: ok ? kVert : kRouge),
                  title: Text(ok ? 'Abonnement à jour' : 'Abonnement pas à jour', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(ok
                      ? 'Valable jusqu’au ${jour(d['date_fin'])} (${n(d['jours_restants']).round()} jour(s)).'
                      : 'Sans abonnement à jour, vous n’avez plus accès à la plateforme.'),
                ),
              ),
              const SizedBox(height: 8),
              Text('Tarif : ${fcfa(tarif)} par mois. Payez pour 1 mois ou plusieurs d’un coup : le prix est multiplié par le nombre de mois.', style: const TextStyle(color: kGris, height: 1.4)),
              const SizedBox(height: 16),
              const Text('Combien de mois ?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in durees) ChoiceChip(label: Text(m == 12 ? '1 an' : '$m mois'), selected: mois == m, onSelected: (_) => setState(() => mois = m)),
              ]),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: mode,
                decoration: const InputDecoration(labelText: 'Payer avec'),
                items: [for (final e in modesMobile.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => setState(() => mode = v ?? mode),
              ),
              const SizedBox(height: 12),
              tf(tel, 'Numéro qui paie', type: TextInputType.phone),
              SizedBox(
                height: 50,
                child: FilledButton(
                  onPressed: busy ? null : () => payer(tarif),
                  child: Text('Payer ${fcfa(tarif * mois)} (${mois == 12 ? '1 an' : '$mois mois'})'),
                ),
              ),
              const SizedBox(height: 24),
              const Text('Mes paiements', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              if (L(d['historique']).isEmpty) const Empty('Aucun paiement pour le moment'),
              for (final h in L(d['historique']))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.receipt_long, color: kVert),
                  title: Text('${h['nb_mois']} mois · ${h['mode'] == 'OFFERT' ? 'offert' : fcfa(h['montant'])}'),
                  subtitle: Text('Du ${jour(h['date_debut'])} au ${jour(h['date_fin'])}'),
                ),
            ]);
          },
        ),
      );
}

// =====================================================================
//  PORTEFEUILLE (producteur et livreur) : l'argent des ventes et des courses
// =====================================================================
const libellesMouvement = {
  'VENTE': 'Vente', 'LIVRAISON': 'Course', 'ESPECES': 'Espèces encaissées', 'REMBOURSEMENT': 'Remboursement client',
  'RETRAIT': 'Retrait', 'DEPOT': 'Espèces reversées', 'REPRISE': 'Solde repris',
};

class PortefeuilleScreen extends StatefulWidget {
  const PortefeuilleScreen({super.key});
  @override
  State<PortefeuilleScreen> createState() => _PortefeuilleState();
}

class _PortefeuilleState extends State<PortefeuilleScreen> {
  int r = 0;

  Future<void> operation(BuildContext c, {required bool retrait, required num solde}) async {
    final montant = TextEditingController(text: retrait ? (solde > 0 ? '${solde.round()}' : '') : '${(-solde).round()}');
    final tel = TextEditingController(text: '${M(c.read<Auth>().user)['telephone'] ?? ''}');
    String mode = 'AIRTEL_MONEY';
    final ok = await showDialog<bool>(
      context: c,
      builder: (x) => StatefulBuilder(
        builder: (x, set) => AlertDialog(
          title: Text(retrait ? 'Retirer mon argent' : 'Reverser les espèces'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: montant, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Montant (FCFA)')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: mode,
              decoration: const InputDecoration(labelText: 'Compte'),
              items: [for (final e in modesMobile.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => set(() => mode = v ?? mode),
            ),
            const SizedBox(height: 10),
            TextField(controller: tel, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Numéro')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(x, true), child: Text(retrait ? 'Retirer' : 'Reverser')),
          ],
        ),
      ),
    );
    if (ok != true || !c.mounted) return;
    final fait = await run(
      c,
      () => Api.i.post(retrait ? '/me/portefeuille/retrait' : '/me/portefeuille/depot', {'montant': num.tryParse(montant.text.trim()) ?? 0, 'mode': mode, 'telephone': tel.text.trim()}),
      ok: retrait ? 'Retrait effectué' : 'Espèces reversées',
    );
    if (fait && mounted) setState(() => r++);
  }

  @override
  Widget build(BuildContext c) {
    final producteur = c.watch<Auth>().role == 'producteur';
    return Scaffold(
      appBar: AppBar(title: const Text('Mon portefeuille')),
      body: AsyncV<Map<String, dynamic>>(
        key: ValueKey(r),
        loader: () async => M((await Api.i.get('/me/portefeuille'))['data']),
        builder: (x, d, re) {
          final solde = n(d['solde']);
          return RefreshIndicator(
            onRefresh: re,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Card(
                color: solde < 0 ? kRougeClair : kVertClair,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(children: [
                    Text(solde < 0 ? 'À reverser' : 'Mon solde', style: const TextStyle(color: kGris)),
                    const SizedBox(height: 4),
                    Text(fcfa(solde.abs()), style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: solde < 0 ? kRouge : kVertFonce)),
                  ]),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                producteur
                    ? 'Quand une commande est livrée, le prix de vos produits arrive ici. La plateforme ne prend aucune commission. Retirez votre argent quand vous voulez.'
                    : 'Quand une course payée en ligne est livrée, les frais de livraison arrivent ici. Si le client paie en espèces, vous gardez vos frais et vous reversez la part du producteur par mobile money dans l’heure.',
                style: const TextStyle(color: kGris, height: 1.4),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.call_made),
                label: const Text('Retirer mon argent'),
                onPressed: solde > 0 ? () => operation(x, retrait: true, solde: solde) : null,
              ),
              if (!producteur) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.payments_outlined),
                  label: const Text('Argent des espèces à reverser'),
                  onPressed: () => Navigator.push(x, MaterialPageRoute(builder: (_) => const ReversementsScreen())),
                ),
              ],
              if (producteur && L(d['reversements']).isNotEmpty) ...[
                const SizedBox(height: 20),
                const Text('Ventes payées en espèces', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const Text('Le livreur vous envoie votre part par mobile money dans l’heure qui suit la livraison.', style: TextStyle(color: kGris, fontSize: 12.5)),
                for (final v in L(d['reversements']))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(v['statut'] == 'PAYE' ? Icons.check_circle : Icons.hourglass_top, color: v['statut'] == 'PAYE' ? kVert : kAccentFonce),
                    title: Text('${fcfa(v['montant'])} · ${v['nom_livreur'] ?? 'livreur'}'),
                    subtitle: Text(v['statut'] == 'PAYE'
                        ? 'Reçu le ${dt(v['paye_le'])} par ${modesMobile[v['mode']] ?? v['mode']} (réf. ${v['reference']})'
                        : 'En attente, à verser avant ${dt(v['echeance'])} · tél. livreur ${v['telephone_livreur'] ?? ''}'),
                  ),
              ],
              if (producteur && M(d['note']).isNotEmpty) ...[
                const SizedBox(height: 20),
                const Text('Ce que pensent vos clients', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: ResumeAvis(M(d['note']))),
              ],
              const SizedBox(height: 20),
              const Text('Historique', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              if (L(d['mouvements']).isEmpty) const Empty('Aucun mouvement pour le moment'),
              for (final m in L(d['mouvements']))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(n(m['montant']) >= 0 ? Icons.add_circle_outline : Icons.remove_circle_outline, color: n(m['montant']) >= 0 ? kVert : kRouge),
                  title: Text(libellesMouvement[m['type']] ?? '${m['type']}'),
                  subtitle: Text('${m['libelle'] ?? ''}\n${dt(m['created_at'])}'),
                  isThreeLine: true,
                  trailing: Text('${n(m['montant']) >= 0 ? '+' : '-'} ${fcfa(n(m['montant']).abs())}', style: TextStyle(fontWeight: FontWeight.w700, color: n(m['montant']) >= 0 ? kVertFonce : kRouge)),
                ),
            ]),
          );
        },
      ),
    );
  }
}

// =====================================================================
//  ESPÈCES : le livreur reverse la part du producteur par mobile money (dans l'heure)
// =====================================================================
/// Bandeau du livreur : argent à reverser aux producteurs (rouge si le délai est dépassé).
class BandeauReversement extends StatefulWidget {
  const BandeauReversement({super.key});
  @override
  State<BandeauReversement> createState() => _BandeauReversementState();
}

class _BandeauReversementState extends State<BandeauReversement> {
  List<Map<String, dynamic>> attente = [];

  @override
  void initState() {
    super.initState();
    charger();
  }

  Future<void> charger() async {
    try {
      final d = M((await Api.i.get('/me/reversements'))['data']);
      if (mounted) setState(() => attente = L(d['reversements']).where((r) => r['statut'] == 'EN_ATTENTE').toList());
    } catch (_) {}
  }

  @override
  Widget build(BuildContext c) {
    if (attente.isEmpty) return const SizedBox.shrink();
    final retard = attente.any((r) => r['en_retard'] == true);
    final total = attente.fold<num>(0, (a, r) => a + n(r['montant']));
    return Card(
      color: retard ? kRougeClair : kAccentClair,
      child: ListTile(
        leading: Icon(retard ? Icons.block : Icons.payments_outlined, color: retard ? kRouge : kAccentFonce),
        title: Text(retard ? 'Compte bloqué : reversez ${fcfa(total)}' : 'À reverser au producteur : ${fcfa(total)}', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(retard ? 'Le délai d’1 heure est dépassé. Payez pour débloquer votre compte.' : 'Avant ${dt(attente.first['echeance'])}, sinon votre compte sera bloqué.'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          await Navigator.push(c, MaterialPageRoute(builder: (_) => const ReversementsScreen()));
          charger();
        },
      ),
    );
  }
}

class ReversementsScreen extends StatefulWidget {
  const ReversementsScreen({super.key});
  @override
  State<ReversementsScreen> createState() => _ReversementsState();
}

class _ReversementsState extends State<ReversementsScreen> {
  int r = 0;

  Future<void> reverser(BuildContext c, Map<String, dynamic> v) async {
    final tel = TextEditingController(text: '${M(c.read<Auth>().user)['telephone'] ?? ''}');
    String mode = 'AIRTEL_MONEY';
    final ok = await showDialog<bool>(
      context: c,
      builder: (x) => StatefulBuilder(
        builder: (x, set) => AlertDialog(
          title: Text('Envoyer ${fcfa(v['montant'])}'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('À : ${v['nom_exploitation'] ?? 'producteur'}\nNuméro du producteur : ${v['telephone_producteur'] ?? '-'}'),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: mode,
              decoration: const InputDecoration(labelText: 'Payer avec'),
              items: [for (final e in modesMobile.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (m) => set(() => mode = m ?? mode),
            ),
            const SizedBox(height: 10),
            TextField(controller: tel, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mon numéro qui paie')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Envoyer')),
          ],
        ),
      ),
    );
    if (ok != true || !c.mounted) return;
    final fait = await run(c, () => Api.i.post('/me/reversements/${v['id_reversement']}/payer', {'mode': mode, 'telephone': tel.text.trim()}),
        ok: 'Argent envoyé : le producteur est prévenu');
    if (fait && mounted) setState(() => r++);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Argent à reverser')),
        body: AsyncV<Map<String, dynamic>>(
          key: ValueKey(r),
          loader: () async => M((await Api.i.get('/me/reversements'))['data']),
          builder: (x, d, re) => RefreshIndicator(
            onRefresh: re,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (d['bloque'] == true)
                const Card(
                  color: kRougeClair,
                  child: ListTile(
                    leading: Icon(Icons.block, color: kRouge),
                    title: Text('Compte bloqué', style: TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('Vous n’avez pas reversé l’argent au producteur dans l’heure. Envoyez-le ci-dessous pour débloquer votre compte.'),
                  ),
                ),
              const Text('Quand le client paie en espèces, vous gardez vos frais de livraison et vous envoyez la part du producteur par mobile money, dans l’heure qui suit la livraison. Le producteur est prévenu dès que l’argent est envoyé.',
                  style: TextStyle(color: kGris, height: 1.4)),
              const SizedBox(height: 12),
              if (L(d['reversements']).isEmpty) const Empty('Rien à reverser pour le moment'),
              for (final v in L(d['reversements']))
                Card(
                  child: ListTile(
                    leading: Icon(v['statut'] == 'PAYE' ? Icons.check_circle : (v['en_retard'] == true ? Icons.block : Icons.hourglass_top),
                        color: v['statut'] == 'PAYE' ? kVert : (v['en_retard'] == true ? kRouge : kAccentFonce)),
                    title: Text('${fcfa(v['montant'])} → ${v['nom_exploitation'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(v['statut'] == 'PAYE'
                        ? 'Envoyé le ${dt(v['paye_le'])} (réf. ${v['reference']})'
                        : '${v['en_retard'] == true ? 'En retard ! ' : ''}À envoyer avant ${dt(v['echeance'])} · tél. ${v['telephone_producteur'] ?? '-'}'),
                    trailing: v['statut'] == 'PAYE' ? null : FilledButton(onPressed: () => reverser(x, v), child: const Text('Envoyer')),
                  ),
                ),
            ]),
          ),
        ),
      );
}
