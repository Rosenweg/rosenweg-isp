// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/attrappe_technik.dart';
import 'package:rosenweg_internet/daten.dart';
import 'package:rosenweg_internet/daten_technik_netze.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'technik_hilfe.dart';

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  /// Die App nach der Anmeldung als Technik, Bereich «Technik», Reiter «Netzwerk-Anträge» offen.
  Future<(Attrappe, Dienste)> zeigen(WidgetTester t) async {
    // Handy-Anordnung und schmaler als die Tabelle der Listen (tkTabelleAb): die Karten stehen untereinander
    t.view.physicalSize = const Size(690, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe()..technik = true;
    final d = Dienste(vpn: SpeicherVpnSpeicher());
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: d)));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')));
    await t.pumpAndSettle();
    await tkOeffnen(t, 'Eigene Netze');
    return (a, d);
  }

  Finder inKarte(int id, String text) => find.descendant(of: find.byKey(ValueKey('netz-$id')), matching: find.text(text));

  Iterable<({String methode, String pfad, Object? koerper})> schreibend(Attrappe a) => a.anfragen.where((x) => x.methode != 'GET' && x.pfad.startsWith('/api/isp/vlan-requests/'));

  Map<String, dynamic> eintrag(Attrappe a, int id) => a.tk.netzAntraege.firstWhere((x) => x['id'] == id);

  String feld(WidgetTester t, String schluessel) => t.widget<TextField>(find.byKey(ValueKey(schluessel))).controller!.text;

  test('Attrappe: ohne Rolle 403; Regeln des Servers fuer Netzwerk-Antraege', () {
    final at = TechnikAttrappe();
    for (final (m, p) in [
      ('GET', '/api/isp/client-vlan-routers'),
      ('PUT', '/api/isp/vlan-requests/13'),
      ('GET', '/api/isp/vlan-requests/13/allocation-preview'),
      ('GET', '/api/isp/vlan-requests/14/provision-plan'),
      ('POST', '/api/isp/vlan-requests/14/provision'),
      ('GET', '/api/isp/vlan-requests/12/wlan-passwort'),
    ]) {
      expect(at.anfrage(m, p, {}, darf: false)!.status, 403, reason: '$m $p');
    }
    // Eigene Netze der Bewohner, Zurueckziehen und das Setzen des WLAN-Passworts gehoeren nicht hierher
    expect(at.anfrage('PUT', '/api/isp/vlan-requests/7', {'zweck': 'x'}, darf: true), isNull);
    expect(at.anfrage('DELETE', '/api/isp/vlan-requests/13', {}, darf: true), isNull);
    expect(at.anfrage('PUT', '/api/isp/vlan-requests/12/wlan-passwort', {}, darf: true), isNull);

    expect(at.anfrage('PUT', '/api/isp/vlan-requests/13', {}, darf: true)!.status, 400);
    expect(at.anfrage('PUT', '/api/isp/vlan-requests/13', {'status': 'approved', 'vlan_id': 912}, darf: true)!.status, 409); // VLAN schon vergeben
    expect(at.anfrage('PUT', '/api/isp/vlan-requests/13', {'mitnutzer_emails': ['quatsch']}, darf: true)!.status, 400);
    expect(at.anfrage('POST', '/api/isp/vlan-requests/13/provision', {}, darf: true)!.status, 500); // noch nicht genehmigt
    expect(at.anfrage('GET', '/api/isp/vlan-requests/13/wlan-passwort', {}, darf: true)!.status, 404);
    // Die Liste nennt das Passwort nie
    final liste = (at.anfrage('GET', '/api/isp/vlan-requests', {}, darf: true)!.json as Map)['vlan_requests'] as List;
    expect(liste.every((z) => (z as Map)['wlan_password'] == null), isTrue);
    expect(liste.map((z) => (z as Map)['has_wlan_password']), [false, false, true, false]);
    // Genehmigen ohne Router: nur genehmigt, nichts eingerichtet
    final r = at.anfrage('PUT', '/api/isp/vlan-requests/13', {'status': 'approved', 'vlan_id': 1306}, darf: true)!.json as Map;
    expect(r['status'], 'approved');
    expect(r['provisioning'], isNull);
  });

  test('Daten lesen: Antraege aller, Router, Vorschau zum Genehmigen, Plan und Ergebnis der Provisionierung', () async {
    final a = Attrappe()..technik = true;
    final api = IspApi(RosenwegApi(a));
    final l = await api.tkNetzAntraege();
    expect(l.map((x) => x.id), [13, 14, 12, 11]);
    expect(l.map((x) => x.status), ['pending', 'approved', 'deployed', 'rejected']);
    expect(l[0].offen, isTrue);
    expect(l[0].subnet, isTrue);
    expect(l[0].routerId, isNull);
    expect(l[0].angaben, ['Wohnung: 13.EG.2 (STWEG RW13)', 'Grösse: /28', 'Geräte: 6', 'Internet: ja']);
    expect(l[1].mitnutzer, ['max@beispiel.example']);
    expect(l[1].routerBezeichnung, 'Haus 13');
    expect(l[1].routerGeraet, 'CT 213');
    expect(l[1].routerClientVlan, 139);
    expect(l[1].hatWlanPasswort, isFalse);
    expect(l[1].notizen, 'Router-CT 213 war im Wartungsfenster');
    expect(l[2].routerGeraet, 'RouterOS r9-wohnungen');
    expect(l[2].hatWlanPasswort, isTrue);
    expect(l[2].angaben.last, 'UniFi-Net: dd44ee12');
    expect(l[3].titel, 'unbenannt');
    expect(l[3].ablehnungGrund, 'Dafür gibt es das Gastnetz');
    expect(l[3].angaben, ['Internet: ja']);

    final r = await api.tkRouter();
    expect(r.map((x) => x.titel), ['Client-VLAN 99 / RouterOS r9-wohnungen — Haus 9', 'Client-VLAN 139 / CT 213 — Haus 13', 'Client-VLAN 118 / CT 218 — ausser Betrieb']);
    expect(r.map((x) => x.aktiv), [true, true, false]);

    final v = await api.tkNetzVorschau(13);
    expect(v.vlan, 1306);
    expect(v.routerId, 2);
    expect(v.cidr, '192.168.113.32/28');
    expect(v.gateway, '192.168.113.33');
    expect(v.fehler, isNull);
    a.tk.vorschauFehler = true;
    final ohne = await api.tkNetzVorschau(13);
    expect(ohne.cidr, isNull);
    expect(ohne.fehler, 'Pool des Routers ist erschöpft');

    final p = await api.tkProvPlan(14);
    expect(p.hindernisse, isEmpty);
    expect(p.unifiText, '› wird angelegt');
    expect(p.ppskText, '› wird hinzugefügt');
    expect(p.router, 'CT 213 (Client-VLAN 139)');
    expect(p.script, contains('CT 213'));
    final p13 = await api.tkProvPlan(13);
    expect(p13.hindernisse, ['vlan_id fehlt (Antrag noch nicht approved?)', 'subnet_v4 fehlt (CIDR z.B. 100.64.99.16/28)', 'assigned_router_id fehlt (Tab "Router zuweisen")']);
    expect(p13.router, isNull);
    final p12 = await api.tkProvPlan(12);
    expect(p12.unifiText, 'bereits vorhanden');
    expect(p12.ppskText, 'Passwort bereits gesetzt');

    final e = TkProvErgebnis.aus({
      'ok': false,
      'steps': [
        {'step': 'unifi_network', 'ok': true, 'skipped': 'already_exists', 'unifi_network_id': '65f0aa11bb22cc33dd44ee12'},
        {'step': 'router_lxc', 'ok': false, 'run_manually': true},
      ],
      'errors': [
        {'step': 'ppsk', 'error': 'UniFi antwortet nicht'},
      ],
      'has_wlan_password': true,
      'wlan_password': 'darf-nie-gelesen-werden',
      'router_lxc_script': 'pct exec 213',
    });
    expect(e.ok, isFalse);
    expect(e.schritte, ['ok: unifi_network (already_exists) — net=dd44ee12', 'Fehler: router_lxc — von Hand ausführen (Script unten)']);
    expect(e.fehler, ['Fehler: ppsk: UniFi antwortet nicht']);
    expect(e.hatWlanPasswort, isTrue);
    expect(e.script, 'pct exec 213');
    expect(tkRouterGeraet('lxc', null, null), 'CT ?');
  });

  testWidgets('Liste: Stand, Marken und Angaben; je nach Stand die passenden Knoepfe', (t) async {
    final (a, _) = await zeigen(t);
    expect(inKarte(13, '#13 labor'), findsOneWidget);
    expect(inKarte(13, 'wartet'), findsOneWidget);
    expect(inKarte(13, 'von nora.neu@example.org'), findsOneWidget);
    expect(inKarte(13, 'SUBNET'), findsOneWidget);
    expect(inKarte(13, 'WLAN'), findsOneWidget);
    expect(inKarte(13, 'Zweck: Messgeräte getrennt vom Hausnetz'), findsOneWidget);
    expect(inKarte(13, 'Wohnung: 13.EG.2 (STWEG RW13)'), findsOneWidget);
    expect(inKarte(13, 'Bewilligen'), findsOneWidget);
    expect(inKarte(13, 'Ablehnen'), findsOneWidget);
    expect(inKarte(13, 'Router zuweisen …'), findsOneWidget);
    expect(inKarte(13, 'Einrichten'), findsNothing);
    expect(inKarte(13, 'Mitnutzer'), findsOneWidget);

    expect(inKarte(14, 'bewilligt'), findsOneWidget);
    expect(inKarte(14, 'von nora.neu@example.org · +1 Mitnutzer'), findsOneWidget);
    expect(inKarte(14, 'Router: Haus 13'), findsOneWidget);
    expect(inKarte(14, 'Netz-Gruppe eigene (VRF)'), findsOneWidget);
    expect(inKarte(14, 'Mitnutzer: max@beispiel.example'), findsOneWidget);
    expect(inKarte(14, 'Notizen Technik: Router-CT 213 war im Wartungsfenster'), findsOneWidget);
    expect(inKarte(14, 'Einrichten'), findsOneWidget);
    expect(inKarte(14, 'Von Hand eingerichtet'), findsOneWidget);
    expect(inKarte(14, 'Bewilligen'), findsNothing);

    expect(inKarte(12, 'läuft'), findsOneWidget);
    expect(inKarte(12, 'Einrichten'), findsOneWidget);
    expect(inKarte(12, 'Von Hand eingerichtet'), findsNothing);
    expect(inKarte(12, 'Router zuweisen …'), findsNothing);
    expect(inKarte(12, 'WLAN-Passwort: hinterlegt'), findsOneWidget);
    expect(inKarte(14, 'WLAN-Passwort: hinterlegt'), findsNothing);

    expect(inKarte(11, '#11 unbenannt'), findsOneWidget);
    expect(inKarte(11, 'abgelehnt'), findsOneWidget);
    expect(inKarte(11, 'VLAN'), findsOneWidget);
    expect(inKarte(11, 'Ablehnung: Dafür gibt es das Gastnetz'), findsOneWidget);
    expect(inKarte(11, 'Einrichten'), findsNothing);
    expect(a.anfragen.where((x) => x.pfad.contains('wlan-passwort')), isEmpty, reason: 'kein Passwort ohne ausdruecklichen Tipp');
  });

  testWidgets('403 vom Server: ruhiger Hinweis statt Liste', (t) async {
    // Die Rolle wurde eben entzogen: /auth/me nennt die Gruppe noch, der Endpunkt antwortet schon 403.
    final (a, _) = await zeigen(t);
    a.erzwungen['GET /api/isp/vlan-requests'] = (status: 403, json: {'error': 'Nur Technik/Präsident'});
    for (final reiter in ['Erschliessung', 'Eigene Netze']) {
      await tkOeffnen(t, reiter);
    }
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.'), findsOneWidget);
    expect(find.byKey(const ValueKey('netz-13')), findsNothing);
    await t.tap(find.text('Nochmals versuchen'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('netz-13')), findsOneWidget);
  });

  testWidgets('Bewilligen: Hinweis, wenn die VLAN-Nummer nicht gegen UniFi geprüft ist', (t) async {
    final (a, _) = await zeigen(t);
    const satz = 'UniFi war nicht erreichbar. Bitte prüfen Sie, ob die Nummer dort frei ist.';
    a.erzwungen['GET /api/isp/vlan-requests/13/allocation-preview'] = (status: 200, json: {'suggested_vlan_id': 1306, 'assigned_router_id': 2, 'allocation': {'cidr': '192.168.113.32/28'}, 'vlan_hinweis': satz});
    a.erzwungen['PUT /api/isp/vlan-requests/13'] = (status: 200, json: {'id': 13, 'status': 'approved', 'vlan_hinweis': satz});
    await t.tap(inKarte(13, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text(satz), findsOneWidget);
    await t.tap(find.text('Bewilligen & einrichten'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Bewilligt, aber bitte prüfen'), findsOneWidget);
    await t.tap(find.text('Verstanden'));
    await t.pumpAndSettle();
    expect(find.text('Antrag #13 bewilligen'), findsNothing);
  });

  testWidgets('Genehmigen: Vorschlag des Servers vorbelegt; Rueckfrage sagt, was passiert; Ergebnis des Einrichtens', (t) async {
    final (a, _) = await zeigen(t);
    await t.tap(inKarte(13, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Antrag #13 bewilligen'), findsOneWidget);
    expect(feld(t, 'ap-vlan'), '1306');
    expect(feld(t, 'ap-subnet'), '192.168.113.32/28');
    expect(feld(t, 'ap-gw'), '192.168.113.33');
    expect(feld(t, 'ap-von'), '192.168.113.34');
    expect(feld(t, 'ap-bis'), '192.168.113.46');
    expect(find.text('Schema <HausNr><NN> — Vorschlag: 1306'), findsOneWidget);
    expect(find.text('Client-VLAN 139 / CT 213 — Haus 13'), findsOneWidget);
    expect(find.textContaining('werden beim Bewilligen automatisch eingerichtet'), findsOneWidget);

    // Ohne VLAN-ID geht nichts an den Server
    await t.enterText(find.byKey(const ValueKey('ap-vlan')), '');
    await t.pump();
    await t.tap(find.text('Bewilligen & einrichten'));
    await t.pumpAndSettle();
    expect(find.text('VLAN-ID ist Pflicht (1 bis 4094).'), findsOneWidget);
    expect(schreibend(a), isEmpty);

    // VLAN schon vergeben: der Server lehnt ab, der Dialog bleibt offen
    await t.enterText(find.byKey(const ValueKey('ap-vlan')), '912');
    await t.pump();
    await t.tap(find.text('Bewilligen & einrichten'));
    await t.pumpAndSettle();
    expect(find.text('Eigenes Netz #13 bewilligen?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('VLAN-ID 912 ist bereits an Antrag #12 vergeben'), findsOneWidget);
    expect(eintrag(a, 13)['status'], 'pending');

    await t.enterText(find.byKey(const ValueKey('ap-vlan')), '1306');
    await t.pump();
    await t.tap(find.text('Bewilligen & einrichten'));
    await t.pumpAndSettle();
    expect(find.textContaining('werden beim Bewilligen automatisch eingerichtet'), findsWidgets);
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.methode, 'PUT');
    expect(schreibend(a).last.pfad, '/api/isp/vlan-requests/13');
    expect(schreibend(a).last.koerper, {
      'status': 'approved',
      'vlan_id': 1306,
      'subnet_v4': '192.168.113.32/28',
      'notizen_technik': null,
      'assigned_router_id': 2,
      'dhcp_gateway': '192.168.113.33',
      'dhcp_range_from': '192.168.113.34',
      'dhcp_range_to': '192.168.113.46',
    });
    expect(find.text('Antrag #13 bewilligen'), findsNothing);
    expect(find.text('Bewilligt und eingerichtet'), findsOneWidget);
    expect(find.text('ok: ppsk'), findsOneWidget);
    expect(find.text('ok: router_lxc'), findsOneWidget);
    expect(find.textContaining('WLAN-Passwort ist gesetzt'), findsOneWidget);
    await t.tap(find.text('Schliessen'));
    await t.pumpAndSettle();
    expect(inKarte(13, 'läuft'), findsOneWidget);
    expect(inKarte(13, 'Router: Haus 13'), findsOneWidget);
    expect(inKarte(13, 'VLAN-ID: 1306'), findsOneWidget);
    expect(inKarte(13, 'WLAN-Passwort: hinterlegt'), findsOneWidget);
  });

  testWidgets('Genehmigen: gelingt das Einrichten nur zum Teil, sagt die App es; Abbrechen schickt nichts', (t) async {
    final (a, _) = await zeigen(t);
    await t.tap(inKarte(13, 'Bewilligen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);

    a.tk.vorschauFehler = true;
    a.tk.provFehler = true;
    await t.tap(inKarte(13, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Subnet-Zuteilung: Pool des Routers ist erschöpft'), findsOneWidget);
    expect(feld(t, 'ap-subnet'), '');
    await t.enterText(find.byKey(const ValueKey('ap-subnet')), '192.168.113.48/28');
    await t.enterText(find.byKey(const ValueKey('ap-gw')), '192.168.113.49');
    await t.enterText(find.byKey(const ValueKey('ap-von')), '192.168.113.50');
    await t.enterText(find.byKey(const ValueKey('ap-bis')), '192.168.113.62');
    await t.enterText(find.byKey(const ValueKey('ap-notizen')), 'Pool von Hand gewählt');
    await t.pump();
    await t.tap(find.text('Bewilligen & einrichten'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen'));
    await t.pumpAndSettle();
    expect((schreibend(a).single.koerper as Map)['notizen_technik'], 'Pool von Hand gewählt');
    expect(find.text('Bewilligt, Einrichten nur teilweise gelungen'), findsOneWidget);
    expect(find.text('Fehler: router_lxc: Router nicht erreichbar'), findsOneWidget);
    // Das Script steht zugeklappt da
    expect(find.textContaining('Router-CT: Script'), findsOneWidget);
    expect(find.textContaining('pct exec 213'), findsNothing);
    await t.tap(find.textContaining('Router-CT: Script'));
    await t.pumpAndSettle();
    expect(find.textContaining('pct exec 213'), findsOneWidget);
    await t.tap(find.text('Schliessen'));
    await t.pumpAndSettle();
    expect(inKarte(13, 'bewilligt'), findsOneWidget);
    expect(inKarte(13, 'Einrichten'), findsOneWidget);
  });

  testWidgets('Ablehnen mit Grund; von Hand als eingerichtet markieren', (t) async {
    final (a, _) = await zeigen(t);
    await t.tap(inKarte(13, 'Ablehnen'));
    await t.pumpAndSettle();
    expect(find.text('Eigenes Netz #13 ablehnen?'), findsOneWidget);
    expect(find.textContaining('Der Antragsteller sieht die Ablehnung und den Grund.'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'Bitte das Gastnetz nehmen');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Ablehnen'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.koerper, {'status': 'rejected', 'ablehnung_grund': 'Bitte das Gastnetz nehmen'});
    expect(inKarte(13, 'abgelehnt'), findsOneWidget);
    expect(inKarte(13, 'Ablehnung: Bitte das Gastnetz nehmen'), findsOneWidget);
    expect(inKarte(13, 'Bewilligen'), findsNothing);

    await t.tap(inKarte(14, 'Von Hand eingerichtet'));
    await t.pumpAndSettle();
    expect(find.text('Antrag #14 von Hand als eingerichtet markieren?'), findsOneWidget);
    expect(find.textContaining('Am Netz wird dabei nichts umgestellt'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a).length, 1);
    await t.tap(inKarte(14, 'Von Hand eingerichtet'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Markieren'));
    await t.pumpAndSettle();
    final k = schreibend(a).last.koerper as Map;
    expect(k['status'], 'deployed');
    expect(DateTime.tryParse('${k['deployed_at']}'), isNotNull);
    expect(inKarte(14, 'läuft'), findsOneWidget);
    expect(inKarte(14, 'Von Hand eingerichtet'), findsNothing);
  });

  testWidgets('Router zuweisen und Mitnutzer aendern; Fehler des Servers bleibt im Dialog', (t) async {
    final (a, _) = await zeigen(t);
    await t.tap(inKarte(14, 'Router zuweisen …'));
    await t.pumpAndSettle();
    expect(find.text('Router für Antrag #14'), findsOneWidget);
    expect(find.text('Client-VLAN 139 / CT 213 — Haus 13'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('netz-router')));
    await t.pumpAndSettle();
    // Der Router ausser Betrieb steht nicht zur Wahl
    expect(find.textContaining('ausser Betrieb'), findsNothing);
    await t.tap(find.text('— kein Router —').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Zuweisen'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.koerper, {'assigned_router_id': null});
    expect(inKarte(14, 'kein Router'), findsOneWidget);

    // Ohne Router fehlt eine Voraussetzung: der Plan sagt es, einrichten geht nicht
    await t.tap(inKarte(14, 'Einrichten'));
    await t.pumpAndSettle();
    expect(find.text('Voraussetzungen fehlen:'), findsOneWidget);
    expect(find.text('• assigned_router_id fehlt (Tab "Router zuweisen")'), findsOneWidget);
    expect(find.text('Router: — kein Router zugewiesen'), findsOneWidget);
    expect(find.text('Jetzt einrichten'), findsNothing);
    await t.tap(find.text('Schliessen'));
    await t.pumpAndSettle();

    await t.tap(inKarte(14, 'Mitnutzer'));
    await t.pumpAndSettle();
    expect(find.text('Mitnutzer von Antrag #14'), findsOneWidget);
    expect(feld(t, 'netz-mitnutzer'), 'max@beispiel.example');
    await t.enterText(find.byKey(const ValueKey('netz-mitnutzer')), 'max@beispiel.example, quatsch');
    await t.pump();
    await t.tap(find.text('Mitnutzer speichern'));
    await t.pumpAndSettle();
    expect(find.text('Ungültige E-Mail-Adresse bei den Mitnutzern'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('netz-mitnutzer')), 'max@beispiel.example; eva@beispiel.example');
    await t.pump();
    await t.tap(find.text('Mitnutzer speichern'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.koerper, {
      'mitnutzer_emails': ['max@beispiel.example', 'eva@beispiel.example'],
    });
    expect(find.text('Mitnutzer von Antrag #14'), findsNothing);
    expect(inKarte(14, 'Mitnutzer: max@beispiel.example, eva@beispiel.example'), findsOneWidget);
  });

  testWidgets('Verlangt der Server eine frische Anmeldung, fragt die App nach; abgelehnt bleibt sein Satz stehen', (t) async {
    final (a, _) = await zeigen(t);
    await t.tap(inKarte(14, 'Mitnutzer'));
    await t.pumpAndSettle();
    a.erzwungen['PUT /api/isp/vlan-requests/14'] = (status: 403, json: {'error': 'Bitte zuerst neu anmelden', 'reauth': true});
    await t.tap(find.text('Mitnutzer speichern'));
    await t.pumpAndSettle();
    // Die Rueckfrage der Basis liegt ueber dem eigenen Dialog – nichts wird still wiederholt
    expect(find.text('Bitte bestätigen'), findsOneWidget);
    expect(find.text('Bestätigen'), findsOneWidget);
    expect(schreibend(a), hasLength(1));
    await t.tap(find.text('Abbrechen').last);
    await t.pumpAndSettle();
    expect(find.text('Bitte bestätigen'), findsNothing);
    // Abgelehnt: der Dialog bleibt offen, der Satz des Servers steht da, kein zweiter Versuch
    expect(find.text('Mitnutzer von Antrag #14'), findsOneWidget);
    expect(find.textContaining('Bitte zuerst neu anmelden'), findsOneWidget);
    expect(schreibend(a), hasLength(1));
  });

  testWidgets('Provisionieren: erst der Plan, dann auf ausdruecklichen Knopf einrichten', (t) async {
    final (a, _) = await zeigen(t);
    await t.tap(inKarte(14, 'Einrichten'));
    await t.pumpAndSettle();
    expect(find.text('Antrag #14 einrichten'), findsOneWidget);
    expect(find.text('Alle Voraussetzungen erfüllt.'), findsOneWidget);
    expect(find.text('UniFi-Netz: › wird angelegt'), findsOneWidget);
    expect(find.text('WLAN-Passwort (PPSK): › wird hinzugefügt'), findsOneWidget);
    expect(find.text('Router: CT 213 (Client-VLAN 139)'), findsOneWidget);
    expect(schreibend(a), isEmpty, reason: 'der Plan allein richtet nichts ein');
    await t.tap(find.text('Schliessen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);
    expect(eintrag(a, 14)['status'], 'approved');

    a.tk.provFehler = true;
    await t.tap(inKarte(14, 'Einrichten'));
    await t.pumpAndSettle();
    await t.tap(find.text('Jetzt einrichten'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.pfad, '/api/isp/vlan-requests/14/provision');
    expect(find.text('Nur teilweise eingerichtet'), findsOneWidget);
    expect(find.text('Fehler: router_lxc: Router nicht erreichbar'), findsOneWidget);
    await t.tap(find.text('Erneut laufen lassen'));
    await t.pumpAndSettle();
    expect(find.text('Eingerichtet'), findsOneWidget);
    expect(find.text('ok: unifi_network (already_exists) — net=dd44ee14'), findsOneWidget);
    expect(find.text('ok: ppsk (already_set)'), findsOneWidget);
    await t.tap(find.text('Schliessen'));
    await t.pumpAndSettle();
    expect(inKarte(14, 'läuft'), findsOneWidget);
    expect(inKarte(14, 'WLAN-Passwort: hinterlegt'), findsOneWidget);
  });

  testWidgets('WLAN-Passwort eines fremden Netzes: erst auf Tipp, mit Bildschirmschutz, Verbergen raeumt auf', (t) async {
    final (a, d) = await zeigen(t);
    expect(a.anfragen.where((x) => x.pfad.contains('wlan-passwort')), isEmpty);
    expect(find.text('Beispiel-Buero-42'), findsNothing);
    expect(d.schutz.offen, 0);
    await t.tap(inKarte(12, 'Anzeigen (wird protokolliert)'));
    await t.pumpAndSettle();
    expect(a.anfragen.last.pfad, '/api/isp/vlan-requests/12/wlan-passwort');
    expect(find.byKey(const ValueKey('netz-pw-12')), findsOneWidget);
    expect(d.schutz.offen, 1);
    await t.tap(inKarte(12, 'Verbergen'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('netz-pw-12')), findsNothing);
    expect(d.schutz.offen, 0);
    expect(inKarte(12, 'WLAN-Passwort: hinterlegt'), findsOneWidget);

    // Reiter verlassen: nichts bleibt stehen
    await t.tap(inKarte(12, 'Anzeigen (wird protokolliert)'));
    await t.pumpAndSettle();
    expect(d.schutz.offen, 1);
    await tkOeffnen(t, 'Erschliessung');
    expect(d.schutz.offen, 0);
    await tkOeffnen(t, 'Eigene Netze');
    expect(find.byKey(const ValueKey('netz-pw-12')), findsNothing);
    expect(inKarte(12, 'WLAN-Passwort: hinterlegt'), findsOneWidget);
  });

  testWidgets('Anmeldung mit der Karte: Bestaetigung per E-Mail wird gezeigt, nichts ist passiert', (t) async {
    final (a, _) = await zeigen(t);
    a.tk.perEmail = true;
    await t.tap(inKarte(13, 'Ablehnen'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Ablehnen'));
    await t.pumpAndSettle();
    expect(find.text('Bestätigung per E-Mail nötig'), findsOneWidget);
    await t.tap(find.text('Verstanden'));
    await t.pumpAndSettle();
    expect(eintrag(a, 13)['status'], 'pending');

    a.tk.perEmail = true;
    await t.tap(inKarte(14, 'Einrichten'));
    await t.pumpAndSettle();
    await t.tap(find.text('Jetzt einrichten'));
    await t.pumpAndSettle();
    expect(find.text('Bestätigung per E-Mail nötig'), findsOneWidget);
    await t.tap(find.text('Verstanden'));
    await t.pumpAndSettle();
    expect(find.text('Antrag #14 einrichten'), findsNothing);
    expect(eintrag(a, 14)['status'], 'approved');
  });
}
