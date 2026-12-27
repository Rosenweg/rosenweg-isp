# Google Play: Store-Eintrag (Entwurf)

Stand 23.12.2026. Entwurf zum Einfügen in die Play-Konsole; die Konsole bedient Stefan
(Organisationskonto der Genossenschaft). Aus diesem Repo wird nichts hochgeladen.

Entscheide Stefan 23.12.2026: Spur zuerst «Interner Test», später öffentlich gelistet,
eine App für alle (Bewohner und Technik), Prüfzugang = Prüfkonto mit erfundenen Daten
**und** Vorführmodus in der App.

## Angaben

| Feld | Wert |
|---|---|
| App-Name (höchstens 30 Zeichen) | Rosenweg ISP |
| Paketname | `ch.rosenweg4303.internet` |
| Standardsprache | Deutsch (Schweiz) – de-CH |
| Art | App |
| Kategorie | Tools |
| Kostenlos / kostenpflichtig | kostenlos |
| Werbung | keine |
| In-App-Käufe | keine |
| Zielgruppe (Alter) | ab 18 Jahren (nicht für Kinder gemacht) |
| Kontakt-E-Mail, Webseite | trägt Stefan ein (Adresse der Genossenschaft) |
| Datenschutzerklärung (URL) | trägt Stefan ein – Text-Entwurf: [datenschutz-angaben.md](datenschutz-angaben.md) |

## Kurzbeschreibung (höchstens 80 Zeichen)

> Ihr Anschluss im Rosenweg-Netz: Störungen, WLAN, VPN, eigene Netze und Mail.

## Vollständige Beschreibung (höchstens 4000 Zeichen)

> Rosenweg ISP ist die App der Wohnsiedlung Rosenweg für den Internet-Anschluss der
> Bewohnerinnen und Bewohner. Sie zeigt, wie es Ihrem Anschluss geht, und Sie erledigen
> hier, wofür Sie sonst die Webseite öffnen müssten.
>
> Übersicht
> • Zustand Ihres Anschlusses und geplante Wartungen oder Störungen in Ihrem Haus
> • Meldung auf das Telefon, wenn die Technik eine Wartung oder Störung einträgt
> • Speedtest ins Haus und ins Internet
>
> WLAN
> • Haus-WLAN und Gast-WLAN mit QR-Code zum Verbinden
> • Gastnetz an Ihrer Dose ein- und ausschalten
>
> Netz
> • Adressblock Ihrer Wohnung: welche Adressen belegt sind, Geräte fest reservieren
> • Portweiterleitungen beantragen, standardmässig nur aus dem Rosenweg-Netz erreichbar
> • Eigene Netze: ansehen, ändern, beantragen; Mitnutzer und WLAN-Passwort
> • IPv6-Präfix für den eigenen Router
> • Für Fortgeschrittene: VXLAN, Web-Routing (Reverse-Proxy, Umleitungen)
>
> VPN
> • WireGuard-VPN-Konten für unterwegs; der private Schlüssel entsteht auf Ihrem Gerät
>   und verlässt es nicht
>
> Mail
> • Mailbox beantragen, Passwort neu setzen, Spam-Quarantäne öffnen
> • Mail-Relay für eine eigene Domain
>
> Für wen?
> Die App ist für Personen, die im Rosenweg wohnen und ein Rosenweg-Konto haben. Ohne Konto
> können Sie unter «Vorführung ansehen» die ganze App mit erfundenen Beispieldaten ansehen;
> dabei wird nichts gesendet.
>
> Die App ist quelloffen (GPL-3.0): https://github.com/Rosenweg/rosenweg-isp

## Hinweise für die Prüfung («App-Zugriff» in der Konsole)

Die App verlangt eine Anmeldung. Zwei Wege für die Prüferinnen und Prüfer:

1. **Vorführmodus (ohne Konto):** Auf der Startseite «Vorführung ansehen» tippen. Alle
   Bereiche sind mit erfundenen Daten gefüllt, nichts wird an einen Server gesendet.
2. **Prüfkonto:** Benutzername und Passwort eines Kontos mit erfundenen Daten – legt die
   Technik in der Anmeldung (authentik) an und trägt Stefan in der Konsole ein. **Die
   Zugangsdaten gehören nicht in dieses Repo.**

Text für die Konsole (englisch):

> The app requires an account of the Rosenweg residential community. To review it without
> an account, tap "Vorführung ansehen" (view demo) on the start screen: the whole app runs
> with made-up sample data and sends nothing. A test account with made-up data is provided
> in the credentials fields.

## Bilder

| Was | Vorgabe von Google | Stand |
|---|---|---|
| App-Symbol 512 × 512 px, PNG | Pflicht | vorhanden: `assets/logo/rosenweg-internet-512.png` |
| Vorstellungsgrafik 1024 × 500 px | Pflicht | **fehlt** – noch zu gestalten |
| Bildschirmfotos Telefon, mindestens 2 (Seitenverhältnis 16:9 oder 9:16) | Pflicht | werden mit `RW_FOTO=<Ordner> flutter test test/bildschirmfoto_test.dart` aus den Vorführdaten erzeugt (412 × 860 dp, doppelte Auflösung) und nach `docs/play/bilder/` gelegt – **noch nicht erzeugt** |
| Bildschirmfotos Tablet 7" / 10" | freiwillig | offen |

Die Vorgaben (Grössen, Zeichenzahlen) vor dem Einreichen in der Konsole nochmals lesen –
Google ändert sie. Hier nicht gegen die aktuelle Konsole geprüft.
