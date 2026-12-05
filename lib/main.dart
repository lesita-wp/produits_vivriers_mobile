import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core.dart';
import 'visitor.dart';
import 'producteur.dart';
import 'livreur.dart';
import 'admin.dart';
import 'accueil.dart';

void main() => runApp(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => Auth()..init()),
        ChangeNotifierProvider(create: (_) => Cart()..load()),
        ChangeNotifierProvider(create: (_) => Favs()),
      ],
      child: MaterialApp(
        title: 'Produits Vivriers',
        debugShowCheckedModeBanner: false,
        navigatorKey: navKey,
        scaffoldMessengerKey: msgKey,
        builder: (c, child) => NotifWatcher(child: child ?? const SizedBox.shrink()),
        theme: ThemeData(colorSchemeSeed: Colors.green, useMaterial3: true),
        home: const Gate(),
      ),
    ));

class Gate extends StatelessWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext c) {
    final a = c.watch<Auth>();
    if (!a.ready) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    // Visiteur non connecté : la page d'accueil est la première page.
    // « Découvrir les produits » ouvre le catalogue par-dessus, d'où la flèche retour.
    if (a.user == null) {
      return AccueilScreen(
        onEntrer: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const VisiteurHome())),
      );
    }
    return switch (a.role) {
      'producteur' => const ProducteurHome(),
      'livreur' => const LivreurHome(),
      'admin' => const AdminHome(),
      _ => const VisiteurHome(),
    };
  }
}