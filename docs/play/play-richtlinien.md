# Google Play: Fassung, Berechtigungen, Erklärungen

Stand 23.12.2026, Version 0.9.0. Vorlage: rosenweg-messenger-app `docs/play-richtlinien.md`
und rosenweg-basis README «Google Play», `docs/push.md`, `docs/vorfuehrung.md`.

## Was die Play-Fassung ist

- Gebaut vom gemeinsamen Workflow (`.github/workflows/app.yml`, `play: true`): beim Release
  entsteht zusätzlich `rosenweg-internet-<version>-play.aab` als Artefakt
  `rosenweg-internet-play` – ohne Rosenweg Updater (kein `REQUEST_INSTALL_PACKAGES`; der
  Workflow prüft das am AAB).
- **Kein Upload aus diesem Repo:** das Secret `PLAY_DIENSTKONTO_JSON` wird nicht
  weitergereicht. Stefan lädt das AAB von Hand in die Play-Konsole (Spur «Interner Test»).
- Signatur: Bei «Play App Signing» den Rosenweg-Schlüssel als App-Signaturschlüssel
  hochladen (rosenweg-basis README), sonst kein Wechsel APK ↔ Play ohne Deinstallieren.
- Die Play-Fassung zeigt vor der Anmeldung «Anmelden» und «Vorführung ansehen»
  (`RosenwegVorfuehrung` in `lib/main.dart`). Die APK-Fassung (Rosenweg /apps, geteilte
  Telefone, Stationen) bleibt unverändert.
- Eine App für alle (Entscheid Stefan 23.12.2026): Bewohner und Technik benutzen dieselbe
  App; was jemand darf, entscheidet der Server.

## Berechtigungen

Die ersten sechs Zeilen stehen in den Manifesten dieser App und von `rosenweg_basis` (gelesen). Die Zeilen `POST_NOTIFICATIONS` und `FOREGROUND_SERVICE…` stehen dort **nicht**; sie sind aus `docs/push.md` der Basis geschlossen (Meldungen, Dienst `ZustellungDienst` aus commons-rosenweg) und **nicht geprüft**. Ebenfalls **nicht geprüft:** das
zusammengeführte Manifest des fertigen AAB (Bibliotheken wie Firebase, WorkManager,
Meldungen bringen eigene Einträge mit) – vor dem Einreichen am Artefakt nachsehen
(`bundletool dump manifest`).

| Berechtigung | Wofür | Ohne Freigabe |
|---|---|---|
| `INTERNET` | Haupt-API, Speedtest ins Haus und ins Internet (iperf3 zu fremden Messservern, nur auf Tippen) | normale Berechtigung |
| `ACCESS_NETWORK_STATE` | Netzzustand (Basis) | normale Berechtigung |
| `CAMERA` (Laufzeit) | QR-Code bei der Anmeldung lesen | gefragt erst beim Tippen; Anmeldung geht auch ohne |
| `NFC` | Anmeldung mit der Rosenweg-Karte (Basis) | normale Berechtigung |
| `RECEIVE_BOOT_COMPLETED` | Abfrage im Hintergrund und Zustellweg nach Neustart | normale Berechtigung |
| `ch.rosenweg4303.permission.ANLAGE` | Anmeldung über Rosenweg Gerät auf geteilten Telefonen (Signatur-Recht) | auf fremden Geräten wirkungslos |
| `POST_NOTIFICATIONS` (Laufzeit, ab Android 13) | Meldung bei Wartung/Störung im Haus | keine Meldungen, die Übersicht zeigt sie trotzdem |
| `FOREGROUND_SERVICE` + `FOREGROUND_SERVICE_SPECIAL_USE` | Dienst `ZustellungDienst` der Basis: eigene Verbindung, wenn FCM nicht geht | siehe unten |

Nicht verwendet: Standort, Kontakte, SMS, Anrufliste, Speicherzugriff, genaue Wecker,
Vollbild-Intent, `REQUEST_INSTALL_PACKAGES` (Play-Fassung), `QUERY_ALL_PACKAGES`,
`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`. Kein VPN-Dienst: die App verwaltet nur VPN-Konten,
den Tunnel baut die WireGuard-App.

## Vordergrund-Dienst `specialUse` (Play-Konsole «Foreground service types»)

Text für die Konsole (englisch), angelehnt an den Messenger:

> The app shows the state of the user's internet connection in a residential community.
> Notices about maintenance or outages are normally delivered through Firebase Cloud
> Messaging. Only when FCM cannot deliver – no Google Play services, no FCM token, or the
> building has no internet access during an outage while the community's own MQTT broker
> is still reachable – and only after the user has agreed, the app keeps one connection to
> that broker in a foreground service, so that outage notices still arrive. The service
> shows a permanent notification, stops automatically when FCM works again, and never
> runs while the user is signed out.

## Frage zum eigenen Meldungsweg (MQTT)

Entscheid Stefan 23.12.2026: In der Play-Fassung fragt die App beim ersten Start **einmal**,
ob der eigene Meldungsweg benutzt werden darf; bei Ja läuft er nur, wenn FCM/Internet
ausfällt.

Gebaut in `rosenweg_basis` v0.21.0 (diese App bezieht sie ab 0.10.0): In der Play-Fassung
auf Android baut die App **ohne Ja keine eigene Verbindung** auf. Die Frage «Meldungen auch
ohne Google?» erscheint einmal nach der Anmeldung; die Antwort lässt sich später in den
Einstellungen der App unter «Meldungen» ändern. In der APK-Fassung (Katalog) bleibt der
Wechsel wie bisher automatisch, dort gibt es weder Frage noch Schalter.

Nicht geprüft: Auf einem Gerät ist das noch nicht ausprobiert (nur die CI der Basis und dieser
App). Punkt für die Prüfliste: Play-Fassung installieren, anmelden, Frage beantworten, in den
Einstellungen umschalten.

## Bildschirmschutz

Der Bildschirm mit VPN-Schlüssel und QR-Code bleibt gegen Bildschirmfotos und die
Übersicht der letzten Apps geschützt (`SchirmSchutz`, Android `FLAG_SECURE`) – auch in der
Play-Fassung. Bildschirmfotos für den Store entstehen deshalb aus den Vorführdaten im Test.
