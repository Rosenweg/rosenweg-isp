// SPDX-License-Identifier: GPL-3.0-or-later
// Messung ins Internet: Karte (App und Browser), Mobilfunk-Warnung, Abfrage beim Server; dazu die
// Angabe WLAN/Kabel (nur wenn sie wirklich bekannt ist).
import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/daten.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/internet_messung.dart';
import 'package:rosenweg_internet/seiten/internet_messung.dart';
import 'package:rosenweg_internet/verbindung.dart';

class _MerkMesser extends MesserAttrappe {
  _MerkMesser({super.vonDiesemGeraet = true}) : super(schritt: const Duration(milliseconds: 100));
  final arten = <MessArt>[];
  int abbrueche = 0;

  @override
  Stream<InternetStand> messen(MessArt art) {
    arten.add(art);
    return super.messen(art);
  }

  @override
  Future<void> abbrechen() {
    abbrueche++;
    return super.abbrechen();
  }
}

/// Browser: der Server antwortet gleich mit diesem Stand.
class _FestMesser implements InternetMesser {
  _FestMesser(this.stand);
  final InternetStand stand;
  @override
  bool get vonDiesemGeraet => false;
  @override
  Stream<InternetStand> messen(MessArt art) => Stream.value(stand);
  @override
  Future<void> abbrechen() async {}
}

/// Server-Antworten der Reihe nach; eine Exception wird geworfen.
class _Server implements Transport {
  _Server(this.antworten);
  final List<Object> antworten;
  final rufe = <String>[];

