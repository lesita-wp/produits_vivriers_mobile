import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core.dart';
import 'visitor.dart';
import 'producteur.dart';
import 'livreur.dart';
import 'admin.dart';
import 'suivi.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await chargerAdresseApi();
  await NotifSysteme.init();
  runApp(MultiProvider(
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
        builder: (c, child) => FormatEcran(child: NotifWatcher(child: child ?? const SizedBox.shrink())),
        theme: appTheme(),
        home: const Gate(),
      ),
    ));
}

class Gate extends StatelessWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext c) {
    final a = c.watch<Auth>();
    if (!a.ready) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    // Visiteur non connecté : il arrive directement sur le catalogue.
    return switch (a.role) {
      'producteur' => const ProducteurHome(),
      'livreur' => const LivreurHome(),
      'admin' => const AdminHome(),
      _ => const VisiteurHome(),
    };
  }
}