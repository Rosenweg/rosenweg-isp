# Google Play: Datenschutzangaben (Entwurf)

Stand 23.12.2026, Version 0.9.0. **Entwurf** für das Formular «Datensicherheit» der
Play-Konsole und Stichworte für die Datenschutzerklärung. Stefan prüft und trägt ein; die
Erklärung selbst muss die Genossenschaft verantworten (hier keine Rechtsberatung).

Grundlage: der Code dieser App (`lib/`), die Abhängigkeiten von `rosenweg_basis` v0.20.1
und deren Doku (`docs/push.md`). Die Aussagen zu Kamera/NFC (nur Anmeldung), zum Speicherort der Anmeldung und zur Logdatei stammen aus der Basis-Doku und den Paketnamen, **nicht aus eigener Prüfung des Basis-Codes**. Ebenfalls **nicht geprüft:** das fertig zusammengeführte Manifest
des Play-Builds und was die Firebase-Bibliothek selbst an Google meldet – vor dem
Einreichen am gebauten AAB und an Googles Angaben zum Firebase-SDK nachprüfen.

## Kurzfassung für das Formular

| Frage | Antwort (Entwurf) |
|---|---|
| Erhebt oder teilt die App Nutzerdaten? | Ja, sie erhebt (siehe unten). Geteilt wird nichts mit Dritten zu deren eigenen Zwecken. |
| Werden die Daten bei der Übertragung verschlüsselt? | Ja (HTTPS zum Server der Genossenschaft) |
| Kann man die Löschung verlangen? | Ja – über die Technik/Verwaltung der Genossenschaft; Konto und Daten liegen bei der Genossenschaft, nicht in der App. Stefan trägt den Weg (URL oder Adresse) ein. |
| Unabhängige Sicherheitsprüfung | nein |

## Welche Daten

| Datenart (Google-Kategorie) | Was genau | Wozu | Pflicht? |
|---|---|---|---|
| Persönliche Daten: Name, E-Mail-Adresse | Rosenweg-Konto bei der Anmeldung; die App zeigt Name und Mail-Adresse | App-Funktion, Kontoverwaltung | ja |
| Persönliche Daten: Nutzer-IDs | Konto-Kennung, Wohnung/Objekt | App-Funktion | ja |
| App-Aktivität / sonstige Inhalte | Anträge (eigenes Netz, Portweiterleitung, Mailbox, VXLAN, Web-Routing, Mail-Relay) samt Freitext | App-Funktion | nur wenn man etwas beantragt |
| Geräte- oder andere IDs | FCM-Token für Meldungen (über Firebase Cloud Messaging von Google), Gerätename, MAC-Adressen der eigenen Geräte im Adressblock, öffentlicher VPN-Schlüssel | App-Funktion (Meldungen, Reservierungen, VPN) | Meldungen: ja, solange angemeldet; Rest nur bei Nutzung |
| Fotos/Kamera | Die Kamera liest nur QR-Codes (Anmeldung). Es wird kein Bild gespeichert oder gesendet. | App-Funktion | nein |

Nicht erhoben: Standort, Kontakte, Kalender, Nachrichten, Zahlungsdaten, Gesundheitsdaten,
Werbe-ID, Surf-Verlauf. Keine Werbung, keine Analyse-/Tracking-Dienste, keine
Absturzberichte an Dritte (die Logdatei bleibt auf dem Gerät).

## Wo die Daten hingehen

- **Server der Genossenschaft** (Haupt-API `rosenweg4303.ch`, Anmeldung): alle Anfragen der App.
- **Messserver für den Speedtest ins Internet** (Clouvider, Leaseweb, Online.net, Moji): nur wenn
  jemand «Ins Internet messen» tippt. Übertragen werden Zufallsdaten ohne Angaben zur Person,
  unverschlüsselt (iperf3); die Server sehen die Internetadresse des Anschlusses.
- **Google (Firebase Cloud Messaging):** nur das Zustell-Token und die Meldung «es gibt
  Neues» (Wartung/Störung) – der Inhalt wird danach vom Server der Genossenschaft geholt.
- **Eigener Meldungsweg (MQTT) der Genossenschaft:** nur wenn FCM nicht geht. Entscheid
  Stefan 23.12.2026: Die Play-Fassung fragt beim ersten Start einmal, ob dieser Weg benutzt
  werden darf; ohne Ja baut die App keine eigene Verbindung auf. Später änderbar in den
  Einstellungen unter «Meldungen» (siehe [play-richtlinien.md](play-richtlinien.md)).

## Auf dem Gerät

- Anmeldung (Token) im geschützten Speicher des Systems.
- Privater WireGuard-Schlüssel eines VPN-Kontos: entsteht auf dem Gerät, bleibt dort; der
  Bildschirm mit Schlüssel/QR-Code ist gegen Bildschirmfotos geschützt.
- Vorführmodus: erfundene Daten, nichts wird gesendet oder gespeichert.

## Stichworte für die Datenschutzerklärung

Verantwortlich: die Genossenschaft (Adresse trägt Stefan ein) · Zweck: Betrieb des
Internet-Anschlusses der Bewohner · Empfänger: nur die Technik der Genossenschaft; Google
nur als Zusteller von Meldungen (FCM) · Aufbewahrung: solange das Wohnverhältnis und das
Konto bestehen (genaue Fristen: Genossenschaft) · Rechte: Auskunft, Berichtigung, Löschung
über die Verwaltung.
