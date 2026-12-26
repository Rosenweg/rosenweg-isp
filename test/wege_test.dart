// SPDX-License-Identifier: GPL-3.0-or-later
//
// Welle C2: die geführten Wege. Gerät anschliessen (Liste der Geräte an der Dose, Rückfall auf die
// MAC von Hand), von aussen erreichbar (eine Seite, Vorgabe nur Nachbarn), VPN mit einem Knopf,
// eigenes Netz mit drei Fragen (Vorgaben genau wie das volle Formular), Mail mit klarem Text.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/daten.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/modus.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'package:rosenweg_internet/seiten/netz.dart';
import 'package:rosenweg_internet/seiten/vpn.dart';
import 'package:rosenweg_internet/seiten/weg_geraet.dart';
import 'package:rosenweg_internet/seiten/weg_netz.dart';

void main() {
  tearDown(() => experte.value = false);

  Future<Attrappe> zeigen(WidgetTester t, {Size groesse = const Size(412, 2400)}) async {
    t.view.physicalSize = groesse;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe();
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher(), oeffnen: (_) async => true))));
    await t.pumpAndSettle();
    return a;
  }

  Future<void> start(WidgetTester t, String ziel) async {
    await t.tap(find.byKey(ValueKey('start-$ziel')));
    await t.pumpAndSettle();
  }

  int gewaehlt(WidgetTester t) => t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  Map<String, dynamic> letzter(Attrappe a, String methode, String pfad) =>
      a.anfragen.lastWhere((x) => x.methode == methode && x.pfad == pfad).koerper! as Map<String, dynamic>;

  test('Netz-Grösse: genau die vier Stufen des Formulars, sonst «egal»', () {
    expect(netzGroesseFuer(null), isNull);
    expect(netzGroesseFuer(0), isNull);
    expect(netzGroesseFuer(1), '/29');
    expect(netzGroesseFuer(6), '/29');
    expect(netzGroesseFuer(7), '/28');
    expect(netzGroesseFuer(14), '/28');
    expect(netzGroesseFuer(15), '/27');
    expect(netzGroesseFuer(30), '/27');
    expect(netzGroesseFuer(31), '/24');
    expect(netzGroesseFuer(254), '/24');
    expect(netzGroesseFuer(255), isNull);
  });

  test('Gesehene Geräte: Antwort lesen; ohne Liste oder bei Unsinn keine Geräte', () {
    final d = GesehenDaten.aus({
      'geraete': [
        {'mac': '3C:52:82:10:20:30', 'name': 'Drucker', 'hersteller': 'HP', 'zuletzt': '2026-12-26T09:12:00.000Z', 'eingetragen': false},
        {'mac': 'keine-mac', 'name': 'x'},
        'unsinn',
        {'mac': '00:11:32:aa:bb:cc', 'eingetragen': true},
      ],
      'text': null,
    });
    expect(d.geraete, hasLength(2));
    expect(d.geraete!.first.mac, '3c:52:82:10:20:30');
    expect(d.geraete!.first.titel, 'Drucker');
    expect(d.geraete!.last.titel, 'Gerät');
    expect(d.geraete!.last.eingetragen, isTrue);
    // Namen kommen aus dem Netz: nur Text, ohne Richtungs- und Steuerzeichen (Prüfung Website #506, Befund 3)
    final boese = GesehenDaten.aus({
      'geraete': [
        {'mac': '02:00:00:00:00:0a', 'name': '\u202Egpj.exe<b>\u0007 \u200Fx', 'hersteller': '\u202E\u200B'},
      ],
    }).geraete!.single;
    expect(boese.name, 'gpj.exe<b> x');
    expect(boese.hersteller, isNull);
    expect(boese.vorschlag, 'gpj.exeb x'); // < und > lehnt der Server in der Bezeichnung ab
    expect(anzeigeName('a' * 100), hasLength(60));
    // seltene unsichtbare Zeichen: U+180E, U+3164, Variantenwähler, Tag-Zeichen
    expect(anzeigeName('Dru\u180Eck\u3164er\uFE0F\u{E0041}\u{E0100}'), 'Drucker');
    final ohne = GesehenDaten.aus({'geraete': null, 'text': 'Die Anlage ist gerade nicht erreichbar.'});
    expect(ohne.geraete, isNull);
    expect(ohne.text, contains('nicht erreichbar'));
  });

  testWidgets('Gerät anschliessen: Gerät aus der Liste antippen, Namen geben, fertig', (t) async {
    final a = await zeigen(t);
    await start(t, 'geraet');
    expect(find.widgetWithText(AppBar, 'Gerät anschliessen'), findsOneWidget);
    expect(find.text('Anschluss RW9-3.OG'), findsOneWidget); // Name der Erschliessung
    expect(find.textContaining('Mein Anschluss'), findsNothing);
    // Zwei neue Geräte, der Router ist schon eingetragen
    expect(find.text('Drucker-Buero'), findsOneWidget);
    expect(find.text('Gerät von Synology'), findsOneWidget);
    expect(find.textContaining('schon eingetragen'), findsOneWidget);

    await t.tap(find.byKey(const Key('weg-geraet-3c:52:82:10:20:30')));
    await t.pumpAndSettle();
    // Einfach: keine Auswahl der Adresse, MAC und Name sind vorbelegt
    expect(find.byKey(const Key('reservieren-adresse')), findsOneWidget);
    expect(find.widgetWithText(TextField, '3c:52:82:10:20:30'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Drucker-Buero'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Eintragen'));
    await t.pumpAndSettle();
    final k = letzter(a, 'POST', '/api/isp/subscribers/me/1/reservierungen');
    expect(k['mac'], '3c:52:82:10:20:30');
    expect(k['bezeichnung'], 'Drucker-Buero');
    expect(k['ip'], startsWith('100.64.99.'));
    // Das Gerät steht jetzt als eingetragen in der Liste
    expect(find.byKey(const Key('weg-geraet-3c:52:82:10:20:30')), findsNothing);
    expect(find.textContaining('schon eingetragen'), findsNWidgets(2));

    // Zurück: der Reiter «Anschluss» zeigt das Ergebnis
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(gewaehlt(t), Reiter.anschluss);
    expect(find.textContaining('Drucker-Buero'), findsWidgets);
  });

  testWidgets('Gerät anschliessen: kennt der Server die Liste nicht, bleibt die MAC von Hand', (t) async {
    final a = await zeigen(t);
    a.erzwungenImmer['GET /api/isp/subscribers/me/1/gesehen'] = (status: 404, json: {'error': 'Cannot GET'});
    await start(t, 'geraet');
    expect(find.byKey(const Key('weg-geraet-keine-liste')), findsOneWidget);
    expect(find.textContaining('Cannot GET'), findsNothing); // kein Rohtext des Servers
    await t.tap(find.byKey(const Key('weg-geraet-von-hand')));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'MAC-Adresse des Geräts'), '3c-52-82-10-20-44');
    await t.enterText(find.widgetWithText(TextField, 'Bezeichnung'), 'Fernseher');
    await t.tap(find.widgetWithText(FilledButton, 'Eintragen'));
    await t.pumpAndSettle();
    final k = letzter(a, 'POST', '/api/isp/subscribers/me/1/reservierungen');
    expect(k['mac'], '3c:52:82:10:20:44');
    expect(k['bezeichnung'], 'Fernseher');
  });

  testWidgets('Gerät anschliessen: «Anlage nicht erreichbar» zeigt den Satz des Servers und die MAC von Hand', (t) async {
    final a = await zeigen(t);
    a.erzwungenImmer['GET /api/isp/subscribers/me/1/gesehen'] =
        (status: 200, json: {'geraete': null, 'text': 'Die Anlage ist gerade nicht erreichbar. Trage die MAC-Adresse von Hand ein oder versuche es später.'});
    await start(t, 'geraet');
    expect(find.textContaining('Die Anlage ist gerade nicht erreichbar'), findsOneWidget);
    expect(find.byKey(const Key('weg-geraet-von-hand')), findsOneWidget);
  });

  testWidgets('Reiter Anschluss: «Gerät eintragen» öffnet in Einfach den Weg, in Experte den Dialog mit Adresswahl', (t) async {
    await zeigen(t);
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Anschluss')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.widgetWithText(FilledButton, 'Gerät eintragen').first);
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Gerät eintragen').first);
    await t.pumpAndSettle();
    expect(find.byType(GeraetWegSeite), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();

    experte.value = true;
    await t.pumpAndSettle();
    await t.ensureVisible(find.widgetWithText(FilledButton, 'Gerät eintragen').first);
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Gerät eintragen').first);
    await t.pumpAndSettle();
    expect(find.byType(GeraetWegSeite), findsNothing);
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget); // Adresse wählbar
  });

  testWidgets('Von aussen erreichbar: eine Seite, Vorgabe TCP und nur Nachbarn aus allen Häusern', (t) async {
    final a = await zeigen(t);
    await start(t, 'vonAussen');
    expect(find.byType(PortNeuSeite), findsOneWidget);
    // Einfach: Protokoll, Häuser und IPv6 stehen unter «Weitere Angaben»
    expect(find.text('Protokoll'), findsNothing);
    expect(find.byType(FilterChip), findsNothing);
    expect(find.textContaining('Nur für Nachbarn im Rosenweg'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Port am Gerät'), '443');
    await t.enterText(find.widgetWithText(TextField, 'Bezeichnung'), 'Drucker Webseite');
    await t.tap(find.widgetWithText(FilledButton, 'Beantragen'));
    await t.pumpAndSettle();
    final k = letzter(a, 'POST', '/api/isp/portfreigaben/me');
    expect(k['protokoll'], 'tcp');
    expect(k['umfang'], isNot('internet'));
    expect(k['quell_haeuser'], isNotEmpty);
    // Dahinter die Liste mit dem neuen Antrag
    expect(find.byType(PortNeuSeite), findsNothing);
    expect(find.text('Drucker Webseite'), findsOneWidget);
  });

  testWidgets('Von aussen erreichbar: «Weitere Angaben» zeigt alles; Experte zeigt es gleich', (t) async {
    await zeigen(t);
    await start(t, 'vonAussen');
    await t.tap(find.byKey(const Key('port-weitere-angaben')));
    await t.pumpAndSettle();
    expect(find.text('Protokoll'), findsOneWidget);
    expect(find.byType(FilterChip), findsWidgets);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();

    experte.value = true;
    await t.pumpAndSettle();
    await start(t, 'vonAussen');
    expect(find.text('Protokoll'), findsOneWidget);
    expect(find.byKey(const Key('port-weitere-angaben')), findsNothing);
  });

  testWidgets('VPN: ein Knopf – der Schlüssel entsteht hier, die anderen Wege nur im Experten-Modus', (t) async {
    final a = await zeigen(t);
    await start(t, 'vpn');
    expect(find.byType(VpnNeuSeite), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<VpnSchluesselWeg>), findsNothing);
    await t.tap(find.widgetWithText(FilledButton, 'VPN-Konto anlegen'));
    await t.pumpAndSettle();
    final k = letzter(a, 'POST', '/api/isp/vpn-accounts');
    expect('${k['public_key']}', hasLength(44)); // nur der öffentliche Schlüssel geht an den Server
    expect(k.keys, isNot(contains('private_key')));
    expect(find.byType(VpnKontoSeite), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(gewaehlt(t), Reiter.vpnMail);

    experte.value = true;
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Start')));
    await t.pumpAndSettle();
    await start(t, 'vpn');
    expect(find.byType(DropdownButtonFormField<VpnSchluesselWeg>), findsOneWidget);
  });

  testWidgets('Eigenes Netz: drei Fragen, Zusammenfassung, Vorgaben wie das volle Formular', (t) async {
    final a = await zeigen(t);
    await start(t, 'netz');
    expect(find.byType(NetzWegSeite), findsOneWidget);
    // Ohne Zweck geht es nicht weiter (Pflicht wie im Formular)
    await t.tap(find.byKey(const Key('weg-netz-weiter')));
    await t.pumpAndSettle();
    expect(find.textContaining('wofür das Netz gebraucht wird'), findsOneWidget);
    await t.enterText(find.byKey(const Key('weg-netz-zweck')), 'Smart-Home-Geräte');
    await t.enterText(find.byKey(const Key('weg-netz-anzahl')), '12');
    await t.tap(find.byKey(const Key('weg-netz-weiter')));
    await t.pumpAndSettle();
    expect(find.text('So geht der Antrag an die Technik'), findsOneWidget);
    expect(find.text('bis 14 Geräte'), findsOneWidget);
    expect(find.textContaining('Für sich allein'), findsOneWidget);
    await t.tap(find.byKey(const Key('weg-netz-absenden')));
    await t.pumpAndSettle();
    final k = letzter(a, 'POST', '/api/isp/vlan-requests');
    expect(k['wohnung_id'], 3);
    expect(k['zweck'], 'Smart-Home-Geräte');
    expect(k['geraete_anzahl'], 12);
    expect(k['gewuenschte_groesse'], '/28');
    expect(k['kind'], 'subnet');
    expect(k['internet_zugriff'], isTrue);
    expect(k['with_wlan'], isFalse);
    expect(k['gewuenschter_name'], isNull);
    expect(k['mitnutzer_emails'], isEmpty);
    expect(k.containsKey('vrf_id'), isFalse); // «Für sich allein» wie die Vorgabe des Formulars
    expect(k['andere_vlans_zugriff'], isFalse);
    // Dahinter die Liste mit dem neuen Antrag
    expect(find.byType(NetzWegSeite), findsNothing);
    expect(find.widgetWithText(AppBar, 'Eigenes Netz'), findsOneWidget);
  });

  testWidgets('Eigenes Netz: ohne Gerätezahl «egal», mit WLAN auf Wunsch; Experte bekommt das volle Formular', (t) async {
    final a = await zeigen(t);
    await start(t, 'netz');
    await t.enterText(find.byKey(const Key('weg-netz-zweck')), 'Gäste');
    await t.tap(find.byKey(const Key('weg-netz-wlan')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('weg-netz-weiter')));
    await t.pumpAndSettle();
    expect(find.text('wählt die Technik'), findsOneWidget);
    await t.tap(find.byKey(const Key('weg-netz-absenden')));
    await t.pumpAndSettle();
    final k = letzter(a, 'POST', '/api/isp/vlan-requests');
    expect(k['gewuenschte_groesse'], isNull);
    expect(k['geraete_anzahl'], isNull);
    expect(k['with_wlan'], isTrue);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();

    experte.value = true;
    await t.pumpAndSettle();
    await start(t, 'netz');
    expect(find.byType(NetzWegSeite), findsNothing);
    expect(find.widgetWithText(AppBar, 'Netz beantragen'), findsOneWidget);
    expect(find.text('Fertiges Netz (empfohlen)'), findsOneWidget);
  });

  testWidgets('Mailadresse: Einfach ohne Platz und Notiz, mit dem Text «sofort / die Technik prüft»', (t) async {
    await zeigen(t);
    await start(t, 'mail');
    expect(gewaehlt(t), Reiter.vpnMail);
    await t.tap(find.widgetWithText(FilledButton, 'Mailbox beantragen'));
    await t.pumpAndSettle();
    expect(find.text('Sofort oder nach Prüfung'), findsOneWidget);
    expect(find.textContaining('Die Technik prüft zuerst'), findsOneWidget);
    expect(find.text('Platz in MB (Quota)'), findsNothing);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    experte.value = true;
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Mailbox beantragen'));
    await t.pumpAndSettle();
    expect(find.text('Platz in MB (Quota)'), findsOneWidget);
  });
}
