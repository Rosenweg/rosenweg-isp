// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/modus.dart';
import 'package:rosenweg_internet/qr_bild.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'package:rosenweg_internet/speedtest.dart';
import 'package:rosenweg_internet/wireguard.dart';

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  late List<Uri> geoeffnet;
  late SpeicherVpnSpeicher vpn;
  late List<String> textAbrufe;

  Future<Attrappe> zeigen(WidgetTester t, Size groesse, {bool geteilt = false, bool ohneWohnung = false, WgSchluessel? schluessel}) async {
    t.view.physicalSize = groesse;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    geoeffnet = [];
    vpn = SpeicherVpnSpeicher();
    textAbrufe = [];
    final a = Attrappe()..ohneWohnung = ohneWohnung;
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    s.geteiltesTelefon = geteilt;
    final dienste = Dienste(
      vpn: vpn,
      speedtest: Speedtest(client: speedtestAttrappe(), dauer: const Duration(milliseconds: 300), verbindung: () async => 'Kabel'),
      oeffnen: (u) async {
        geoeffnet.add(u);
        return true;
      },
    );
    await t.pumpWidget(RosenwegRahmen(
        sitzung: s,
        inhalt: (_) => Haupt(
              sitzung: s,
              dienste: dienste,
              // Text-Antworten (WireGuard-Konfiguration) kommen sonst ueber den Datei-Abruf der Sitzung
              textLaden: (pfad) async {
                textAbrufe.add(pfad);
                return vpnKonfigAttrappe(int.parse(RegExp(r'/(\d+)/config$').firstMatch(pfad)!.group(1)!));
              },
            )));
    await t.pumpAndSettle();
    return a;
  }

  /// Reiter «Mehr» und dort den Eintrag öffnen (netz, ports, v6, web, maildomain, vxlan).
  Future<void> mehr(WidgetTester t, String id) async {
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Mehr')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(ValueKey('mehr-$id')));
    await t.tap(find.byKey(ValueKey('mehr-$id')));
    await t.pumpAndSettle();
  }

  /// Reiter «Anschluss» (Karte der Erschliessung, Geräte, allgemeiner Anschluss).
  Future<void> anschluss(WidgetTester t) async {
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Anschluss')));
    await t.pumpAndSettle();
  }

  // Diese Tests prüfen alle Angaben samt Fachwörtern: Experten-Ansicht. Die Vorgabe «Einfach» prüft
  // test/modus_test.dart.
  setUp(() => experte.value = true);
  tearDown(() => experte.value = false);

  testWidgets('Handy: fuenf Reiter, Uebersicht mit Lage, Anschluss und Stoerung melden', (t) async {
    await zeigen(t, const Size(412, 1600));
    expect(find.byType(NavigationBar), findsOneWidget);
    for (final n in ['Start', 'Anschluss', 'WLAN', 'VPN & Mail', 'Mehr']) {
      expect(find.text(n), findsWidgets);
    }
    expect(find.text('Lage in Rosenweg 9'), findsOneWidget);
    expect(find.text('Switch-Tausch im Keller'), findsOneWidget);
    expect(find.text('Was möchten Sie tun?'), findsOneWidget);
    await anschluss(t);
    expect(find.text('Läuft'), findsOneWidget);
    expect(find.text('1000/1000 Mbit/s'), findsOneWidget);
  });

  testWidgets('Stoerung melden: Reparatur, Kategorie netzwerk, Anschluss im Text', (t) async {
    await zeigen(t, const Size(412, 3800)); // die Anschluss-Karte mit offenem Adressblock ist lang
    await t.dragUntilVisible(find.text('Störung melden').last, find.byType(ListView).first, const Offset(0, -200));
    await t.tap(find.widgetWithText(FilledButton, 'Störung melden'));
    await t.pumpAndSettle();
    expect(geoeffnet, hasLength(1));
    final u = geoeffnet.single;
    expect('${u.scheme}://${u.host}${u.path}', 'https://pwa.rosenweg4303.ch/reparatur/');
    expect(u.queryParameters['kategorie'], 'netzwerk');
    expect(u.queryParameters['text'], contains('RW9-3.OG'));
    expect(u.queryParameters['text'], contains('Läuft'));
    // MAC und Passwoerter gehoeren nicht in die Meldung
    expect(u.toString(), isNot(contains('942a6f')));
    expect(u.toString(), isNot(contains('94%3A2a')));
  });

  testWidgets('Speedtest: misst gegen den Server im Haus und haengt das Ergebnis an die Meldung', (t) async {
    await zeigen(t, const Size(412, 1600));
    await t.dragUntilVisible(find.text('Messen'), find.byType(ListView).first, const Offset(0, -200));
    await t.ensureVisible(find.text('Messen')); // nicht unter der Reiterleiste
    await t.pumpAndSettle();
    await t.runAsync(() async {
      await t.tap(find.text('Messen'));
      await Future<void>.delayed(const Duration(seconds: 2));
    });
    await t.pumpAndSettle();
    expect(find.text('Nochmals messen'), findsOneWidget);
    expect(find.textContaining('Dieses Gerät war dabei am Kabel.'), findsOneWidget);
    // Die Karte «Störung melden» steht ueber der Messung
    await t.dragUntilVisible(find.widgetWithText(FilledButton, 'Störung melden'), find.byType(ListView).first, const Offset(0, 200));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Störung melden'));
    await t.pumpAndSettle();
    expect(geoeffnet.last.queryParameters['text'], contains('Messung'));
    expect(geoeffnet.last.queryParameters['text'], contains('(Kabel)'));
  });

  testWidgets('MAC aendern: prueft vorher, schickt sie normalisiert', (t) async {
    final a = await zeigen(t, const Size(412, 1600));
    await anschluss(t);
    await t.dragUntilVisible(find.textContaining('MAC ändern'), find.byType(ListView).first, const Offset(0, -200));
    await t.tap(find.textContaining('MAC ändern'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'xyz');
    await t.tap(find.text('Speichern'));
    await t.pumpAndSettle();
    expect(find.textContaining('12 Zeichen'), findsOneWidget);
    await t.enterText(find.byType(TextField), '01:00:5E:00:00:01'); // Gruppen-Adresse
    await t.tap(find.text('Speichern'));
    await t.pumpAndSettle();
    expect(find.textContaining('Gruppen-Adresse'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'AA-BB-CC-DD-EE-02');
    await t.tap(find.text('Speichern'));
    await t.pumpAndSettle();
    final put = a.anfragen.lastWhere((r) => r.methode == 'PUT');
    expect(put.pfad, '/api/isp/subscribers/me/1/mac');
    expect((put.koerper as Map)['mac'], 'aa:bb:cc:dd:ee:02');
  });

  testWidgets('Adressblock: freie Adresse reservieren (MAC geprueft, normalisiert), eigene loesen', (t) async {
    final a = await zeigen(t, const Size(412, 3800));
    await anschluss(t);
    // eigene Reservierung vorhanden -> der Block ist offen
    expect(find.text('100.64.99.30 · Einheit 3 · 100.64.99.0/24'), findsNothing);
    expect(find.text('100.64.99.30 – 100.64.99.39 · Wohnung 3 · 100.64.99.0/24'), findsOneWidget);
    expect(find.text('100.64.99.31'), findsOneWidget);
    expect(find.textContaining('Drucker Büro'), findsOneWidget);
    expect(find.text('belegt (reserviert)'), findsOneWidget);
    expect(find.text('Gerät entfernen'), findsNWidgets(3)); // die eigene Reservierung, das Gerät ohne feste Adresse und das am allgemeinen Anschluss
    // .30 gibt die Technik vor: keine Aktion; .32 belegt ein Geraet ohne Reservierung, .33-.39 sind frei
    expect(find.text('Eintragen'), findsNWidgets(8));

    await t.tap(find.text('Eintragen').at(1)); // 100.64.99.33
    await t.pumpAndSettle();
    expect(find.text('Gerät eintragen'), findsNWidgets(2)); // Knopf im Block und Titel des Dialogs
    final dialog = find.byType(AlertDialog);
    await t.tap(find.descendant(of: dialog, matching: find.text('Eintragen')));
    await t.pumpAndSettle();
    expect(find.textContaining('12 Zeichen'), findsOneWidget);
    expect(find.textContaining('Bitte eine Bezeichnung'), findsOneWidget);
    await t.enterText(find.descendant(of: dialog, matching: find.byType(TextField)).at(0), 'B8-27-EB-10-20-33');
    await t.enterText(find.descendant(of: dialog, matching: find.byType(TextField)).at(1), 'Bastelrechner');
    await t.tap(find.descendant(of: dialog, matching: find.text('Eintragen')));
    await t.pumpAndSettle();
    final post = a.anfragen.lastWhere((r) => r.methode == 'POST');
    expect(post.pfad, '/api/isp/subscribers/me/1/reservierungen');
    expect(post.koerper, {'ip': '100.64.99.33', 'mac': 'b8:27:eb:10:20:33', 'bezeichnung': 'Bastelrechner'});
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('Bastelrechner'), findsOneWidget);
    expect(find.text('Gerät entfernen'), findsNWidgets(4)); // zwei eigene, eines ohne feste Adresse, eines am allgemeinen Anschluss

    await t.tap(find.text('Gerät entfernen').first); // Drucker Büro, 100.64.99.31
    await t.pumpAndSettle();
    expect(find.text('Gerät entfernen?'), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Gerät entfernen')));
    await t.pumpAndSettle();
    expect(a.anfragen.last.methode, 'GET'); // danach neu geladen
    expect(a.anfragen.any((r) => r.methode == 'DELETE' && r.pfad == '/api/isp/subscribers/me/1/reservierungen/21'), isTrue);
    expect(find.textContaining('Drucker Büro'), findsNothing);
  });

  testWidgets('Adressblock: laufendes Geraet festhalten (MAC fest), Ablehnung des Servers steht im Dialog', (t) async {
    final a = await zeigen(t, const Size(412, 3800));
    await anschluss(t);
    await t.tap(find.text('Eintragen').first); // 100.64.99.32, belegt durch laptop-erika
    await t.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    final mac = t.widget<TextField>(find.descendant(of: dialog, matching: find.byType(TextField)).at(0));
    expect(mac.readOnly, isTrue);
    expect(mac.controller!.text, '3c:22:fb:10:20:32');
    await t.enterText(find.descendant(of: dialog, matching: find.byType(TextField)).at(1), 'Laptop');
    a.erzwungen['POST /api/isp/subscribers/me/1/reservierungen'] = (status: 409, json: {'error': 'Per WLAN geht das nur über einen Access Point in Rosenweg 9.'});
    await t.tap(find.descendant(of: dialog, matching: find.text('Eintragen')));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget); // bleibt offen
    expect(find.textContaining('nur über einen Access Point in Rosenweg 9'), findsOneWidget);
    await t.tap(find.descendant(of: dialog, matching: find.text('Eintragen')));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('Laptop'), findsWidgets);
  });

  testWidgets('Gastnetz an der Dose: Einschalten fragt nach, Abschalten nicht', (t) async {
    final a = await zeigen(t, const Size(412, 3800));
    await anschluss(t);
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
    await t.tap(find.byType(SwitchListTile));
    await t.pumpAndSettle();
    expect(find.text('Gast-WLAN über Ihren eigenen WLAN-Sender ausstrahlen?'), findsOneWidget);
    expect(a.anfragen.any((r) => r.methode == 'PUT'), isFalse);
    await t.tap(find.text('Einschalten'));
    await t.pumpAndSettle();
    final put = a.anfragen.lastWhere((r) => r.methode == 'PUT');
    expect(put.pfad, '/api/isp/subscribers/me/1/gastnetz');
    expect(put.koerper, {'an': true});
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
    await t.tap(find.byType(SwitchListTile));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect((a.anfragen.lastWhere((r) => r.methode == 'PUT').koerper as Map)['an'], isFalse);
  });

  testWidgets('Portweiterleitung: Vorgabe nur Rosenweg-Netz, alle Haeuser; Liste zeigt Status und Wege', (t) async {
    final a = await zeigen(t, const Size(412, 4200));
    await mehr(t, 'ports');
    expect(find.text('Drucker für Haus 13'), findsOneWidget);
    expect(find.text('Läuft'), findsOneWidget); // dasselbe Wort wie bei eigenen Netzen und IPv6-Netzen
    expect(find.textContaining('nur für Nachbarn im Rosenweg · aus Häuser 9, 13'), findsOneWidget);
    expect(find.textContaining('GBT'), findsNothing); // das Fachwort kommt in der App nicht vor
    await t.tap(find.text('Gerät von aussen erreichbar machen'));
    await t.pumpAndSettle();
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    expect(find.text('Eine Zahl von 1 bis 65535.'), findsOneWidget);
    expect(a.anfragen.any((r) => r.methode == 'POST'), isFalse);
    await t.enterText(find.widgetWithText(TextField, 'Port am Gerät'), '443');
    await t.enterText(find.widgetWithText(TextField, 'Bezeichnung'), 'Drucker Web');
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    final post = a.anfragen.lastWhere((r) => r.methode == 'POST');
    expect(post.pfad, '/api/isp/portfreigaben/me');
    expect(post.koerper, {
      'subscriber_id': 1, 'ziel_ip': '100.64.99.31', 'ziel_port': '443', 'protokoll': 'tcp', 'umfang': 'gbt',
      'quell_haeuser': [9, 11, 13, 0], 'ziel_ip6': null, 'bezeichnung': 'Drucker Web',
    });
    expect(find.text('Drucker Web'), findsOneWidget);
    expect(find.text('Wartet auf die Technik'), findsOneWidget);
    expect(find.textContaining('sobald die Technik bewilligt'), findsOneWidget);
  });

  testWidgets('Portweiterleitung: aus dem Internet nur nach Warnung; ohne Haus nur im Internet erlaubt; Loeschen', (t) async {
    final a = await zeigen(t, const Size(412, 4200));
    await mehr(t, 'ports');
    await t.tap(find.text('Gerät von aussen erreichbar machen'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Port am Gerät'), '8443');
    await t.enterText(find.widgetWithText(TextField, 'Bezeichnung'), 'Drucker aussen');
    await t.tap(find.text('Keine'));
    await t.pumpAndSettle();
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Mindestens ein Haus'), findsOneWidget); // nur Rosenweg-Netz braucht ein Haus
    // Schalter: erst die Warnung, Abbrechen laesst ihn aus
    await t.tap(find.byType(SwitchListTile));
    await t.pumpAndSettle();
    expect(find.text('Wirklich aus dem Internet erreichbar machen?'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
    await t.tap(find.byType(SwitchListTile));
    await t.pumpAndSettle();
    await t.tap(find.text('Ja, aus dem Internet'));
    await t.pumpAndSettle();
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
    expect(find.textContaining('Jeder auf der Welt'), findsOneWidget); // Warnung bleibt sichtbar
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    final k = a.anfragen.lastWhere((r) => r.methode == 'POST').koerper as Map;
    expect(k['umfang'], 'internet');
    expect(k['quell_haeuser'], isEmpty);
    expect(find.textContaining('aus dem Internet · aus keine Häuser'), findsOneWidget);
    expect(find.text('public.rosenweg4303.ch:9002'), findsOneWidget);

    await t.tap(find.byTooltip('Löschen (sofort zu)')); // die aktive
    await t.pumpAndSettle();
    expect(find.textContaining('wird sofort geschlossen'), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Löschen')));
    await t.pumpAndSettle();
    expect(a.anfragen.any((r) => r.methode == 'DELETE' && r.pfad == '/api/isp/portfreigaben/me/41'), isTrue);
    expect(find.text('Drucker für Haus 13'), findsNothing);
  });

  testWidgets('Eigene Netze: Liste mit Stand, Werten und Mitnutzern; aendern nur offene Antraege; beantragen', (t) async {
    final a = await zeigen(t, const Size(412, 4200));
    await mehr(t, 'netz');
    expect(find.text('Werkstatt'), findsOneWidget);
    expect(find.text('Läuft'), findsNWidgets(2)); // zwei eigene Netze
    expect(find.textContaining('VLAN 907 · 192.168.99.48/28'), findsOneWidget);
    expect(find.text('Mitnutzer: max@beispiel.example'), findsOneWidget);
    expect(find.textContaining('Sie nutzen es mit'), findsOneWidget);
    expect(find.text('Nicht mehr mitnutzen'), findsOneWidget); // Atelier: nur Mitnutzer
    expect(find.text('Netz löschen'), findsOneWidget); // Werkstatt läuft
    expect(find.text('Zurückziehen'), findsOneWidget); // Smart-Home ist offen
    expect(find.text('Ändern'), findsOneWidget); // nur der offene Antrag
    await t.tap(find.byTooltip('Werte Ihres Netzes'));
    await t.pumpAndSettle();
    expect(find.text('192.168.99.50 – 192.168.99.62'), findsOneWidget);
    expect(find.text('255.255.255.240'), findsOneWidget);
    // IPv6 wie auf der Webseite: Netz, Gateway und der angekuendigte DNS
    final dialog = find.byType(AlertDialog);
    for (final text in ['IPv6-Netz', '2a02:16a:1400:f090::/64', '2a02:16a:1400:f090::1', 'IPv6-DNS', '2a02:16a:1400:15::1']) {
      expect(find.descendant(of: dialog, matching: find.text(text)), findsOneWidget, reason: text);
    }
    await t.tap(find.text('Schliessen'));
    await t.pumpAndSettle();

    // Offenen Antrag aendern: Mitnutzer dazu, Felder wie der Server sie fuer den Antragsteller erlaubt.
    await t.tap(find.text('Ändern'));
    await t.pumpAndSettle();
    expect(find.text('Gehört zu'), findsNothing);
    await t.enterText(find.widgetWithText(TextField, 'Mitnutzer (freiwillig)'), 'Anna@Beispiel.example, kein-mail');
    await t.tap(find.text('Speichern'));
    await t.pumpAndSettle();
    expect(find.text('Keine E-Mail-Adresse: kein-mail'), findsOneWidget);
    expect(a.anfragen.any((r) => r.methode == 'PUT'), isFalse);
    await t.enterText(find.widgetWithText(TextField, 'Mitnutzer (freiwillig)'), 'Anna@Beispiel.example');
    await t.tap(find.text('Speichern'));
    await t.pumpAndSettle();
    final put = a.anfragen.lastWhere((r) => r.methode == 'PUT');
    expect(put.pfad, '/api/isp/vlan-requests/9');
    expect(put.koerper, {
      'gewuenschter_name': 'Smart-Home', 'zweck': 'Lampen und Sensoren getrennt vom Hausnetz', 'gewuenschte_groesse': '/29', 'geraete_anzahl': 5,
      'internet_zugriff': true, 'kind': 'subnet', 'with_wlan': true, 'mitnutzer_emails': ['anna@beispiel.example'],
    });
    expect(find.text('Mitnutzer: anna@beispiel.example'), findsOneWidget);

    // Neu beantragen: Zweck ist Pflicht, Name nach Server-Regel.
    await t.tap(find.text('Netz beantragen'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Wunsch-Name (freiwillig)'), 'Büro');
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    expect(find.textContaining('ohne Umlaute'), findsOneWidget);
    expect(find.textContaining('wofür das Netz gebraucht wird'), findsOneWidget);
    expect(a.anfragen.any((r) => r.methode == 'POST'), isFalse);
    await t.enterText(find.widgetWithText(TextField, 'Wunsch-Name (freiwillig)'), 'Buero');
    await t.enterText(find.widgetWithText(TextField, 'Zweck'), 'Arbeitsrechner und Drucker');
    await t.tap(find.text('Nur das abgetrennte Netz (nur VLAN)'));
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    final post = a.anfragen.lastWhere((r) => r.methode == 'POST');
    expect(post.pfad, '/api/isp/vlan-requests');
    expect(post.koerper, {
      'wohnung_id': 3, 'gewuenschter_name': 'Buero', 'zweck': 'Arbeitsrechner und Drucker', 'gewuenschte_groesse': null, 'geraete_anzahl': null,
      'internet_zugriff': true, 'kind': 'vlan', 'with_wlan': false, 'mitnutzer_emails': <String>[], 'andere_vlans_zugriff': false,
    });
    expect(find.text('Buero'), findsOneWidget);
    expect(find.textContaining('Ihr Antrag ist bei der Technik'), findsOneWidget);
  });

  testWidgets('Eigene Netze: WLAN-Passwort erst nach Zeigen, zufaellig als Vorgabe; Loeschen warnt je nach Rolle', (t) async {
    final a = await zeigen(t, const Size(412, 4200));
    await mehr(t, 'netz');
    expect(find.text('Beispiel-Werkstatt-77'), findsNothing);
    await t.tap(find.text('Zeigen'));
    await t.pumpAndSettle();
    expect(find.text('Beispiel-Werkstatt-77'), findsOneWidget);
    await t.tap(find.text('QR-Code'));
    await t.pumpAndSettle();
    expect(t.widget<QrBild>(find.byType(QrBild)).data, contains('Beispiel-Werkstatt-77'));

    await t.tap(find.text('WLAN-Passwort ändern'));
    await t.pumpAndSettle();
    expect(find.textContaining('Alle Geräte in diesem Netz müssen danach das neue Passwort eingeben'), findsOneWidget);
    // Eigenes Passwort: Regel des Servers schon in der App, Ablehnung des Servers im Dialog.
    await t.tap(find.text('Eigenes Passwort wählen'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Neues Passwort'), 'kurz');
    await t.tap(find.text('Passwort setzen'));
    await t.pumpAndSettle();
    expect(find.text('Das Passwort braucht 8 bis 63 Zeichen.'), findsOneWidget);
    expect(a.anfragen.any((r) => r.methode == 'PUT'), isFalse);
    await t.enterText(find.widgetWithText(TextField, 'Neues Passwort'), 'Schon-Vergeben-1');
    await t.tap(find.text('Passwort setzen'));
    await t.pumpAndSettle();
    expect(find.textContaining('schon vergeben'), findsOneWidget);
    // Zufaellig: ohne Passwort an den Server, der wuerfelt.
    await t.tap(find.text('Eigenes Passwort wählen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Zufälliges Passwort setzen'));
    await t.pumpAndSettle();
    final put = a.anfragen.lastWhere((r) => r.methode == 'PUT');
    expect(put.pfad, '/api/isp/vlan-requests/7/wlan-passwort');
    expect(put.koerper, <String, dynamic>{});
    expect(find.text('Beispiel-Gewuerfelt-42'), findsOneWidget);

    // Mitnutzer traegt sich nur aus; der Antragsteller baut das laufende Netz ab.
    await t.tap(find.text('Nicht mehr mitnutzen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Das Netz selbst bleibt bestehen'), findsOneWidget);
    await t.tap(find.text('Nicht mehr mitnutzen').last);
    await t.pumpAndSettle();
    expect(a.anfragen.last.methode == 'GET' && a.anfragen.any((r) => r.methode == 'DELETE' && r.pfad == '/api/isp/vlan-requests/8'), isTrue);
    expect(find.text('Atelier'), findsNothing);
    await t.tap(find.text('Netz löschen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Alle Geräte in diesem Netz verlieren die Verbindung'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(find.text('Werkstatt'), findsOneWidget);
  });

  testWidgets('IPv6 fuer eigenen Router: aktives Praefix mit Netzen und Hinweisen; beantragen nur fuer freie Geraete; zurueckziehen', (t) async {
    final a = await zeigen(t, const Size(412, 5800));
    await mehr(t, 'v6');
    expect(find.text('IPv6 für meinen eigenen Router (/60, 16 Netze)'), findsWidgets); // Titel der Seite und des Abschnitts
    expect(find.text('2a02:16a:1400:f930::/60'), findsOneWidget);
    expect(find.textContaining('kein NAT/NPTv6'), findsOneWidget);
    // WAN des Routers: Adresse, Netz, Gateway (global und Link-Local) und DNS des Hausnetzes.
    expect(find.text('WAN Ihres Routers (Hausnetz)'), findsOneWidget);
    expect(find.text('2a02:16a:1400:15:962a:6fff:fe1c:3baf'), findsOneWidget);
    expect(find.text('IPv6-Gateway (Link-Local)'), findsOneWidget);
    expect(find.text('fe80::1:2ff:fe03:405'), findsOneWidget);
    expect(find.textContaining('Bitte der Technik melden'), findsOneWidget); // aktives gibt nur die Technik zurueck
    await t.tap(find.text('Die 16 Netze (/64) daraus'));
    await t.pumpAndSettle();
    expect(find.text('2a02:16a:1400:f93f::/64'), findsOneWidget);

    await t.tap(find.text('IPv6-Netze beantragen'));
    await t.pumpAndSettle();
    // Der Router am Anschluss hat schon ein Praefix: zur Wahl steht nur der reservierte Drucker.
    expect(find.textContaining('Router am Anschluss – 100.64.99.50'), findsNothing);
    expect(find.textContaining('Drucker Büro – 100.64.99.31 (RW9-3.OG)'), findsOneWidget);
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    final post = a.anfragen.lastWhere((r) => r.methode == 'POST');
    expect(post.pfad, '/api/isp/ipv6-client/me');
    expect(post.koerper, {'subscriber_id': 1, 'mac': 'd8:3a:dd:10:20:31'});
    expect(find.text('Drucker Büro'), findsOneWidget);
    expect(find.textContaining('Sie bewilligt ihn und teilt die Netze zu'), findsOneWidget);
    // Jetzt ist kein Geraet mehr frei.
    expect(t.widget<ButtonStyleButton>(find.ancestor(of: find.text('IPv6-Netze beantragen'), matching: find.bySubtype<ButtonStyleButton>())).onPressed, isNull);

    await t.tap(find.descendant(of: find.ancestor(of: find.text('Drucker Büro'), matching: find.byType(Container)).first, matching: find.text('Zurückziehen')));
    await t.pumpAndSettle();
    await t.tap(find.text('Zurückziehen').last);
    await t.pumpAndSettle();
    expect(a.anfragen.any((r) => r.methode == 'DELETE' && r.pfad == '/api/isp/ipv6-client/me/52'), isTrue);
    expect(find.text('Drucker Büro'), findsNothing);
  });

  testWidgets('WLAN: Haus-Passwort erst nach Zeigen, kein Teilen; Gast-QR teilbar', (t) async {
    await zeigen(t, const Size(412, 1400));
    await t.tap(find.text('WLAN').last);
    await t.pumpAndSettle();
    expect(find.text('Rosenweg 9'), findsOneWidget);
    expect(find.text('Beispiel-Haus9-Passwort'), findsNothing);
    await t.tap(find.text('Zeigen'));
    await t.pumpAndSettle();
    expect(find.text('Beispiel-Haus9-Passwort'), findsOneWidget);
    // Haus-QR: erst auf Wunsch, mit dem WLAN-Text; kein Teilen-Knopf an der Haus-Karte
    expect(find.byType(QrBild), findsOneWidget); // nur der Gast-QR
    await t.tap(find.text('QR-Code zeigen'));
    await t.pumpAndSettle();
    final qr = t.widgetList<QrBild>(find.byType(QrBild)).map((q) => q.data).toList();
    expect(qr, contains('WIFI:T:WPA;S:Rosenweg;P:Beispiel-Haus9-Passwort;;'));
    expect(qr, contains('WIFI:T:nopass;S:Rosenweg-Guest;;'));
    expect(find.text('QR-Code teilen'), findsOneWidget); // nur beim Gast
  });

  testWidgets('VPN: Schluessel entsteht auf dem Geraet, an die API geht nur der oeffentliche', (t) async {
    final a = await zeigen(t, const Size(412, 1600));
    await t.tap(find.text('VPN & Mail').last);
    await t.pumpAndSettle();
    expect(find.text('Handy von Erika'), findsOneWidget);
    expect(find.textContaining('Schlüssel nicht auf diesem Gerät'), findsOneWidget); // Handy von Erika
    expect(find.textContaining('Schlüssel auf dem Server (Rückfall)'), findsOneWidget); // Laptop
    expect(find.textContaining('WireGuard · peer-1'), findsOneWidget);
    await t.tap(find.text('Neues VPN-Konto'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Tablet');
    await t.tap(find.text('VPN-Konto anlegen'));
    await t.pumpAndSettle();

    final post = a.anfragen.singleWhere((r) => r.methode == 'POST' && r.pfad == '/api/isp/vpn-accounts');
    final body = post.koerper as Map;
    expect(wgOeffentlichGueltig('${body['public_key']}'), isTrue);
    expect(body['bezeichnung'], 'Tablet');
    expect(body['vlan'], 99);
    expect(body.keys, isNot(contains('private_key')));
    // Der private Schluessel liegt nur im Speicher des Geraets und passt zum oeffentlichen
    final konfig = vpn.daten[3]!;
    final privat = RegExp(r'PrivateKey = (\S+)').firstMatch(konfig)!.group(1)!;
    expect(base64.decode(privat).length, 32);
    expect(base64.encode(wgOeffentlichAus(base64.decode(privat))), body['public_key']);
    expect(jsonEncode(a.anfragen.map((r) => r.koerper).toList()), isNot(contains(privat)));
    expect(konfig, isNot(contains('%PRIVATKEY%')));
    // Danach: Konto mit QR zum Import
    expect(find.text('Tablet'), findsWidgets);
    expect(t.widget<QrBild>(find.byType(QrBild)).data, konfig);
  });

  testWidgets('VPN: Konto auf anderem Geraet zeigt keinen Schluessel, aber den oeffentlichen auf Wunsch', (t) async {
    await zeigen(t, const Size(412, 1600));
    await t.tap(find.text('VPN & Mail').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Handy von Erika'));
    await t.pumpAndSettle();
    expect(find.byType(QrBild), findsNothing);
    expect(find.textContaining('liegt nicht auf diesem Gerät'), findsOneWidget);
    expect(find.text('Konfiguration und QR-Code abrufen'), findsNothing); // der Server kennt den Schluessel nicht
    expect(find.text('Name auf dem VPN-Server: peer-1'), findsOneWidget);
    expect(find.text('Zuletzt verbunden: noch nie'), findsOneWidget);
    expect(find.text('HANDY-OEFFENTLICH-NUR-ATTRAPPE-0000000000000='), findsNothing);
    await t.tap(find.text('Öffentlichen Schlüssel anzeigen'));
    await t.pumpAndSettle();
    expect(find.text('HANDY-OEFFENTLICH-NUR-ATTRAPPE-0000000000000='), findsOneWidget);
    expect(textAbrufe, isEmpty);
  });

  testWidgets('VPN: Schluessel auf dem Server -> Konfiguration und QR erst auf Wunsch abrufen, nie speichern; Loeschen', (t) async {
    final a = await zeigen(t, const Size(412, 1800));
    vpn.daten[1] = '[Interface]\nPrivateKey = lokal\n';
    await t.tap(find.text('VPN & Mail').last);
    await t.pumpAndSettle();
    expect(find.text('Schlüssel auf diesem Gerät', findRichText: true), findsNothing); // steht in der Zeile mit weiterem Text
    await t.tap(find.text('Laptop'));
    await t.pumpAndSettle();
    expect(find.byType(QrBild), findsNothing);
    expect(textAbrufe, isEmpty);
    await t.tap(find.text('Konfiguration und QR-Code abrufen'));
    await t.pumpAndSettle();
    expect(textAbrufe, ['/api/isp/vpn-accounts/2/config']);
    expect(t.widget<QrBild>(find.byType(QrBild)).data, vpnKonfigAttrappe(2));
    expect(find.text('In Zwischenablage'), findsOneWidget);
    expect(vpn.daten.containsKey(2), isFalse); // nichts auf dem Geraet abgelegt
    await t.tap(find.byTooltip('Löschen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Löschen').last);
    await t.pumpAndSettle();
    expect(a.anfragen.any((r) => r.methode == 'DELETE' && r.pfad == '/api/isp/vpn-accounts/2'), isTrue);
    expect(find.text('Laptop'), findsNothing);
  });

  testWidgets('VPN neu mit Schluessel vom Server: erst nach Rueckfrage, ohne public_key; Konfiguration gleich gezeigt', (t) async {
    final a = await zeigen(t, const Size(412, 1800));
    await t.tap(find.text('VPN & Mail').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Neues VPN-Konto'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Alter Router');
    await t.tap(find.text('Auf diesem Gerät erzeugen (empfohlen)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Schlüssel vom Server (Rückfall)').last);
    await t.pumpAndSettle();
    await t.tap(find.text('VPN-Konto anlegen'));
    await t.pumpAndSettle();
    expect(find.text('Schlüssel vom Server?'), findsOneWidget);
    expect(a.anfragen.any((r) => r.methode == 'POST' && r.pfad == '/api/isp/vpn-accounts'), isFalse);
    await t.tap(find.text('Trotzdem anlegen'));
    await t.pumpAndSettle();
    final body = a.anfragen.singleWhere((r) => r.methode == 'POST' && r.pfad == '/api/isp/vpn-accounts').koerper as Map;
    expect(body['public_key'], isNull);
    expect(body['backend'], 'wireguard');
    expect(body['bezeichnung'], 'Alter Router');
    // die Konfiguration des Servers steht gleich da (QR), aber nicht im Speicher des Geraets
    expect(t.widget<QrBild>(find.byType(QrBild)).data, vpnKonfigAttrappe(3));
    expect(vpn.daten, isEmpty);
    expect(textAbrufe, isEmpty);
  });

  testWidgets('VPN neu mit eigenem oeffentlichen Schluessel: geprueft, Vorlage einmal gezeigt, nichts gespeichert', (t) async {
    final a = await zeigen(t, const Size(412, 1800));
    await t.tap(find.text('VPN & Mail').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Neues VPN-Konto'));
    await t.pumpAndSettle();
    await t.tap(find.text('Auf diesem Gerät erzeugen (empfohlen)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Eigener öffentlicher Schlüssel').last);
    await t.pumpAndSettle();
    final feld = find.widgetWithText(TextField, 'Öffentlicher Schlüssel des Geräts');
    await t.enterText(feld, 'kein Schlüssel');
    await t.tap(find.text('VPN-Konto anlegen'));
    await t.pumpAndSettle();
    expect(find.textContaining('44 Zeichen'), findsOneWidget);
    expect(a.anfragen.any((r) => r.methode == 'POST'), isFalse);
    final oeffentlich = wgSchluesselErzeugen().oeffentlich;
    await t.enterText(feld, oeffentlich);
    await t.tap(find.text('VPN-Konto anlegen'));
    await t.pumpAndSettle();
    final body = a.anfragen.singleWhere((r) => r.methode == 'POST' && r.pfad == '/api/isp/vpn-accounts').koerper as Map;
    expect(body['public_key'], oeffentlich);
    expect(find.text('Angaben für die WireGuard-App'), findsOneWidget);
    expect(find.textContaining('<privater Schlüssel Ihres Geräts>'), findsOneWidget);
    expect(find.textContaining('%PRIVATKEY%'), findsNothing);
    expect(vpn.daten, isEmpty);
  });

  testWidgets('Uebersicht: Begruessung, Lampen der Dienste, Anschluss mit STWEG, Art, VLAN und zugewiesener Adresse', (t) async {
    await zeigen(t, const Size(412, 2400));
    expect(find.textContaining('Hallo'), findsOneWidget);
    expect(find.text('Webdienste'), findsOneWidget);
    expect(find.text('Alle Systeme laufen.'), findsOneWidget);
    expect(find.textContaining('WARTUNG GEPLANT'), findsOneWidget);
    await anschluss(t);
    expect(find.text('Gemeinschaft (STWEG)'), findsOneWidget);
    expect(find.text('RW9'), findsOneWidget);
    expect(find.text('FTTH'), findsOneWidget);
    expect(find.text('RW9-Clients · VLAN 99'), findsOneWidget);
    expect(find.text('Zugewiesene Adresse'), findsOneWidget);
    await t.dragUntilVisible(find.text('Init7 (Switzerland) Ltd.'), find.byType(ListView).first, const Offset(0, -300));
    expect(find.text('T+T-Raum Rosenweg 9 UG'), findsOneWidget);
  });

  testWidgets('Uebersicht: gestoerter Dienst und Wartung eines anderen Hauses (UniFi-Update) stehen da', (t) async {
    t.view.physicalSize = const Size(412, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe();
    a.erzwungen['GET /api/isp/status-summary'] = (status: 200, json: {'mail': false, 'web': true, 'internet': true});
    a.erzwungen['GET /api/isp/maintenance/public'] = (
      status: 200,
      json: {
        'maintenance': [
          {'id': 6, 'title': 'Access Point Haus 13 wird aktualisiert', 'severity': 'info', 'status': 'active', 'scope': {'houses': [13]}, 'auto_source': 'unifi_device_update'},
        ],
      }
    );
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher()))));
    await t.pumpAndSettle();
    expect(find.text('Einige Dienste sind eingeschränkt.'), findsOneWidget);
    expect(find.text('Access Point Haus 13 wird aktualisiert'), findsOneWidget);
    expect(find.textContaining('(UNIFI-UPDATE ERKANNT) · BETRIFFT IHR HAUS NICHT'), findsOneWidget);
    expect(find.text('Switch-Tausch im Keller'), findsOneWidget); // die des eigenen Hauses bleibt
  });

  testWidgets('WLAN: Passwort kopieren ohne es zu zeigen; Netz und VLAN an der Karte', (t) async {
    await zeigen(t, const Size(412, 1400));
    String? kopiert;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') kopiert = (c.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await t.tap(find.text('WLAN').last);
    await t.pumpAndSettle();
    expect(find.text('VLAN 99 · RW9-Clients'), findsOneWidget);
    await t.tap(find.byTooltip('Passwort kopieren'));
    await t.pump();
    expect(kopiert, 'Beispiel-Haus9-Passwort');
    expect(find.text('Beispiel-Haus9-Passwort'), findsNothing); // bleibt verdeckt
    await t.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('Mail: Dienst-Karte, Angaben der Mailbox, Einrichtung im Mailprogramm; Sonderwunsch geht an die Technik', (t) async {
    final a = await zeigen(t, const Size(412, 3200));
    await t.tap(find.text('VPN & Mail').last);
    await t.pumpAndSettle();
    expect(find.text('PMG (Spam-Filter): läuft'), findsOneWidget);
    expect(find.text('smtp.rosenweg9.ch:587'), findsOneWidget);
    expect(find.textContaining('Erika Muster · sofort eingerichtet · Platz 1024 MB'), findsOneWidget);
    expect(find.text('Login: erika@beispiel.example'), findsOneWidget);
    await t.tap(find.text('Webmail öffnen'));
    expect(geoeffnet.single.toString(), 'https://webmail.rosenweg9.ch');
    await t.tap(find.text('Einrichtung im Mailprogramm'));
    await t.pumpAndSettle();
    expect(find.text('imap.beispiel.example · Port 993 · SSL/TLS'), findsOneWidget);
    expect(find.text('smtp.beispiel.example · Port 465 · SSL/TLS'), findsOneWidget);
    // Antrag mit mehr Quota: kein Passwort, wartet auf die Technik
    await t.tap(find.text('Mailbox beantragen'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'erika.archiv');
    await t.enterText(find.widgetWithText(TextField, 'Platz in MB (Quota)'), '4096');
    await t.enterText(find.widgetWithText(TextField, 'Notizen (nur bei Sonderwunsch)'), 'Archiv');
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    final body = a.anfragen.lastWhere((r) => r.methode == 'POST' && r.pfad == '/api/isp/mailbox-requests').koerper as Map;
    expect(body['quota_mb'], 4096);
    expect(body['notizen'], 'Archiv');
    expect(find.text('Beispiel-Neu-5678'), findsNothing);
    expect(find.text('Wartet auf die Technik'), findsOneWidget);
  });

  testWidgets('Mail: nur meine, Passwort erst nach Zeigen, Anfangspasswort loeschen', (t) async {
    final a = await zeigen(t, const Size(412, 3600)); // VPN und Mail stehen untereinander
    await t.tap(find.text('VPN & Mail').last);
    await t.pumpAndSettle();
    expect(find.text('erika@beispiel.example'), findsOneWidget);
    expect(a.anfragen.any((r) => r.pfad == '/api/isp/mailbox-requests?nur=meine'), isTrue);
    expect(find.text('Beispiel-Anfang-1234'), findsNothing);
    await t.tap(find.text('Zeigen'));
    await t.pumpAndSettle();
    expect(find.text('Beispiel-Anfang-1234'), findsOneWidget);
    await t.tap(find.text('Anfangspasswort löschen'));
    await t.pumpAndSettle();
    expect(a.anfragen.any((r) => r.pfad == '/api/isp/mailbox-requests/11/clear-password'), isTrue);
    expect(find.text('Anfangspasswort löschen'), findsNothing);
  });

  testWidgets('Mail: neue Mailbox zeigt das Passwort einmal', (t) async {
    final a = await zeigen(t, const Size(412, 1600));
    await t.tap(find.text('VPN & Mail').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Mailbox beantragen'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Ab..c');
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Nur Buchstaben'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'erika.privat');
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    expect(find.text('erika.privat@beispiel.example'), findsOneWidget);
    expect(find.text('Beispiel-Neu-5678'), findsOneWidget);
    expect(a.anfragen.last.pfad, '/api/isp/mailbox-requests');
  });

  testWidgets('Mail: Funktionsadresse geht an die Technik, kein Passwort, Liste zeigt das Warten', (t) async {
    await zeigen(t, const Size(412, 1600));
    await t.tap(find.text('VPN & Mail').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Mailbox beantragen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Funktionsadressen wie info@'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'info');
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    expect(find.text('Beispiel-Neu-5678'), findsNothing);
    expect(find.textContaining('prüft zuerst die Technik'), findsOneWidget);
    expect(find.text('Wartet auf die Technik'), findsOneWidget);
  });

  testWidgets('Mail: offenen Antrag zuruecknehmen; aktive Mailbox hat kein Loeschen; Spam-Quarantaene oeffnet die Seite', (t) async {
    final a = await zeigen(t, const Size(412, 2600));
    await t.tap(find.text('VPN & Mail').last);
    await t.pumpAndSettle();
    expect(find.text('Antrag zurücknehmen'), findsNothing); // erika@ ist aktiv
    expect(find.textContaining('Löschen kann sie nur die Technik'), findsOneWidget);
    await t.tap(find.text('Spam-Quarantäne öffnen'));
    await t.pumpAndSettle();
    expect(geoeffnet.single.toString(), 'https://quarantine.rosenweg9.ch/quarantine');
    // Funktionsadresse beantragen -> wartet auf die Technik -> zuruecknehmen
    await t.tap(find.text('Mailbox beantragen'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'info');
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Antrag zurückziehen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Zurückziehen'));
    await t.pumpAndSettle();
    expect(a.anfragen.any((r) => r.methode == 'DELETE' && RegExp(r'^/api/isp/mailbox-requests/\d+$').hasMatch(r.pfad)), isTrue);
    expect(find.text('info@beispiel.example'), findsNothing);
  });

  testWidgets('VRF: wechseln am laufenden Netz warnt und schickt allein vrf_id; neues VRF im Antrag', (t) async {
    final a = await zeigen(t, const Size(412, 5600));
    await mehr(t, 'netz');
    expect(find.text('Netz-Gruppe (VRF): für sich allein'), findsNWidgets(2)); // Werkstatt und Smart-Home
    await t.tap(find.text('Netz-Gruppe ändern').first);
    await t.pumpAndSettle();
    expect(find.text('Netz-Gruppe für „Werkstatt“'), findsOneWidget);
    expect(find.textContaining('kurz unterbrochen'), findsOneWidget);
    await t.tap(find.text('Heimnetz'));
    await t.tap(find.text('Speichern'));
    await t.pumpAndSettle();
    final put = a.anfragen.lastWhere((r) => r.methode == 'PUT');
    expect(put.pfad, '/api/isp/vlan-requests/7');
    expect(put.koerper, {'vrf_id': 2});
    expect(find.text('Netz-Gruppe (VRF): Heimnetz'), findsOneWidget);

    await t.tap(find.text('Netz beantragen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Für sich allein'));
    await t.pumpAndSettle();
    await t.tap(find.text('Neue Gruppe anlegen …').last);
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Name der Gruppe'), 'Büro');
    await t.tap(find.text('Anlegen'));
    await t.pumpAndSettle();
    expect(find.textContaining('ohne Umlaute'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Name der Gruppe'), 'IoT');
    await t.tap(find.text('Anlegen'));
    await t.pumpAndSettle();
    expect(a.anfragen.lastWhere((r) => r.methode == 'POST').koerper, {'wohnung_id': 3, 'name': 'IoT'});
    await t.enterText(find.widgetWithText(TextField, 'Zweck'), 'Sensoren');
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    final post = a.anfragen.lastWhere((r) => r.methode == 'POST' && r.pfad == '/api/isp/vlan-requests');
    expect((post.koerper as Map)['vrf_id'], 3);
    expect((post.koerper as Map)['kind'], 'subnet');
    expect(find.text('Netz-Gruppe (VRF): IoT'), findsOneWidget);
  });

  testWidgets('Verbundenes Netz (VXLAN) beantragen: nur mit bestaetigtem Schleifen-Hinweis, Nummer innen geprueft; kein Fachwort GBT', (t) async {
    final a = await zeigen(t, const Size(412, 5600));
    await mehr(t, 'netz');
    await t.tap(find.text('Netz beantragen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Netz mit einer anderen Wohnung verbinden (VXLAN)'));
    await t.pumpAndSettle();
    expect(find.textContaining('GBT'), findsNothing);
    expect(find.textContaining('Schleife durch das Rosenweg-Netz'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Zweck'), 'Verbindung zum Hobbyraum');
    await t.enterText(find.widgetWithText(TextField, 'Nummer des Netzes in der Verbindung (innere VLAN-Nummer)'), '5000');
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    expect(find.textContaining('von 1 bis 4094'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Nummer des Netzes in der Verbindung (innere VLAN-Nummer)'), '30');
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    expect(find.text('Bitte den Hinweis zur Schleife bestätigen.'), findsOneWidget);
    expect(a.anfragen.any((r) => r.methode == 'POST'), isFalse);
    await t.tap(find.textContaining('Ich habe das geprüft.'));
    await t.tap(find.text('Beantragen'));
    await t.pumpAndSettle();
    final k = a.anfragen.lastWhere((r) => r.methode == 'POST').koerper as Map;
    expect([k['art'], k['kind'], k['vxlan_id'], k['vxlan_innen'], k['schleife_bestaetigt'], k.containsKey('vrf_id')], ['vxlan', 'vlan', 5, '30', true, false]);
    expect(find.textContaining('Verbunden über Juro (VNI 1000), innen Tag 30'), findsOneWidget);
  });

  testWidgets('VXLAN: Liste mit Rollen, Zustimmungen, Einladung annehmen, Aenderungsantrag bewilligen, einladen', (t) async {
    final a = await zeigen(t, const Size(412, 6400));
    await mehr(t, 'vxlan');
    expect(find.textContaining('GBT'), findsNothing);
    expect(find.text('Juro'), findsOneWidget);
    expect(find.textContaining('VNI 1000 · Besitzerin RW9-3.OG'), findsOneWidget);
    expect(find.text('wartet auf die Wohnung, der die Adresse gehört'), findsOneWidget);
    expect(find.text('Löschen'), findsOneWidget); // nur am eigenen VXLAN
    expect(find.text('Bearbeiten'), findsOneWidget); // Atelier-Link: Einladung noch offen

    // Wartet auf Sie: Gegenstelle im eigenen Block, Aenderungsantrag an mein VXLAN
    expect(find.text('Wartet auf Sie'), findsOneWidget);
    await t.tap(find.text('Zustimmen'));
    await t.pumpAndSettle();
    final zu = a.anfragen.lastWhere((r) => r.methode == 'POST');
    expect(zu.pfad, '/api/isp/vxlans/9/gegenstellen/entscheid');
    expect(zu.koerper, {'adresse': '100.64.99.33', 'entscheid': 'ja'});
    expect(find.text('Zustimmung zurückziehen'), findsOneWidget);
    await t.tap(find.text('Bewilligen').first);
    await t.pumpAndSettle();
    final bew = a.anfragen.lastWhere((r) => r.methode == 'POST');
    expect(bew.pfad, '/api/isp/vxlans/5/aenderungen/31');
    expect(bew.koerper, {'entscheid': 'ja'});
    expect(find.textContaining('MTU 1400'), findsOneWidget);
    expect(find.text('Bewilligen'), findsNothing);

    await t.tap(find.text('Einladung für RW9-3.OG annehmen'));
    await t.pumpAndSettle();
    expect(a.anfragen.lastWhere((r) => r.methode == 'POST').koerper, {'wohnung_id': 3});
    expect(find.text('Bearbeiten'), findsNWidgets(2));
    expect(find.text('RW9-3.OG austreten'), findsOneWidget);

    await t.tap(find.text('Wohnung einladen'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Bezeichnung der Wohnung'), '9.EG.9');
    await t.tap(find.text('Einladen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Wohnung nicht gefunden'), findsOneWidget); // Meldung des Servers
  });

  testWidgets('Verbindung anlegen: Vorgaben vom Server, Pruefung wie der Server, Netz mit Nummer innen', (t) async {
    final a = await zeigen(t, const Size(412, 6400));
    await mehr(t, 'vxlan');
    await t.tap(find.text('Verbindung anlegen'));
    await t.pumpAndSettle();
    expect(find.textContaining('GBT'), findsNothing);
    await t.tap(find.textContaining('Werkstatt · VLAN 907'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Adresse 1'), '192.168.1.1');
    await t.tap(find.widgetWithText(FilledButton, 'Verbindung anlegen'));
    await t.pumpAndSettle();
    expect(find.textContaining('aus dem Rosenweg-Netz (100.64.x.x)'), findsOneWidget);
    expect(find.textContaining('kein öffentlicher WireGuard-Schlüssel'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Adresse 1'), '100.64.139.101');
    await t.enterText(find.widgetWithText(TextField, 'Öffentlicher WireGuard-Schlüssel der Gegenstelle'), 'Qm1hZ2ljLWV4YW1wbGUta2V5LW5vdC1yZWFsLTAwMDA=');
    await t.tap(find.widgetWithText(FilledButton, 'Verbindung anlegen'));
    await t.pumpAndSettle();
    expect(find.text('Bitte den Hinweis zur Schleife bestätigen.'), findsOneWidget);
    expect(a.anfragen.any((r) => r.methode == 'POST'), isFalse);
    await t.tap(find.textContaining('Ich habe das geprüft.'));
    await t.tap(find.widgetWithText(FilledButton, 'Verbindung anlegen'));
    await t.pumpAndSettle();
    final post = a.anfragen.lastWhere((r) => r.methode == 'POST');
    expect(post.pfad, '/api/isp/vxlans');
    expect(post.koerper, {
      'wohnung_id': 3, 'vni': 1002, 'port': 51821, 'mtu': 1370, 'unterlage': 'wireguard', 'lernen': false, 'quelle': '100.64.99.30',
      'gegenstellen': [
        {'adresse': '100.64.139.101', 'schluessel': 'Qm1hZ2ljLWV4YW1wbGUta2V5LW5vdC1yZWFsLTAwMDA='},
      ],
      'schleife_bestaetigt': true,
      'netze': [
        {'antrag_id': 7, 'innen': 907},
      ],
    });
    expect(find.text('VXLAN 1002'), findsOneWidget);
    expect(find.textContaining('Werkstatt · innen Tag 907'), findsOneWidget);
  });

  testWidgets('Geteiltes Telefon: dieselben Bereiche und Rechte wie am eigenen Geraet', (t) async {
    await zeigen(t, const Size(412, 3800), geteilt: true);
    // Die geteilte Anmeldung kennt keinen Namen – die Begrüssung nimmt den vom Server
    expect(find.text('Hallo, Erika.'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('VPN & Mail'), findsWidgets);
    expect(find.text('Messen'), findsWidgets);
    await anschluss(t);
    expect(find.textContaining('MAC ändern'), findsWidgets);
    expect(find.text('Gerät eintragen'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsOneWidget);
  });

  testWidgets('Ohne Wohnung: kein Anschluss, kein Haus-WLAN, kein VPN, nur Gast', (t) async {
    await zeigen(t, const Size(412, 1600), ohneWohnung: true);
    await anschluss(t);
    expect(find.textContaining('kein Anschluss erfasst'), findsOneWidget);
    await t.tap(find.text('WLAN').last);
    await t.pumpAndSettle();
    expect(find.textContaining('kein Haus-WLAN hinterlegt'), findsOneWidget);
    expect(find.text('Gast-WLAN'), findsOneWidget);
    await t.tap(find.text('VPN & Mail').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Neues VPN-Konto'));
    await t.pumpAndSettle();
    expect(find.textContaining('Bewohner mit einer Wohnung'), findsOneWidget);
  });

  testWidgets('Fehler der API: ganzer Satz mit Nochmals', (t) async {
    t.view.physicalSize = const Size(412, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe();
    a.erzwungen['GET /api/isp/stoerungen/meine'] = (status: 500, json: {'error': 'Datenbank kaputt'});
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, dienste: Dienste(vpn: SpeicherVpnSpeicher()))));
    await t.pumpAndSettle();
    expect(find.text('Nochmals'), findsOneWidget);
  });

  testWidgets('Desktop: Navigation links', (t) async {
    await zeigen(t, const Size(1200, 800));
    expect(find.byType(NavigationRail), findsOneWidget);
  });

  testWidgets('Allgemeiner Anschluss: Liste, anmelden mit Pruefung wie der Server, zurueckgeben', (t) async {
    final a = await zeigen(t, const Size(412, 5800));
    await anschluss(t);
    expect(find.text('Gerät an einem allgemeinen Anschluss'), findsOneWidget);
    expect(find.text('Access Point Keller'), findsOneWidget);
    expect(find.text('Zivilschutz Nord, Dose 3'), findsOneWidget);
    expect(find.text('Ort: Waschküche Haus 9, neben dem Fenster'), findsOneWidget);
    expect(find.text('Grund: Dort gibt es keine Dose'), findsOneWidget);
    // Aktives Geraet: Angaben fuers Einrichten von Hand wie bei einer Reservierung (IPv4 und IPv6).
    final karte = find.ancestor(of: find.text('Access Point Keller'), matching: find.byType(Column)).first;
    final info = find.descendant(of: karte, matching: find.byTooltip('Angaben für eine feste Einrichtung'));
    expect(info, findsOneWidget);
    await t.tap(info);
    await t.pumpAndSettle();
    expect(find.text('100.64.99.61'), findsOneWidget);
    expect(find.text('IPv6-Gateway'), findsOneWidget);
    expect(find.text('2a02:16a:1400:15::/64'), findsOneWidget);
    await t.tap(find.text('Schliessen'));
    await t.pumpAndSettle();

    await t.tap(find.text('Gerät dort eintragen'));
    await t.pumpAndSettle();
    // leer absenden: Fehler wie der Server, nichts geht raus
    await t.tap(find.widgetWithText(FilledButton, 'Beantragen'));
    await t.pumpAndSettle();
    expect(find.text('Bitte einen Namen für das Gerät angeben'), findsOneWidget);
    expect(find.text('Keine gültige MAC-Adresse'), findsOneWidget);
    expect(a.allg.antraege.length, 2);
    await t.enterText(find.widgetWithText(TextField, 'Name des Geräts'), 'Neuer AP');
    await t.enterText(find.widgetWithText(TextField, 'MAC-Adresse des Geräts'), '01:00:5e:00:00:01');
    await t.pumpAndSettle();
    expect(find.text('Das ist keine Geräte-MAC'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'MAC-Adresse des Geräts'), '02-AA-00-00-00-99');
    await t.tap(find.widgetWithText(FilledButton, 'Beantragen'));
    await t.pumpAndSettle();
    expect(find.text('Neuer AP'), findsOneWidget);
    final neu = a.allg.antraege.first;
    expect(neu['status'], 'beantragt');
    expect(neu['mac'], '02:aa:00:00:00:99');
    expect(neu['port_id'], 2);
    expect('${neu['ip']}'.startsWith('100.64.99.'), isTrue);
    expect(neu['ip'], isNot('100.64.99.61')); // die Adresse des aktiven Geraets wird nicht nochmals angeboten

    // aktive Freigabe zurueckgeben
    await t.tap(find.text('Gerät entfernen').last);
    await t.pumpAndSettle();
    expect(find.text('Gerät entfernen?'), findsOneWidget);
    await t.tap(find.text('Gerät entfernen').last);
    await t.pumpAndSettle();
    expect(a.allg.antraege.firstWhere((x) => x['id'] == 41)['status'], 'entzogen');
    expect(find.text('Beendet'), findsOneWidget);
  });

  testWidgets('Allgemeiner Anschluss: Dose nicht in der Liste -> Ort als Freitext', (t) async {
    final a = await zeigen(t, const Size(412, 5800));
    await anschluss(t);
    await t.tap(find.text('Gerät dort eintragen'));
    await t.pumpAndSettle();
    await t.tap(find.byType(DropdownButtonFormField<int>));
    await t.pumpAndSettle();
    await t.tap(find.text('Die Dose steht nicht in der Liste …').last);
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Name des Geräts'), 'Kamera Velo');
    await t.enterText(find.widgetWithText(TextField, 'MAC-Adresse des Geräts'), '02:aa:00:00:00:77');
    await t.tap(find.widgetWithText(FilledButton, 'Beantragen'));
    await t.pumpAndSettle();
    expect(find.text('Bitte beschreiben, wo die Dose ist'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Ort der Dose'), 'Veloraum Haus 11, links');
    await t.tap(find.widgetWithText(FilledButton, 'Beantragen'));
    await t.pumpAndSettle();
    expect(a.allg.antraege.first['port_id'], isNull);
    expect(a.allg.antraege.first['ort'], 'Veloraum Haus 11, links');
    expect(find.text('Ort: Veloraum Haus 11, links'), findsOneWidget);
  });

  testWidgets('Allgemeiner Anschluss: ohne Anschluss kein Abschnitt', (t) async {
    await zeigen(t, const Size(412, 3800), ohneWohnung: true);
    expect(find.text('Gerät an einem allgemeinen Anschluss'), findsNothing);
  });

  testWidgets('Erschliessung: ohne Anschluss beantragen (Art + Haekchen Pflicht), zurueckziehen', (t) async {
    final a = await zeigen(t, const Size(412, 3800), ohneWohnung: true);
    await anschluss(t);
    expect(find.textContaining('kein Anschluss erfasst'), findsOneWidget);
    expect(find.text('Anschluss beantragen (Erschliessung)'), findsOneWidget);
    await t.tap(find.text('Erschliessung beantragen'));
    await t.pumpAndSettle();
    expect(find.text('RW11-2.OG'), findsOneWidget);
    // der Kostenhinweis ist der Wortlaut des Servers
    expect(find.text('Die Erschliessung neuer Standorte (Verkabelung, Access Points) wird nach Aufwand verrechnet.'), findsOneWidget);
    // leer absenden: nichts geht raus
    await t.tap(find.widgetWithText(FilledButton, 'Beantragen'));
    await t.pumpAndSettle();
    expect(find.text('Gewünschte Art des Anschlusses wählen'), findsOneWidget);
    expect(find.text('Bitte den Hinweis zu den Kosten bestätigen'), findsOneWidget);
    expect(a.anfragen.where((x) => x.methode == 'POST' && x.pfad == '/api/isp/erschliessung/me'), isEmpty);

    await t.tap(find.byType(DropdownButtonFormField<String>));
    await t.pumpAndSettle();
    await t.tap(find.text('LAN (Netzwerkkabel)').last);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Dose im Wohnzimmer');
    await t.tap(find.byType(Checkbox));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Beantragen'));
    await t.pumpAndSettle();
    final gesendet = a.anfragen.singleWhere((x) => x.methode == 'POST' && x.pfad == '/api/isp/erschliessung/me').koerper as Map;
    expect(gesendet, {'wohnung_id': 80, 'art': 'lan', 'bemerkung': 'Dose im Wohnzimmer', 'kosten_gelesen': true});
    expect(find.text('Beantragt – wartet auf die Technik'), findsOneWidget);
    expect(find.text('Gewünscht: LAN (Netzwerkkabel)'), findsOneWidget);
    // solange der Antrag laeuft, gibt es kein waehlbares Wohnung oder Raum
    expect(find.text('Erschliessung beantragen'), findsNothing);

    await t.tap(find.text('Zurückziehen'));
    await t.pumpAndSettle();
    expect(find.text('Antrag zurückziehen?'), findsOneWidget);
    await t.tap(find.text('Zurückziehen').last);
    await t.pumpAndSettle();
    // wie der Server: der Antrag bleibt als «zurückgezogen» stehen, die Wohnung ist wieder wählbar
    expect(a.erschl.antraege.single['status'], 'zurueckgezogen');
    expect(find.text('Zurückgezogen'), findsOneWidget);
    expect(find.text('Erschliessung beantragen'), findsOneWidget);
    await t.tap(find.text('Löschen'));
    await t.pumpAndSettle();
    expect(find.text('Eintrag löschen?'), findsOneWidget);
    await t.tap(find.text('Löschen').last);
    await t.pumpAndSettle();
    expect(a.erschl.antraege, isEmpty);
    expect(find.text('Zurückgezogen'), findsNothing);
  });

  testWidgets('Erschliessung: mit Anschluss (kein Wohnung oder Raum ohne Anschluss) kein Abschnitt', (t) async {
    await zeigen(t, const Size(412, 3800));
    expect(find.text('Anschluss beantragen (Erschliessung)'), findsNothing);
  });

  testWidgets('Einstellungen: Schalter für die eigene Verbindung nur, wo es eine Einwilligung braucht', (t) async {
    addTearDown(() => RosenwegPush.einwilligung.value = null);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: IspEinstellungen())));
    // Überall: der Schalter Einfach/Experte. APK-Fassung, iOS, Desktop: sonst nichts zu wählen
    expect(find.text('Ansicht'), findsOneWidget);
    expect(find.byKey(const ValueKey('modus-schalter')), findsOneWidget);
    expect(find.byType(SwitchListTile), findsOneWidget);
    expect(find.text('Meldungen'), findsNothing);
    // Play-Fassung auf Android: die Basis meldet den Stand der Einwilligung
    RosenwegPush.einwilligung.value = PushEinwilligung.nein;
    await t.pump();
    expect(find.text('Meldungen'), findsOneWidget);
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile).last).value, isFalse);
    RosenwegPush.einwilligung.value = PushEinwilligung.ja;
    await t.pump();
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile).last).value, isTrue);
  });
}
