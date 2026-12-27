// SPDX-License-Identifier: GPL-3.0-or-later
//
// Bildschirmfotos mit den Vorfuehrdaten (Attrappe), nur auf Wunsch:
//   RW_FOTO=$HOME/Downloads flutter test test/bildschirmfoto_test.dart
// Laedt Roboto und die Material-Symbole aus dem Flutter-SDK, sonst zeigen
// Widget-Tests nur Kaesten. Muster: rosenweg-profil.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';

final ziel = Platform.environment['RW_FOTO'];

Future<void> schriften() async {
  final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
  final ordner = ['$sdk/artifacts/material_fonts', '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts']
      .map(Directory.new)
      .firstWhere((d) => d.existsSync(), orElse: () => Directory('/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts'));
  Future<void> laden(String familie, List<String> dateien) async {
    final l = FontLoader(familie);
    for (final d in dateien) {
      l.addFont(Future.value(ByteData.sublistView(File('${ordner.path}/$d').readAsBytesSync())));
    }
    await l.load();
  }

  await laden('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']);
  await laden('MaterialIcons', ['MaterialIcons-Regular.otf']);
}

Future<void> foto(WidgetTester t, String datei) async {
  final rb = t.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
  final bild = await t.runAsync(() => rb.toImage(pixelRatio: 2));
  final png = await t.runAsync(() => bild!.toByteData(format: ui.ImageByteFormat.png));
  File('$ziel/$datei').writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  setUpAll(() async {
    Protokoll.nurKonsole = true;
    if (ziel != null) await schriften();
  });

  Future<void> zeigen(WidgetTester t, Size groesse, {Phase? phase, bool technik = false}) async {
    t.view.physicalSize = groesse * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(const SizedBox()); // sonst bleibt der Zustand der vorigen Ansicht stehen
    final s = RosenwegSitzung(appAngaben, transport: Attrappe()..technik = technik);
    await s.starten();
    if (phase != null) s.phase = phase;
    await t.pumpWidget(RepaintBoundary(child: RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: attrappeDienste()))));
    await t.runAsync(() => precacheImage(appAngaben.logo!, t.element(find.byType(MaterialApp))));
    await t.runAsync(() => precacheImage(const AssetImage('assets/logo/rosenweg-internet-klein.png'), t.element(find.byType(MaterialApp))));
    await t.pumpAndSettle();
  }

  testWidgets('Fotos', (t) async {
    await zeigen(t, const Size(412, 860));
    await foto(t, 'rosenweg-internet-uebersicht.png');
    for (final (name, datei) in [('Anschluss', 'anschluss'), ('WLAN', 'wlan'), ('VPN & Mail', 'vpn-mail'), ('Mehr', 'mehr')]) {
      await t.tap(find.text(name).last);
      await t.pumpAndSettle();
      await foto(t, 'rosenweg-internet-$datei.png');
    }
    // Messung ins Internet, fertig gefüllt
    await zeigen(t, const Size(412, 860));
    await t.scrollUntilVisible(find.text('Ins Internet messen'), 200, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.text('Ins Internet messen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ins Internet messen'));
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    await t.ensureVisible(find.text('Nochmals ins Internet messen'));
    await t.pumpAndSettle();
    await foto(t, 'rosenweg-internet-messung.png');
    await zeigen(t, const Size(1200, 800));
    await foto(t, 'rosenweg-internet-station.png');
    await zeigen(t, const Size(412, 860), phase: Phase.abgemeldet);
    await foto(t, 'rosenweg-internet-anmelden.png');
    // Technik (Welle D1): Seitenleiste am Desktop in zwei Breiten, Menue am Handy
    for (final (groesse, name) in [(const Size(1280, 800), '1280'), (const Size(2000, 1100), '2000'), (const Size(412, 860), 'handy')]) {
      await zeigen(t, groesse, technik: true);
      await t.tap(find.text('Technik').last);
      await t.pumpAndSettle();
      await foto(t, 'rosenweg-internet-technik-$name.png');
      if (name == 'handy') {
        await t.tap(find.byKey(const Key('tk-navi-kopf')));
        await t.pumpAndSettle();
        await foto(t, 'rosenweg-internet-technik-handy-menue.png');
      } else {
        await t.tap(find.byKey(const Key('tk-navi-portfreigaben')));
        await t.pumpAndSettle();
        await foto(t, 'rosenweg-internet-technik-$name-ports.png');
        // Welle D2: die uebrigen Listen als Tabelle
        for (final seite in ['anschluesse', 'vlan', 'vpn', 'mail']) {
          await t.tap(find.byKey(Key('tk-navi-$seite')));
          await t.pumpAndSettle();
          await foto(t, 'rosenweg-internet-technik-$name-$seite.png');
        }
      }
    }
  }, skip: ziel == null);
}