  @override
  Future<ApiAntwort> senden(String methode, String pfad, {Object? koerper}) async {
    rufe.add('$methode $pfad $koerper');
    final a = antworten.removeAt(0);
    if (a is Exception) throw a;
    return (status: 200, json: a);
  }
}

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  group('WLAN oder Kabel', () {
    Future<String?> system(List<ConnectivityResult> r) => verbindungsArt(imBrowser: false, system: () async => r);
    Future<String?> imBrowser(String? typ) =>
        verbindungsArt(imBrowser: true, browserArt: () => typ, system: () async => [ConnectivityResult.wifi]); // so meldet es connectivity_plus im Browser immer

    test('Browser ohne Angabe: nichts behaupten', () async {
      for (final typ in [null, 'unknown', 'other', 'none', '']) {
        expect(await imBrowser(typ), isNull, reason: '$typ');
      }
      expect(verbindungsSatz(null), '');
    });

    test('Browser nennt die Art', () async {
      expect(await imBrowser('ethernet'), 'Kabel');
      expect(await imBrowser('wifi'), 'WLAN');
      expect(await imBrowser('cellular'), 'Mobilfunk');
    });

    test('App: eindeutig ja, Kabel und WLAN zugleich nicht raten', () async {
      expect(await system([ConnectivityResult.ethernet]), 'Kabel');
      expect(await system([ConnectivityResult.wifi, ConnectivityResult.vpn]), 'WLAN');
      expect(await system([ConnectivityResult.mobile]), 'Mobilfunk');
      expect(await system([ConnectivityResult.ethernet, ConnectivityResult.wifi]), isNull);
      expect(await system([ConnectivityResult.none]), isNull);
      expect(await verbindungsArt(imBrowser: false, system: () => throw StateError('kein NetworkManager')), isNull);
    });

    test('der Satz meint dieses Gerät', () {
      for (final art in ['Kabel', 'WLAN', 'Mobilfunk']) {
        expect(verbindungsSatz(art), contains('Dieses Gerät'));
      }
    });
  });

  group('Browser: der Server misst', () {
    Map<String, Object?> stand(String s, {Object? mbit, String? lauf, String? neueAb}) => {
          'stand': s, 'beendet': s == 'fertig' ? '2026-12-27T13:05:22Z' : null, 'neue_ab': neueAb, 'lauf': ?lauf, //
          'orte': [
            {'name': 'Frankfurt', 'ping_ms': 8, 'download': {'stand': mbit == null ? 'laeuft' : 'gemessen', 'mbit': mbit, 'ip': 6}, 'upload': {'stand': 'offen'}},
          ],
        };
    ServerMesser messer(_Server s) => ServerMesser(IspApi(RosenwegApi(s)), takt: Duration.zero);

    test('starten, abfragen bis fertig, kurze Aussetzer überbrücken; kein Ziel in der Anfrage', () async {
      final s = _Server([stand('laeuft', lauf: 'kennung'), ServerNichtErreichbar(), stand('laeuft'), stand('fertig', mbit: 912.3, neueAb: '2026-12-27T13:15:22Z')]);
      final alle = await messer(s).messen(MessArt.normal).toList();
      expect([for (final x in alle) x.laeuft], [true, true, false]);
      expect((alle.last.orte.single.download.mbit, alle.last.orte.single.ipText, alle.last.fremd), (912.3, 'IPv6', false));
      expect(alle.last.neueAb!.toUtc(), DateTime.utc(2026, 12, 27, 13, 15, 22));
      expect(s.rufe.first, 'POST /api/isp/internet-messung {}');
      expect(s.rufe.skip(1), everyElement('GET /api/isp/internet-messung null'));
    });

    test('abbrechen nur die eigene Messung', () async {
      final s = _Server([stand('laeuft', lauf: 'kennung'), {'ok': true}]);
      final m = messer(s);
      await m.messen(MessArt.normal).first;
      await m.abbrechen();
      expect(s.rufe.last, 'DELETE /api/isp/internet-messung/kennung null');

      final fremd = _Server([stand('laeuft')]);
      final f = messer(fremd);
      expect((await f.messen(MessArt.normal).first).fremd, isTrue);
      await f.abbrechen();
      expect(fremd.rufe, hasLength(1));
    });

    test('nie eine falsche 0', () {
      expect(Richtung.aus({'stand': 'gemessen', 'mbit': 0}).stand, RichtungStand.nichtErreichbar);
      expect(Richtung.aus({'stand': 'besetzt', 'mbit': 0}).mbit, isNull);
    });
  });

  group('Karte', () {
    Future<Dienste> zeigen(WidgetTester t, InternetMesser messer, {Future<String?> Function()? verbindung}) async {
      t.view.physicalSize = const Size(360, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final s = RosenwegSitzung(appAngaben, transport: Attrappe());
      await s.starten();
      final d = Dienste(vpn: SpeicherVpnSpeicher(), internetMesser: (_) => messer, verbindung: verbindung ?? () async => 'WLAN');
      await t.pumpWidget(const SizedBox()); // sonst bleibt der Zustand der vorigen Karte
      await t.pumpWidget(RosenwegRahmen(
          sitzung: s, inhalt: (_) => Scaffold(body: SingleChildScrollView(child: InternetMessKarte(api: IspApi(s.api), dienste: d)))));
      await t.pumpAndSettle();
      return d;
    }

    Future<void> durchlaufen(WidgetTester t) async {
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('App: ein Tipp misst alle fünf Orte, Tabelle füllt sich, besetzt ohne Zahl', (t) async {
      final m = _MerkMesser();
      final d = await zeigen(t, m);
      expect(find.textContaining('Von diesem Gerät'), findsNothing);
      await t.tap(find.text('Ins Internet messen'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      expect(d.misst.value, isTrue);
      expect(find.text('912'), findsOneWidget);
      expect(find.text('897'), findsNothing);
      expect(find.text('Abbrechen'), findsOneWidget);
      await durchlaufen(t);
      for (final o in messOrte) {
        expect(find.text(o.name), findsOneWidget);
      }
      expect(find.text('gerade besetzt'), findsNWidgets(2)); // Paris
      expect(find.text('0'), findsNothing);
      expect(find.text('0,0'), findsNothing);
      expect(find.text('IPv6'), findsNWidgets(3));
      expect(find.text('IPv6/IPv4'), findsOneWidget);
      expect(find.textContaining('Von diesem Gerät gemessen um'), findsOneWidget);
      expect(find.textContaining('Dieses Gerät war dabei im WLAN'), findsOneWidget);
      expect(find.text('Nochmals ins Internet messen'), findsOneWidget);
      expect((m.arten.single.hoechstens, d.misst.value), (null, false));
    });

    testWidgets('Browser: sagt klar «Vom Rosenweg aus», keine Angabe zu diesem Gerät, keine Mobilfunk-Frage', (t) async {
      final m = _MerkMesser(vonDiesemGeraet: false);
      await zeigen(t, m, verbindung: () async => 'Mobilfunk');
      expect(find.textContaining('nicht von diesem Gerät'), findsOneWidget);
      await t.tap(find.text('Ins Internet messen'));
      await durchlaufen(t);
      expect(find.textContaining('Vom Rosenweg aus (höchstens 1 Gbit/s) gemessen'), findsOneWidget);
      expect(find.textContaining('Dieses Gerät war dabei'), findsNothing);
      expect(m.arten, hasLength(1));
    });

    testWidgets('Browser: Tagesgrenze mit letztem Ergebnis; nach Neustart ohne Ergebnis keine leere Tabelle', (t) async {
      final morgen = DateTime.now().add(const Duration(days: 1));
      final letztes = InternetStand(
          orte: const [OrtStand('Frankfurt', pingMs: 8, download: Richtung.gemessen(912, 6), upload: Richtung.gemessen(884, 6))],
          laeuft: false, beendet: DateTime.now(), neueAb: morgen, hinweis: 'Bitte messen Sie später nochmals.', fremd: true);
      await zeigen(t, _FestMesser(letztes));
      await t.tap(find.text('Ins Internet messen'));
      await t.pumpAndSettle();
      expect(find.text('912'), findsOneWidget);
      expect(find.text('Bitte messen Sie später nochmals.'), findsOneWidget);
      expect(find.textContaining('ab ${morgen.day.toString().padLeft(2, '0')}.'), findsOneWidget);
      await zeigen(t, _FestMesser(InternetStand(orte: const [OrtStand('Frankfurt')], laeuft: false, neueAb: morgen)));
      await t.tap(find.textContaining('nternet messen'));
      await t.pumpAndSettle();
      expect(find.textContaining('noch kein Ergebnis'), findsOneWidget);
      expect(find.text('Frankfurt'), findsNothing);
    });

    testWidgets('Mobilfunk: erst nach Bestätigung, mit Menge und Obergrenze', (t) async {
      final m = _MerkMesser();
      final d = await zeigen(t, m, verbindung: () async => 'Mobilfunk');
      await t.tap(find.text('Ins Internet messen'));
      await t.pumpAndSettle();
      expect(find.textContaining('600 MB'), findsOneWidget);
      await t.tap(find.text('Abbrechen'));
      await t.pumpAndSettle();
      expect((m.arten.length, d.misst.value), (0, false));
      await t.tap(find.text('Ins Internet messen'));
      await t.pumpAndSettle();
      await t.tap(find.text('Trotzdem messen'));
      await durchlaufen(t);
      expect(m.arten.single.hoechstens, 60000000);
    });

    testWidgets('Handy, Art unbekannt: fragt auch; Computer nicht', (t) async {
      final m = _MerkMesser();
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await zeigen(t, m, verbindung: () async => null);
      await t.tap(find.text('Ins Internet messen'));
      await t.pumpAndSettle();
      expect(find.text('Vielleicht im Mobilfunk'), findsOneWidget);
      await t.tap(find.text('Abbrechen'));
      await t.pumpAndSettle();
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await t.tap(find.text('Ins Internet messen'));
      await durchlaufen(t);
      debugDefaultTargetPlatformOverride = null;
      expect(m.arten.single.hoechstens, isNull);
    });

    testWidgets('Wechsel in den Mobilfunk während der Messung bricht ab', (t) async {
      final m = _MerkMesser();
      var art = 'WLAN';
      await zeigen(t, m, verbindung: () async => art);
      await t.tap(find.text('Ins Internet messen'));
      await t.pump(const Duration(milliseconds: 150));
      art = 'Mobilfunk';
      await durchlaufen(t);
      expect(m.abbrueche, 1);
      expect(find.textContaining('in den Mobilfunk gewechselt'), findsOneWidget);
    });

    testWidgets('Abbrechen: fertige Werte bleiben, Rest ohne Zahl', (t) async {
      final m = _MerkMesser();
      final d = await zeigen(t, m);
      await t.tap(find.text('Ins Internet messen'));
      await t.pump(const Duration(milliseconds: 250));
      await t.pump();
      await t.tap(find.text('Abbrechen'));
      await durchlaufen(t);
      expect(find.text('912'), findsOneWidget);
      expect(find.text('512'), findsNothing);
      expect(d.misst.value, isFalse);
    });

    testWidgets('Seite weg: die Messung am Gerät endet, die Sperre ist frei', (t) async {
      final d = await zeigen(t, _MerkMesser());
      await t.tap(find.text('Ins Internet messen'));
      await t.pump(const Duration(milliseconds: 150));
      expect(d.misst.value, isTrue);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
      expect(d.misst.value, isFalse);
    });

    testWidgets('läuft die Messung ins Haus, wartet diese', (t) async {
      final d = await zeigen(t, _MerkMesser());
      d.misst.value = true;
      await t.pump();
      expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    });
  });
}
