// SPDX-License-Identifier: GPL-3.0-or-later
//
// Netze und Geräte an der Wohnungsdose: Datenschicht, Vorführdaten und Oberfläche (Bewohner, Technik).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/daten.dart';
import 'package:rosenweg_internet/daten_dose.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/modus.dart';
import 'package:rosenweg_internet/seiten/dose_netze.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'technik_hilfe.dart';

const _pfad = '/api/isp/subscribers/me/1/dose-netze';

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  var jetzt = DateTime(2026, 12, 26, 12);
  setUp(() {
    jetzt = DateTime(2026, 12, 26, 12);
    doseUhr = () => jetzt;
    experte.value = false;
  });
  tearDown(() {
    doseUhr = DateTime.now;
    experte.value = false;
  });

  Future<Attrappe> starten(WidgetTester t, {bool technik = false, void Function(Attrappe a)? vorher}) async {
    t.view.physicalSize = const Size(690, 5000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()..technik = technik;
    a.dose.jetzt = () => jetzt;
    vorher?.call(a);
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher()))));
    await t.pumpAndSettle();
    return a;
  }

  Future<Attrappe> anschluss(WidgetTester t, {void Function(Attrappe a)? vorher}) async {
    final a = await starten(t, vorher: vorher);
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Anschluss')));
    await t.pumpAndSettle();
    return a;
  }

  Future<Attrappe> technik(WidgetTester t, {void Function(Attrappe a)? vorher}) async {
    final a = await starten(t, technik: true, vorher: vorher);
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')));
    await t.pumpAndSettle();
    await tkOeffnen(t, 'Anschlüsse');
    final karte = find.byKey(const ValueKey('anschluss-1'));
    await t.tap(find.descendant(of: karte, matching: find.text('Bearbeiten')));
    await t.pumpAndSettle();
    return a;
  }

  Future<void> tippen(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  /// Lage eines Netzes in der ausführlichen Ansicht wählen.
  Future<void> lage(WidgetTester t, Object id, DoseLage l) async {
    await tippen(t, find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('dose-lage-$id-')));
    await t.tap(find.text(l.text).last);
    await t.pumpAndSettle();
  }

  Object? gesendet(Attrappe a, String methode, String pfad) => a.anfragen.lastWhere((x) => x.methode == methode && x.pfad == pfad).koerper;

  group('Daten', () {
    test('höchstens ein Netz ungetaggt: das bisherige bleibt getaggt', () {
      final l = doseUmstellen({'haus': DoseLage.ungetaggt, 7: DoseLage.aus}, 7, DoseLage.ungetaggt);
      expect(l, {'haus': DoseLage.getaggt, 7: DoseLage.ungetaggt});
      expect(doseWahl(l), {'ungetaggt': 7, 'getaggt': ['haus']});
      expect(doseWahl({'haus': DoseLage.getaggt, 7: DoseLage.aus}), {'ungetaggt': null, 'getaggt': ['haus']});
    });

    test('404: Funktion gibt es nicht; Wechsel verlangt eine Bestätigung', () async {
      final a = Attrappe();
      final api = IspApi(RosenwegApi(a));
      a.erzwungen['GET $_pfad'] = (status: 404, json: {'error': 'Nicht gefunden'});
      expect(await api.doseNetze(1), isNull);
      final d = (await api.doseNetze(1))!;
      expect(d.netze.map((n) => n.name), ['Hausnetz', 'Werkstatt']);
      final neu = doseUmstellen(d.lagen, 7, DoseLage.ungetaggt);
      await expectLater(api.doseNetzeSetzen(1, neu), throwsA(isA<DoseWechselFrage>()));
      expect((await api.doseNetzeSetzen(1, neu, wechselOk: true)).probe!.restSekunden, greaterThan(290));
    });

    test('Technik-Wege nur mit Rolle', () async {
      final api = IspApi(RosenwegApi(Attrappe()));
      await expectLater(api.doseNetze(1, technik: true), throwsA(isA<KeineBerechtigung>()));
      await expectLater(api.doseGeraete(1, technik: true), throwsA(isA<KeineBerechtigung>()));
    });
  });

  group('Bewohner', () {
    testWidgets('Einfach: Schalter je Netz, ohne Fachwörter und ohne Wechsel des Netzes', (t) async {
      final a = await anschluss(t);
      expect(find.text('Netze an dieser Dose'), findsOneWidget);
      expect(find.text('Übernehmen'), findsNothing);
      expect(find.textContaining('ungetaggt'), findsNothing);
      await tippen(t, find.byKey(const ValueKey('dose-netz-7')));
      expect(gesendet(a, 'PUT', _pfad), {'ungetaggt': 'haus', 'getaggt': [7]});
      expect(find.text('«Werkstatt» liegt jetzt an Ihrer Dose an.'), findsOneWidget);
      expect(find.byKey(const ValueKey('dose-probe')), findsNothing);
      await tippen(t, find.byKey(const ValueKey('dose-netz-7')));
      expect(gesendet(a, 'PUT', _pfad), {'ungetaggt': 'haus', 'getaggt': <Object>[]});
    });

    testWidgets('ohne die Funktion am Server erscheint nichts', (t) async {
      await anschluss(t, vorher: (a) {
        a.erzwungenImmer['GET $_pfad'] = (status: 404, json: {'error': 'Nicht gefunden'});
        a.erzwungenImmer['GET /api/isp/subscribers/me/1/geraete'] = (status: 404, json: {'error': 'Nicht gefunden'});
      });
      expect(find.text('Netze an dieser Dose'), findsNothing);
      expect(find.text('Geräte ohne feste Adresse'), findsNothing);
      expect(find.textContaining('liessen sich nicht laden'), findsNothing);
    });

    testWidgets('Dose gesperrt: Grund des Servers, Schalter aus', (t) async {
      await anschluss(t, vorher: (a) => a.dose.grund = 'Diese Dose hat die Technik fest eingestellt.');
      expect(find.text('Diese Dose hat die Technik fest eingestellt.'), findsOneWidget);
      expect(t.widget<SwitchListTile>(find.byKey(const ValueKey('dose-netz-7'))).onChanged, isNull);
    });

    testWidgets('fremdes Netz: ohne Namen, nur wegnehmen', (t) async {
      final a = await anschluss(t, vorher: (a) {
        a.dose.fremde.add({'id': 8, 'art': 'eigen', 'name': 'Geheim', 'vlan': 903});
        a.dose.getaggt = [8];
      });
      expect(find.text('Ein weiteres Netz'), findsOneWidget);
      expect(find.textContaining('Geheim'), findsNothing);
      expect(find.textContaining('903'), findsNothing);
      await tippen(t, find.text('Wegnehmen'));
      await t.tap(find.widgetWithText(FilledButton, 'Wegnehmen'));
      await t.pumpAndSettle();
      expect(gesendet(a, 'PUT', _pfad), {'ungetaggt': 'haus', 'getaggt': <Object>[]});
      expect(find.text('Ein weiteres Netz'), findsNothing);
    });

    testWidgets('Experte: Wechsel mit Warnung und Probe, behalten, zurück ins Hausnetz', (t) async {
      experte.value = true;
      final a = await anschluss(t);
      await lage(t, 7, DoseLage.ungetaggt);
      await tippen(t, find.text('Übernehmen'));
      expect(find.textContaining('innert 5 Minuten'), findsOneWidget);
      await t.tap(find.text('Wechseln'));
      await t.pumpAndSettle();
      expect(gesendet(a, 'PUT', _pfad), {'ungetaggt': 7, 'getaggt': ['haus'], 'wechsel_ok': true});
      expect(find.text('Wechsel läuft – bitte innert 5:00 bestätigen'), findsOneWidget);
      jetzt = jetzt.add(const Duration(seconds: 55));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Wechsel läuft – bitte innert 4:05 bestätigen'), findsOneWidget);
      await tippen(t, find.text('Wechsel behalten'));
      expect(find.byKey(const ValueKey('dose-probe')), findsNothing);
      expect(a.dose.ungetaggt, 7);
      // In der einfachen Ansicht bleibt der Weg zurück
      experte.value = false;
      await t.pumpAndSettle();
      expect(find.text('Geräte direkt an der Dose sind im Netz «Werkstatt»'), findsOneWidget);
      await tippen(t, find.text('Zurück ins Hausnetz'));
      await t.tap(find.widgetWithText(FilledButton, 'Zurück ins Hausnetz'));
      await t.pumpAndSettle();
      expect(a.dose.ungetaggt, 'haus');
    });

    testWidgets('Warnung abgelehnt: nichts umgestellt, Entwurf bleibt', (t) async {
      experte.value = true;
      final a = await anschluss(t);
      await lage(t, 7, DoseLage.ungetaggt);
      await tippen(t, find.text('Übernehmen'));
      await t.tap(find.text('Abbrechen'));
      await t.pumpAndSettle();
      expect(a.dose.ungetaggt, 'haus');
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await tippen(t, find.text('Verwerfen'));
      expect(find.text('Verwerfen'), findsNothing);
    });

    testWidgets('Frist abgelaufen: Seite lädt nach und sagt, dass zurückgestellt wurde', (t) async {
      experte.value = true;
      final a = await anschluss(t);
      await lage(t, 7, DoseLage.ungetaggt);
      await tippen(t, find.text('Übernehmen'));
      await t.tap(find.text('Wechseln'));
      await t.pumpAndSettle();
      jetzt = jetzt.add(const Duration(minutes: 5, seconds: 1));
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      expect(a.dose.ungetaggt, 'haus');
      expect(find.byKey(const ValueKey('dose-probe')), findsNothing);
      expect(find.textContaining('Der letzte Wechsel wurde nicht bestätigt'), findsOneWidget);
    });

    testWidgets('Experte: ganz ohne ungetaggtes Netz und ohne jedes Netz geht nicht', (t) async {
      experte.value = true;
      await anschluss(t);
      await lage(t, 'haus', DoseLage.aus);
      expect(find.text('Mindestens ein Netz muss an der Dose bleiben.'), findsOneWidget);
      await lage(t, 7, DoseLage.getaggt);
      expect(find.textContaining('Ganz ohne ungetaggtes Netz'), findsOneWidget);
      expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Übernehmen')).onPressed, isNull);
    });

    testWidgets('Gerät ohne feste Adresse: eintragen und entfernen', (t) async {
      final a = await anschluss(t);
      expect(find.textContaining('Messgerät Werkstatt'), findsOneWidget);
      await tippen(t, find.text('Gerät ohne feste Adresse eintragen'));
      expect(find.textContaining('erste Gerät an dieser Dose'), findsNothing);
      await t.enterText(find.byKey(const ValueKey('dose-geraet-mac')), 'zz');
      await t.enterText(find.byKey(const ValueKey('dose-geraet-bezeichnung')), 'Kamera');
      await t.tap(find.widgetWithText(FilledButton, 'Eintragen'));
      await t.pumpAndSettle();
      expect(find.textContaining('keine 12 Zeichen'), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('dose-geraet-mac')), 'B8-27-EB-00-00-07');
      await t.tap(find.widgetWithText(FilledButton, 'Eintragen'));
      await t.pumpAndSettle();
      expect(gesendet(a, 'POST', '/api/isp/subscribers/me/1/geraete'), {'mac': 'b8:27:eb:00:00:07', 'bezeichnung': 'Kamera'});
      expect(find.textContaining('Kamera'), findsOneWidget);
      await tippen(t, find.descendant(of: find.byKey(const ValueKey('dose-geraet-32')), matching: find.text('Gerät entfernen')));
      await t.tap(find.widgetWithText(FilledButton, 'Gerät entfernen'));
      await t.pumpAndSettle();
      expect(find.textContaining('Kamera'), findsNothing);
    });

    testWidgets('erstes Gerät: Hinweis, dass der Eintrag die Sperre einschaltet; Satz des Servers', (t) async {
      await anschluss(t, vorher: (a) {
        a.erzwungenImmer['GET /api/isp/subscribers/me/1/geraete'] = (status: 200, json: {'geraete': <Object>[], 'hoechstens': 32, 'eingetragen': 0});
        a.erzwungen['POST /api/isp/subscribers/me/1/geraete'] = (status: 200, json: {'ok': true, 'sperre_neu': true, 'sperre_text': 'Ab jetzt lässt diese Netzwerkdose nur noch eingetragene Geräte zu.'});
      });
      expect(find.text('Kein Gerät eingetragen: Die Dose lässt jedes Gerät zu.'), findsOneWidget);
      await tippen(t, find.text('Geräte ohne feste Adresse'));
      await tippen(t, find.text('Gerät ohne feste Adresse eintragen'));
      expect(find.textContaining('Damit schalten Sie die Sperre ein'), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('dose-geraet-mac')), 'b8:27:eb:00:00:07');
      await t.enterText(find.byKey(const ValueKey('dose-geraet-bezeichnung')), 'Kamera');
      await t.tap(find.widgetWithText(FilledButton, 'Eintragen'));
      await t.pumpAndSettle();
      expect(find.textContaining('Ab jetzt lässt diese Netzwerkdose nur noch eingetragene Geräte zu.'), findsOneWidget);
    });
  });

  group('Technik', () {
    testWidgets('hängendes Zurückstellen: Grund, Soll und Ausweg erst nach Prüfung', (t) async {
      final a = await technik(t, vorher: (a) {
        a.dose
          ..vorher = ('haus', <Object>[])
          ..bis = jetzt
          ..rueckweg = true
          ..rueckwegHaengt = true;
      });
      expect(find.text('Die Dose wird zurückgestellt'), findsOneWidget);
      expect(find.textContaining('Bisher 12 Versuche, der nächste in etwa 25 Minuten'), findsOneWidget);
      expect(find.textContaining('So muss der Port stehen: ungetaggt «Hausnetz»'), findsOneWidget);
      await tippen(t, find.text('Von Hand erledigt …'));
      expect(find.text('Port von Hand geprüft?'), findsOneWidget);
      await t.tap(find.text('Geprüft, Zurückstellen beenden'));
      await t.pumpAndSettle();
      expect(gesendet(a, 'POST', '/api/isp/subscribers/1/dose-netze/aufgeben'), {'port_geprueft': true});
      expect(find.byKey(const ValueKey('dose-probe')), findsNothing);
    });

    testWidgets('Bewohner sehen beim hängenden Zurückstellen keine Technik-Angaben', (t) async {
      await anschluss(t, vorher: (a) {
        a.dose
          ..vorher = ('haus', <Object>[])
          ..bis = jetzt
          ..rueckweg = true
          ..rueckwegHaengt = true;
      });
      expect(find.text('Die Dose wird zurückgestellt'), findsOneWidget);
      expect(find.textContaining('Versuche'), findsNothing);
      expect(find.text('Von Hand erledigt …'), findsNothing);
    });

    testWidgets('Netze setzen über den Weg der Technik; «Dose fest eingestellt» speichern', (t) async {
      final a = await technik(t);
      await lage(t, 7, DoseLage.getaggt);
      await tippen(t, find.text('Übernehmen'));
      expect(gesendet(a, 'PUT', '/api/isp/subscribers/1/dose-netze'), {'ungetaggt': 'haus', 'getaggt': [7]});
      if (find.byKey(const ValueKey('tk-dose-fest')).evaluate().isEmpty) await tippen(t, find.byKey(const ValueKey('tk-weitere-angaben')));
      await tippen(t, find.byKey(const ValueKey('tk-dose-fest')));
      await tippen(t, find.text('Speichern'));
      await t.tap(find.widgetWithText(FilledButton, 'Speichern').last);
      await t.pumpAndSettle();
      expect((gesendet(a, 'PUT', '/api/isp/subscribers/1')! as Map)['dose_fest'], isTrue);
    });
  });
}
