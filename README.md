<p align="center"><img src="assets/logo/rosenweg-internet-512.png" width="96" alt="Logo"></p>
<h1 align="center">Rosenweg ISP</h1>
<p align="center">Anschluss, Störungen im Haus, WLAN, VPN, Speedtest und Mailboxen im Rosenweg-Netz.</p>
<p align="center"><a href="docs/anleitung.md">Anleitung</a> · <a href="https://www.rosenweg4303.ch/apps">Herunterladen</a></p>

Angelegt mit `werkzeug/neue-app.sh` aus der App-Vorlage von
[rosenweg-basis](https://github.com/Rosenweg/rosenweg-basis). Anmeldung, API,
Gerüst, Updater und Logo kommen aus der Basis; hier steht nur, was diese App
eigen macht.

## Läuft auf

| Plattform | Datei | Grenzen |
|---|---|---|
| Linux (Debian 13, Stationen und eigene Rechner) | `rosenweg-internet_<version>_amd64.deb` | Stationen bekommen das Paket vom PXE-Server (os-stationen), dort ist der Updater aus |
| Android 8 und neuer | `rosenweg-internet-<version>.apk` (Rosenweg-Schlüssel) | auf geteilten Telefonen meldet Rosenweg Gerät an und ab |
| Windows 10/11 | `Rosenweg-Internet-<version>-Setup.exe` | unsigniert, solange kein Code-Signing-Zertifikat da ist (SmartScreen fragt einmal) |
| macOS 11 und neuer | `Rosenweg-Internet-<version>.dmg` | ohne Apple Developer ID ad hoc signiert (Gatekeeper fragt beim ersten Start) |
| iOS/iPadOS | – | baut in CI ohne Signatur, verteilt wird erst mit dem Apple Developer Program |

Herunterladen: [www.rosenweg4303.ch/apps](https://www.rosenweg4303.ch/apps).

## Was die App kann

Für Bewohner mit einer Wohnung im Rosenweg (ab dem Einzug), immer rot. Die Listen in
den Bereichen der Bewohner sind „nur meine“ (`?nur=meine`), auch für Technik und
Präsident. Technik und Präsident sehen zusätzlich den Bereich „Technik“
(`lib/seiten/technik.dart`: Anträge bewilligen oder ablehnen, Anschlüsse, eigene Netze,
VPN-Konten, Mail, Access Points, NOC, Berichte); was jemand darf, entscheidet allein der
Server. Der Bereich beginnt mit „Aufgaben“ (alle offenen Anträge, direkt entscheidbar) und
ordnet die Seiten in fünf Gruppen – am Desktop als Seitenleiste über die ganze Fensterbreite,
am Handy als Menü (`lib/seiten/technik_navi.dart`, `technik_aufgaben.dart`). Beschrieben in der [Anleitung](docs/anleitung.md#für-die-technik).

Reiter seit 0.39.0 (Welle C1): Start · Anschluss · WLAN · VPN & Mail · Mehr (· Technik). «Start» hat die Knöpfe «Was möchten Sie tun?»; «Mehr» öffnet eigenes Netz, Portweiterleitung, IPv6, Webadresse, Mail-Domain und VXLAN je als eigene Seite. Schalter Einfach/Experte (`lib/modus.dart`): Vorgabe Einfach, Experte zeigt die Fachwörter.

Geführte Wege seit 0.40.0 (Welle C2): «Gerät anschliessen» (`lib/seiten/weg_geraet.dart`, Liste der Geräte an der eigenen Dose aus `GET /api/isp/subscribers/me/:id/gesehen`, Rückfall MAC von Hand), «Eigenes Netz» mit drei Fragen (`lib/seiten/weg_netz.dart`, Vorgaben 1:1 aus dem vollen Formular), VPN mit einem Knopf, Portweiterleitung auf einer Seite. Experte bekommt überall die vollen Formulare.

Anrede seit 0.41.0: Die App spricht Nutzer per «Sie» an (Entscheid Stefan 26.12.2026, gilt für alle Rosenweg-Apps). Neue Texte in der Sie-Form schreiben. Beschriftungen in der Ich-Form («Meine Geräte») bleiben. Die Attrappe bildet Antworten des Servers nach und duzt, solange der Server es tut.

| Reiter | Inhalt | API |
|---|---|---|
| Start, Anschluss | Start: Lage im eigenen Haus (Wartungen, Störungen), Störung melden, Speedtest. Anschluss: Karte mit dem Namen der Erschliessung (Meine Geräte (feste Adressen): Gerät eintragen/entfernen; Gast-WLAN über den eigenen WLAN-Sender (VLAN 8, getaggt); Geräte-MAC), Störung melden, Speedtest | `GET /api/isp/stoerungen/meine`, `/api/isp/status-summary`, `/api/isp/subscribers/me`, `PUT …/me/:id/mac`, `POST`/`DELETE …/me/:id/reservierungen`, `PUT …/me/:id/gastnetz` |
| Anschluss | Netze an dieser Dose: eigene Netze getaggt zuschalten; Experte auch ungetaggt, mit Probe von 5 Minuten (`lib/seiten/dose_netze.dart`). Geräte ohne feste Adresse eintragen und entfernen. Fehlt der Weg am Server (404), erscheint nichts | `GET`/`PUT /api/isp/subscribers/me/:id/dose-netze`, `POST …/bestaetigen`, `…/zurueck`; `GET`/`POST`/`DELETE …/me/:id/geraete`; Technik dieselben Wege ohne `me/`, dazu `POST …/dose-netze/aufgeben` |
| WLAN | Haus-WLAN: Passwort erst nach „Zeigen“, QR nur zum Scannen, nichts zum Teilen. Gast-WLAN: QR gross und teilbar | `GET /api/wifi` |
| Mehr | Eigene Netze: ansehen, beantragen, offene Anträge ändern oder zurückziehen, laufende löschen (als Mitnutzer nur sich selbst herausnehmen); WLAN-Passwort des eigenen Netzes zeigen und ändern | `GET`/`POST /api/isp/vlan-requests`, `PUT`/`DELETE …/:id`, `PUT …/:id/wlan-passwort` |
| Mehr | Von aussen erreichbar (Portweiterleitung): ansehen, beantragen (Vorgabe nur für Nachbarn im Rosenweg mit Häuserwahl; „auch aus dem Internet“ als eigener Schalter mit Warnung), löschen; die Technik bewilligt | `GET`/`POST /api/isp/portfreigaben/me`, `DELETE …/me/:id` |
| Mehr | IPv6 für den eigenen Router (/60, 16 Netze): ansehen (Präfix, Netze, Einrichtung), beantragen, offenen Antrag zurückziehen; die Technik bewilligt | `GET`/`POST /api/isp/ipv6-client/me`, `DELETE …/me/:id` |
| Mehr | Netz-Gruppe (VRF) je Netz; Netze verbinden (VXLAN): anlegen, ändern, Netze zuordnen, einladen/annehmen/austreten, Besitz übergeben, Zustimmungen, Änderungsanträge; Eigene Webadresse (Reverse-Proxy) und Webadresse weiterleiten (Umleitung), DNS prüfen | `/api/isp/usernetz-vrfs`, `/api/isp/vxlans…`, `/api/isp/reverse-proxy`, `/api/isp/redirects`, `/api/isp/dns-info` |
| VPN & Mail | VPN-Konten (WireGuard, je Gerät eines); der Schlüssel entsteht auf dem Gerät, QR und Datei zum Import in die WireGuard-App | `/api/isp/vpn-accounts?nur=meine`, `…/options`, `POST` mit `public_key` |
| VPN & Mail | Meine Mailboxen: ansehen, beantragen (gewöhnliche Adresse sofort, Funktionsadressen und ab der vierten nach Prüfung durch die Technik), Anfangspasswort einmal, neues Passwort, offenen Antrag zurückziehen; Link zur Spam-Quarantäne; Eigene Mail-Domain (Mail-Relay, MX prüfen) | `/api/isp/mailbox-requests?nur=meine`, `/api/isp/mail-relays` |

Auf geteilten Telefonen gelten dieselben Bereiche und Rechte wie am eigenen Gerät; nur „Abmelden“ fehlt (das macht Rosenweg Gerät).

### Sprache (Wortliste)

Alle Texte folgen der Wortliste in [`lib/texte.dart`](lib/texte.dart) (`Tun`, `Stand`, `Wort`,
`mitFach`, `Erklaerung`, `zeigeFehler`). Sie gilt für jede Seite, Bewohner wie Technik, und auch
für diese Dokumentation:

1. Alltagswort zuerst, Fachwort in Klammern dahinter: „Netze verbinden (VXLAN)“ – nie nur das Fachwort.
2. Ein Wort je Handlung: Beantragen, Zurückziehen, Bewilligen/Ablehnen, Löschen, Sperren/Entsperren, Entziehen – nie Genehmigen, Freigeben (für Anträge), Entfernen, Lösen.
3. Zustände deutsch und überall gleich: „Wartet auf die Technik“, „Bewilligt – wird eingerichtet“, „Läuft“, „Abgelehnt“ – nie `pending`/`approved`/`deployed`.
4. Dinge heissen überall gleich: Wohnung (nicht Objekt, Einheit), Anschluss mit dem Namen der Erschliessung (nie „Mein Anschluss“), eigenes Netz (nicht Usernetz, Netzwerk-Antrag), Rosenweg-Netz; Anschluss ≠ eigenes Netz.
5. Erklärungen sind ruhig (grau, „i“); Rot und Gelb nur, wenn wirklich etwas nicht stimmt.
6. Fehler: ein Satz, was passiert ist und was man tun kann; der rohe Text des Servers steht unter „Einzelheiten“.

### Störung melden

Der Knopf öffnet Rosenweg Reparatur (`https://pwa.rosenweg4303.ch/reparatur/?kategorie=netzwerk&text=…`,
auf Android/iOS die App, sonst die Web-Seite) mit Anschluss, Zustand und der letzten Messung im
Text. Läuft im Haus gerade eine Wartung, fragt die App vorher, ob wirklich gemeldet werden soll.

### VPN-Schlüssel

`lib/wireguard.dart` erzeugt das Schlüsselpaar (X25519, RFC 7748, getestet gegen die Vektoren
des RFC). An die API geht nur `public_key`. Die Antwort enthält die Vorlage mit
`%PRIVATKEY%`; die App setzt den eigenen Schlüssel ein und legt die fertige Konfiguration im
Schlüsselbund des Geräts ab (`lib/dienste.dart`). Auf Android sind Bildschirmfotos und
die App-Vorschau gesperrt, solange QR oder Passwort zu sehen sind (`MainActivity.kt`,
`FLAG_SECURE`). VPN-Konten, die auf einem anderen Gerät angelegt wurden, zeigen hier keinen
Schlüssel.

### Speedtest

**Bis ins Haus:** LibreSpeed-Server (CT 146, Website-Repo `speedtest-lxc/`), Adresse beim Bauen mit
`--dart-define=RW_SPEEDTEST=https://…/backend/` (Vorgabe `https://speedtest.rosenweg4303.ch/backend/`).

**Ins Internet:** iperf3 zu fünf Orten nacheinander (`messOrte` in `lib/internet_messung.dart`, dieselbe
Liste wie im Messdienst des Servers), 5 s je Richtung, 4 Ströme, IPv6 vor IPv4. Besetzt: nächster
Port, dann das zweite Ziel, danach «gerade besetzt»; nie eine falsche 0.

- Installierte App: eigener kleiner iperf3-Client in Dart (`lib/iperf3.dart`, nur TCP), in einem
  eigenen Isolate. Im Mobilfunk Rückfrage und höchstens 60 MB je Richtung.
- Browser: `GET`/`POST /api/isp/internet-messung`, `DELETE …/:lauf` – der Server misst vom Rosenweg aus.

WLAN oder Kabel steht nur dabei, wenn es bekannt ist (`lib/verbindung.dart`).

Den Client gegen ein echtes iperf3 prüfen: `RW_IPERF3=/usr/bin/iperf3 flutter test test/iperf3_test.dart`;
einmal ins Internet: `RW_IPERF_NETZ=Frankfurt` (oder `alle`), sparsam benutzen.

## Web-Version

Dieselbe App läuft seit 0.35.0 auch im Browser (Flutter-Web, `web/`): `https://isp.rosenweg4303.ch/app/isp/`,
vorerst **parallel** zu den bisherigen Seiten (`isp*.html`), die unverändert der Rückweg bleiben
(Entscheid Stefan 24.12.2026; umgeschaltet wird erst nach seiner Prüfung). Weg und Anmeldung wie bei
allen Rosenweg-Apps: `rosenweg-basis` `docs/web.md` – keine eigene Anmeldung, es gilt die Sitzung der
Website; ausgerollt wird von Hand mit `scripts/rw-web-ausrollen.sh --app isp` (Website-Repo).

Was im Browser anders ist:

| Thema | Im Browser |
|---|---|
| Ohne Anmeldung | Lage der Dienste und bekannte Wartungen (öffentliche Routen `status-summary`, `maintenance/public`), «Anmelden», «Vorführung ansehen» |
| VPN-Schlüssel | entsteht im Browser, wird **nirgends gespeichert** (`EinmalVpnSpeicher`): QR-Code und Datei gibt es genau einmal gleich nach dem Anlegen, beim Verlassen fragt die Seite nach. Schlüssel vom Server (Rückfall) bleibt abrufbar wie bisher |
| Bildschirmfotos | kein Schutz möglich (kann keine Web-Seite); WLAN-Passwörter bleiben hinter «Zeigen» |
| Meldungen | kein Push, keine Abfrage im Hintergrund; bei offener Seite lädt «Start» jede Minute neu |
| Speedtest ins Internet | misst der Server vom Rosenweg aus, nicht dieses Gerät |
| Speedtest ins Haus | anderer Hostname: die App fragt mit `cors=true`, LibreSpeed erlaubt dann das Lesen (`Access-Control-Allow-Origin`); keine Änderung am Server nötig |
| Interne Adressen | Links auf interne Adressen (Proxmox, UniFi) gehen nur im Haus oder per VPN; steht dabei |
| Vorführung | auf der Seite ohne Anmeldung, mit Wahl der Person (Bewohnerin, Technik, Präsident, ohne Wohnung); nur erfundene Daten |

Lokal ansehen (Vorführdaten, ohne Server): `flutter run -d chrome --dart-define=RW_ATTRAPPE=1`.
Bauen wie die CI: `flutter build web --release --base-href /app/isp/`.

## Bedienung

Siehe [docs/anleitung.md](docs/anleitung.md).

## Entwickeln

```sh
# rosenweg-basis daneben auschecken, dann lokal gegen sie bauen:
printf 'dependency_overrides:\n  rosenweg_basis:\n    path: ../rosenweg-basis\n' > pubspec_overrides.yaml
flutter pub get
flutter run -d macos                       # oder linux, windows, ein Handy
flutter run -d macos --dart-define=RW_ATTRAPPE=1   # ohne Server, mit Vorführdaten (lib/attrappe.dart)
flutter analyze && flutter test
RW_FOTO=$HOME/Downloads flutter test test/bildschirmfoto_test.dart   # Bildschirmfotos
```

Vor dem Commit `pubspec_overrides.yaml` entfernen und `flutter pub get` laufen lassen –
`pubspec.lock` darf nicht auf `../rosenweg-basis` zeigen (die CI bricht sonst ab).

| Ordner | Inhalt |
|---|---|
| `lib/app.dart` | `RosenwegApp`: Kennung `ch.rosenweg4303.internet`, Name, Logo |
| `lib/seiten/` | die Seiten der App (`RosenwegGeruest`: Handy unten, Desktop links) |
| `lib/daten.dart` | Datenklassen und `InternetApi` (nur „meine“) |
| `lib/wireguard.dart` | Schlüsselpaar auf dem Gerät (X25519), Konfiguration |
| `lib/speedtest.dart`, `lib/stoerung.dart` | Messung ins Haus (LibreSpeed), Link zu Rosenweg Reparatur |
| `lib/internet_messung.dart`, `lib/iperf3.dart`, `lib/verbindung.dart` | Messung ins Internet (App: iperf3, Browser: Server), WLAN oder Kabel |
| `lib/attrappe.dart` | Vorführdaten statt der API (Tests, Bildschirmfotos, «Vorführung ansehen» in der Fassung aus Google Play) |
| `docs/play/` | Google Play: Store-Eintrag, Datenschutzangaben, Berechtigungen (Entwürfe; die Konsole bedient Stefan, aus dem Repo wird nichts hochgeladen) |
| `assets/logo/` | Logo aus dem Baukasten der Basis: `sh assets/logo/erzeugen.sh ../rosenweg-basis` |
| `linux/paket/` | Debian-Paket (`bauen.sh`, im Bau-Container `im-container.sh`), `paket.conf` = Vorlage für os-stationen |
| `macos/installer/` | DMG (`bauen.sh`) |
| `windows/installer/` | Inno-Setup-Installer |
| `.github/workflows/` | `app.yml` (Bau, Release) und `apps.yml` (an /apps) – die Arbeit macht rosenweg-basis |

## Veröffentlichen

1. Version in `pubspec.yaml` erhöhen (`version: x.y.z+n`, Baunummer immer mit).
2. Pull Request, CI grün (Linux und Android), Merge auf main.
3. Die CI baut alle fünf Plattformen, legt das Release `vx.y.z` an und schickt
   APK, `.deb`, DMG und Installer an `/apps`. Ohne neue Version passiert nach dem
   Merge nur die CI.
4. Stationen: `linux/paket/paket.conf` in os-stationen (`pakete/rosenweg-internet/`)
   mit Version und Prüfsumme nachführen.

## Lizenz

GPL-3.0-or-later, siehe [LICENSE](LICENSE). Logo-Zeichen: siehe rosenweg-basis
`werkzeug/logo/zeichen/LIZENZEN.md`.
