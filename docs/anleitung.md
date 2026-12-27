# Rosenweg ISP – Anleitung

Mit dieser App verwalten Sie den Anschluss Ihrer Wohnung und alles rund ums Rosenweg-Netz:
Störungen im Haus, WLAN, eigene Netze, VPN, Geschwindigkeit messen und Mailboxen.

Die Anleitung hat drei Teile:

- [Für Bewohner](#für-bewohner)
- [Im Browser (Web)](#im-browser-web)
- [Für die Technik](#für-die-technik)

## So redet die App

Die App benutzt überall dieselben Wörter.

| Wort | Das heisst |
|---|---|
| **Beantragen** | Sie stellen einen Antrag. |
| **Zurückziehen** | Sie nehmen Ihren Antrag zurück, solange er noch offen ist. |
| **Bewilligen / Ablehnen** | Die Technik entscheidet über Ihren Antrag. |
| **Löschen** | Etwas gibt es danach nicht mehr. |
| **Sperren / Entsperren** | Ein Zugang bleibt bestehen, geht aber nicht mehr – oder wieder. |
| **Entziehen** | Die Technik nimmt etwas Bewilligtes wieder weg. |

Ein Antrag hat immer einen dieser Zustände:

| Zustand | Das heisst |
|---|---|
| **Wartet auf die Technik** | Ihr Antrag ist da. Die Technik hat noch nicht entschieden. |
| **Bewilligt – wird eingerichtet** | Die Technik hat Ja gesagt. Es läuft aber noch nicht. |
| **Läuft** | Alles ist eingerichtet. Sie können es benutzen. |
| **Abgelehnt** | Die Technik hat Nein gesagt. Der Grund steht dabei. |

Zuerst steht immer das Alltagswort. Das Fachwort steht in Klammern dahinter, zum Beispiel
«Netze verbinden (VXLAN)». Ein kleines «i» erklärt das Wort in einem Satz.

Zwei Dinge sind nicht dasselbe:

- **Anschluss:** die Netzwerkdose Ihrer Wohnung.
- **Eigenes Netz:** ein Netz nur für Ihre Geräte. Das beantragen Sie.

Geht etwas nicht, sagt die App in einem Satz, was passiert ist und was Sie tun können. Unter
«Einzelheiten» steht der genaue Text. Den können Sie kopieren und der Technik schicken.

---

# Für Bewohner

## Installieren

Laden Sie auf [www.rosenweg4303.ch/apps](https://www.rosenweg4303.ch/apps) die Datei für Ihr Gerät.
An den Rosenweg-Stationen ist die App schon da (Startmenü, Bereich «Rosenweg»).
Sie können die App auch ohne Installieren im Browser benutzen, siehe [Im Browser (Web)](#im-browser-web).

## Anmelden

Tippen Sie beim ersten Start auf «Mit Rosenweg-Konto anmelden». Halten Sie dann die Rosenweg-Karte an den
Leser oder bestätigen Sie den QR-Code mit dem Handy. An den Stationen geht es ohne Eingabe
(Domänenanmeldung). Auf den geteilten Telefonen meldet Sie die Karte am Telefon an. In der App
gibt es dort kein «Abmelden».

## Wer was sieht

Die App ist für Bewohner: für alle, die in einer Wohnung im Rosenweg wohnen, ab dem Einzug.
Eigentümer einer vermieteten Wohnung und Verwalter sehen kein Haus-WLAN, keinen Anschluss und
kein VPN.

Die Reiter Start, Anschluss, WLAN, VPN & Mail und Mehr zeigen nur, was zu Ihnen gehört. Das gilt auch für
Technik und Präsident. Sie haben dazu den Bereich «Technik», siehe
[Für die Technik](#für-die-technik).

## Die fünf Reiter

Unten am Handy, links am Computer:

- **Start** – Lage im Haus, «Was möchten Sie tun?», Störung melden, Geschwindigkeit messen.
- **Anschluss** – die Netzwerkdose Ihrer Wohnung mit Ihren Geräten.
- **WLAN** – Haus-WLAN, Gast-WLAN, WLAN Ihrer eigenen Netze.
- **VPN & Mail** – VPN-Konten und Mailboxen auf einer Seite.
- **Mehr** – eigenes Netz, von aussen erreichbar, IPv6 für den eigenen Router, eigene Webadresse,
  eigene Mail-Domain, Netze verbinden. Das braucht nur, wer eigene Netze, Server oder Router
  betreibt. Jeder Eintrag zeigt, wie viel es dort schon gibt und ob etwas auf die Technik wartet.

### Einfach oder Experte

Die App zeigt zuerst die einfache Ansicht: Alltagswörter, keine Fachwörter, und geführte Wege mit
wenigen Fragen. Mit dem Schalter **«Experten-Ansicht»** (oben im Reiter «Mehr» und in den
Einstellungen) stehen die Fachwörter dahinter, zum Beispiel «Netze verbinden (VXLAN)», und die
Formulare zeigen gleich alle Felder. Es fehlt in keiner der beiden Ansichten etwas: in der
einfachen Ansicht führt ein Knopf («Weitere Angaben», «Alle Felder zeigen») zu den übrigen Feldern.
Die Wahl gilt für dieses Gerät. Auf einem geteilten Telefon beginnt die nächste Person wieder mit
der einfachen Ansicht. Diese Anleitung nennt die Fachwörter in Klammern.

## Start

**Was möchten Sie tun?** Sechs Knöpfe für die häufigen Anliegen: Gerät anschliessen,
WLAN-Passwort zeigen, von unterwegs ins Heimnetz, Mailadresse, Gerät von aussen erreichbar
machen, eigenes WLAN oder eigenes Netz. Jeder führt an die richtige Stelle.

- **Gerät anschliessen.** Die App zeigt die Geräte, die gerade am Kabel an Ihrer Netzwerkdose
  hängen. Tippen Sie Ihr Gerät an, geben Sie ihm einen Namen, fertig. Steht es nicht in der Liste (Gerät im
  WLAN, hinter einem eigenen Router, oder die Liste ist gerade nicht zu haben), tragen Sie die
  MAC-Adresse von Hand ein. Die Liste zeigt nur Ihre eigene Dose.
- **Von unterwegs ins Heimnetz.** Name des Geräts, ein Knopf, dann QR-Code und Datei für die
  WireGuard-App. Der Schlüssel entsteht auf Ihrem Gerät. Die zwei anderen Wege (eigener Schlüssel,
  Schlüssel vom Server) gibt es in der Experten-Ansicht.
- **Gerät von aussen erreichbar machen.** Gerät, Port, Name. Die Vorgabe ist «nur für Nachbarn im
  Rosenweg», aus allen Häusern; «Auch aus dem Internet» ist ein eigener Schalter mit Warnung.
  Ist noch kein Gerät eingetragen, führt ein Knopf zuerst dorthin.
- **Eigenes WLAN oder eigenes Netz.** Drei Fragen: für welche Wohnung, wozu, wie viele Geräte.
  Die App wählt daraus die Grösse (bis 6, 14, 30 oder 254 Geräte; ohne Zahl wählt die Technik) und
  nimmt sonst die Vorgaben des vollen Formulars: fertiges Netz, für sich allein, mit Internet,
  eigenes WLAN-Passwort nur auf Wunsch. Vor dem Absenden sehen Sie alles zusammengefasst.
- **Mailadresse.** Eine gewöhnliche Adresse wird sofort eingerichtet; Funktionsadressen und die
  vierte Mailbox prüft zuerst die Technik.

**Lage.** Hier stehen Wartungen und Störungen, die Ihr Haus betreffen. Schauen Sie zuerst hier nach,
wenn etwas nicht geht. Legt die Technik eine Wartung oder Störung an, bekommen Sie eine Meldung
(«Geplant: …», «Läuft jetzt: …»). Auf Android kommt sie sofort, spätestens nach 15 Minuten, auch
wenn die App zu ist. Ist die Wartung vorbei, verschwindet die Meldung. Ausfälle von Geräten, die
das System selbst erkennt, stehen nur in der Liste.

**Störung melden.** Der Knopf öffnet Rosenweg Reparatur mit der Kategorie «Netzwerk». Ihr
Anschluss und die letzte Messung stehen schon im Text. Sie schreiben nur dazu, was nicht geht.
Läuft gerade eine Wartung, fragt die App vorher nach.

**Geschwindigkeit im Haus.** «Messen» misst bis zum Server im Rosenweg (Ping, Download, Upload). Im
WLAN bremst oft die Funkstrecke, nicht der Anschluss. Messen Sie zum Vergleich auch am Kabel. Die
App schreibt dazu, ob dieses Gerät im WLAN oder am Kabel war. Steht nichts dabei, ist es nicht
bekannt: Die meisten Browser verraten es nicht.

**Geschwindigkeit ins Internet.** «Ins Internet messen» misst nacheinander zu Servern in Frankfurt,
Amsterdam, London, Paris und an der USA Ostküste. Das dauert etwa eine Minute, die Tabelle füllt
sich laufend, und Sie können jederzeit abbrechen.

- **In der installierten App** wird von Ihrem Gerät aus gemessen. Im Mobilfunk fragt die App vorher
  nach und überträgt höchstens etwa 600 MB. Bei schneller Leitung sind es sonst mehrere GB.
- **Im Browser** misst unser Server vom Rosenweg aus (höchstens 1 Gbit/s), nicht Ihr Gerät. Alle
  sehen dieselbe Messung; nach einem Ergebnis ist die nächste nach 10 Minuten möglich. Für alle
  zusammen gibt es höchstens 20 Messungen in 24 Stunden.
- **«gerade besetzt»** heisst: Die Server an diesem Ort messen gerade für andere. Versuchen Sie es
  später nochmals.
- Unter dem Ort steht, ob über IPv6 oder IPv4 gemessen wurde.

## Anschluss

Das ist die Netzwerkdose Ihrer Wohnung. Der Anschluss trägt den Namen Ihrer
Erschliessung, zum Beispiel «Anschluss RW9-3.OG». Sie sehen Zustand, Geschwindigkeit und
Anschlusspunkt.

- **Meine Geräte (feste Adressen).** Ihre Wohnung hat einen Block fester Adressen im
  Rosenweg-Netz. Mit «Gerät eintragen» geben Sie einem Gerät eine freie Adresse daraus. Sie tragen
  einen Namen und die MAC-Adresse des Geräts ein. Das Gerät bekommt dann immer diese Adresse und
  darf an Ihrer Dose ins Netz. Es muss zu Ihrer Wohnung gehören: am Kabel an Ihrer Dose oder
  im WLAN Ihres Hauses. Benutzt ein Gerät eine Adresse schon, können Sie genau dieses Gerät
  dafür eintragen.
  «Gerät entfernen» nimmt dem Gerät die Adresse wieder weg. Hängt noch etwas daran (ein Gerät, das von
  aussen erreichbar ist, oder IPv6 für Ihren Router), sagt Ihnen die App, was zuerst weg muss.
  Die erste Adresse im Block gibt die Technik vor. Das «i» neben einem eingetragenen Gerät zeigt
  Maske, Gateway und DNS. Die brauchen Sie nur, wenn Sie ein Gerät von Hand einrichten.
- **Netze an dieser Dose.** Erscheint, sobald eines Ihrer eigenen Netze läuft. Mit dem Schalter
  kommt das Netz zusätzlich an Ihre Netzwerkdose, für einen eigenen Router oder WLAN-Sender, der
  mehrere Netze kennt. Geräte direkt an der Dose bleiben, wo sie sind. In der Ansicht «Experte»
  wählen Sie auch, welches Netz ohne Kennzeichnung (ungetaggt) anliegt. Ein solcher Wechsel gilt
  zuerst 5 Minuten zur Probe: Ohne «Wechsel behalten» stellen wir die Dose von selbst zurück.
- **Geräte ohne feste Adresse.** Für Geräte, die an die Dose dürfen, aber keine Adresse im Hausnetz
  brauchen. Achtung: Sobald das erste Gerät eingetragen ist, lässt die Dose nur noch eingetragene
  Geräte zu.
- **Gast-WLAN über meinen eigenen WLAN-Sender ausstrahlen (VLAN 8, getaggt).** Der Schalter legt
  das Gastnetz «Rosenweg-Guest» zusätzlich auf Ihre Dose. So kann Ihr eigener WLAN-Sender
  (Access Point) es ausstrahlen. Sie müssen es in Ihrem Router oder WLAN-Sender einem eigenen WLAN
  zuordnen.
- **Geräte-MAC.** Erscheint nur, wenn am Anschluss eine MAC-Adresse hinterlegt ist oder Ihre
  Wohnung noch keinen Adressblock hat. Neuer Router? Tippen Sie auf «MAC ändern» und tragen Sie die neue
  MAC-Adresse ein.

**Anschluss beantragen (Erschliessung).** Erscheint nur, wenn eine Ihrer Wohnungen noch keinen
Anschluss hat. Sie wählen die Wohnung und die Art (Glasfaser, LAN, nur WLAN, nur TV). Sie können
eine Bemerkung schreiben. Den Hinweis zu den Kosten müssen Sie bestätigen. Die Technik legt den
Anschluss an oder lehnt mit Grund ab. Solange der Antrag auf die Technik wartet, können Sie ihn
zurückziehen. Beantragen können alle, die bei der Wohnung als aktiver Kontakt eingetragen sind.

**Gerät an einem allgemeinen Anschluss.** Das ist für ein eigenes Gerät an einer
Dose, die nicht zu Ihrer Wohnung gehört. Zum Beispiel ein WLAN-Sender im Keller.

1. Tippen Sie auf «Gerät eintragen».
2. Wählen Sie die Dose aus der Liste. Fehlt sie, beschreiben Sie den Ort.
3. Tragen Sie Name und MAC-Adresse des Geräts ein.
4. Wählen Sie eine freie Adresse aus dem Block Ihrer Wohnung.

Die Technik prüft den Antrag. Erst wenn sie ihn bewilligt, gehört die Adresse dem Gerät. Einen
offenen Antrag können Sie zurückziehen. Ein bewilligtes Gerät können Sie wieder löschen; die
Adresse wird dann frei. Der Abschnitt erscheint nur, wenn Sie einen Anschluss haben.

## WLAN

- **Haus-WLAN.** Das Passwort gilt für alle Bewohner Ihres Hauses und öffnet das ganze Hausnetz.
  Sie sehen es erst nach «Zeigen». Der QR-Code ist zum Scannen mit Ihrem eigenen zweiten Gerät.
  Die App bietet ihn nicht zum Teilen an. Auf dem Handy sind Bildschirmfotos in dieser Zeit
  gesperrt.
- **Gast-WLAN.** Für Besuch. Offen, ohne Passwort. Den QR-Code können Sie zeigen oder mit
  «QR-Code teilen» als Bild schicken.
- **Eigenes Netz.** Haben Sie ein eigenes Netz mit WLAN oder nutzen Sie eines mit, erscheint es hier
  als weitere Karte. Ein eigenes Netz beantragen Sie im Reiter «Mehr».

## Mehr

Jeder Eintrag öffnet eine eigene Seite.

### Eigenes Netz

Ein eigenes Netz ist vom Hausnetz getrennt. Es ist nur für Ihre Geräte da, zum Beispiel für
Smart-Home-Geräte oder ein Büro. Das ist etwas anderes als der Anschluss Ihrer Wohnung. Für ein
einzelnes Gerät mit fester Adresse brauchen Sie kein eigenes Netz.

1. **Beantragen.** Sie wählen die Wohnung und die Art:
   «Netz mit Router und DHCP» – Rosenweg betreibt Router und Adressvergabe.
   «Nur VLAN» – Sie machen beides selbst.
   Dazu geben Sie an: den Zweck (Pflicht), die Grösse, die Anzahl Geräte, auf Wunsch ein eigenes
   WLAN-Passwort und Mitnutzer (E-Mail-Adressen anderer Bewohner).
2. **Warten.** Der Antrag steht auf «Wartet auf die Technik». Bis die Technik entscheidet, können
   Sie ihn ändern oder zurückziehen. Danach ändert nur noch die Technik.
3. **Läuft.** Das «i» zeigt die Werte des Netzes (IP-Bereich, Gateway, DNS, VLAN, IPv6).
4. **WLAN-Passwort** (bei Netzen mit eigenem WLAN). Geräte, die sich im WLAN «Rosenweg» mit
   diesem Passwort anmelden, landen in Ihrem Netz. «Zeigen», «Kopieren» und «QR-Code» gehen wie
   beim Haus-WLAN. «WLAN-Passwort ändern» würfelt ein neues. Sie können auch selbst eines wählen
   (8–63 Zeichen, ohne Umlaute). Danach müssen **alle Geräte in diesem Netz** das neue Passwort
   eingeben.
5. **Löschen.** Haben Sie das Netz beantragt, löschen Sie mit «Netz löschen» das ganze Netz – auch
   für die Mitnutzer. Sind Sie Mitnutzer, nehmen Sie nur sich selbst heraus. Das Netz bleibt.

**Welche meiner Netze dürfen miteinander reden? (VRF).** Bei Netzen mit Router und DHCP legen Sie
fest, welche Ihrer Netze sich sehen. Netze in derselben Netz-Gruppe erreichen sich. Netze in
verschiedenen Gruppen erreichen sich nicht. Eine eigene Gruppe heisst: Das Netz ist für sich
allein. Sie wählen die Gruppe im Antrag oder später. Bei einem laufenden Netz sind die
Verbindungen beim Ändern kurz unterbrochen.

### Gerät von aussen erreichbar machen (Portweiterleitung)

Damit ist ein Gerät von aussen erreichbar, zum Beispiel ein Netzwerkspeicher. Das Gerät muss
zuerst eingetragen sein (Reiter «Anschluss», «Meine Geräte») oder in Ihrem
eigenen Netz stehen.

1. Wählen Sie das Gerät. Tragen Sie den Port am Gerät, das Protokoll und einen Namen ein.
2. Die Vorgabe ist **nur für Nachbarn im Rosenweg**. Sie wählen, aus welchen Häusern man zugreifen
   darf (mindestens eines).
3. **Auch aus dem Internet** ist ein eigener Schalter mit Warnung. Dann kann jeder auf der Welt
   diesen Port ansprechen. Schalten Sie das nur ein, wenn es nötig ist. Wollen Sie nur selbst von
   unterwegs zugreifen, ist ein VPN-Konto sicherer.
4. Die Technik bewilligt jeden Antrag. Erst dann wird er eingerichtet. Die Liste zeigt den
   Zustand und die Adresse, unter der das Gerät erreichbar ist. Die Portnummer nach aussen
   vergibt das System.

Löschen (Papierkorb) wirkt sofort. Es gibt höchstens 20 Portweiterleitungen je Anschluss.

### IPv6 für meinen eigenen Router (/60, 16 Netze)

Das brauchen Sie nur, wenn Sie hinter dem Anschluss Ihrer Wohnung einen eigenen Router betreiben.
Der Router bekommt 16 eigene IPv6-Netze. Ohne eigenen Router haben Ihre Geräte IPv6 schon vom
Hausnetz.

1. Tragen Sie zuerst den Router ein (Reiter «Anschluss», «Gerät eintragen», mit
   der MAC-Adresse seines WAN-Anschlusses). Der Router am Anschluss selbst steht schon zur Wahl.
2. Beantragen Sie IPv6 und wählen Sie den Router. Der Router muss seine IPv6-Adresse im Hausnetz selbst
   beziehen (SLAAC), und zwar eine feste (EUI-64, keine Privacy-Adresse).
3. Die Technik bewilligt den Antrag. Solange er wartet, können Sie ihn zurückziehen.
4. Läuft es, zeigt die Karte das /60, die 16 Netze daraus und was Sie im Router eintragen müssen.
   Laufendes IPv6 entzieht nur die Technik. Melden Sie sich dort, wenn Sie es nicht mehr brauchen.

### Eigene Webadresse (Reverse-Proxy)

Ein Name im Internet (zum Beispiel cloud.beispiel.ch) führt zu einem Gerät in Ihrem Netz. Oder
er leitet auf eine andere Adresse weiter («Webadresse weiterleiten (Umleitung)», dauerhaft oder
vorübergehend).

1. Tragen Sie bei Ihrem DNS-Anbieter einen CNAME auf den Namen ein, den die App nennt.
2. «DNS prüfen» zeigt, ob der Eintrag stimmt.
3. Eine Webadresse auf Ihr Gerät bewilligt danach die Technik.

«Im Internet erreichbar» ist ausgeschaltet, bis Sie es bewusst einschalten.

### Netze verbinden (VXLAN)

Das verbindet eigene Netze in verschiedenen Wohnungen, als lägen sie am selben Kabel. Eine
Wohnung besitzt die Verbindung und kann andere einladen.

- «Wartet auf Sie» zeigt, was Sie entscheiden müssen: eine Gegenstelle in Ihrem Adressblock,
  einen Änderungsantrag oder eine Übergabe des Besitzes.
- Als Teilnehmerin wählen Sie Ihre Netze selbst. Änderungen an den Einstellungen gehen als Antrag
  an die Besitzerin.
- Ein neues Netz direkt in der Verbindung beantragen Sie beim eigenen Netz, Art
  «Netz in einem VXLAN».
- Wichtig: Eine Gegenstelle darf das Netz nie zurück auf ein Rosenweg-VLAN legen. Sonst entsteht
  eine Schleife.

## VPN

Im Reiter «VPN & Mail», oben (am Computer links). Mit dem VPN sind Sie unterwegs im Netz Ihres Hauses. Sie brauchen die WireGuard-App. Ein VPN-Konto
gilt für ein Gerät. Legen Sie für jedes Gerät ein eigenes an.

1. Tippen Sie auf «Neues VPN-Konto». Tragen Sie den Namen des Geräts ein. Tippen Sie auf «VPN-Konto anlegen».
2. Die App erzeugt den Schlüssel auf diesem Gerät. Rosenweg bekommt nur den öffentlichen Teil.
3. Handy oder Tablet: in der WireGuard-App «+», «QR-Code scannen».
   Computer: «Als Datei sichern» und in der WireGuard-App importieren
   (Linux: `nmcli connection import type wireguard file <Datei>`).

Der QR-Code und die Datei enthalten Ihren privaten Schlüssel. Geben Sie sie nicht weiter.

Für besondere Fälle gibt es beim Anlegen zwei weitere Wege:

- **Eigener öffentlicher Schlüssel.** Für ein anderes Gerät. Sie erzeugen das Schlüsselpaar dort
  in der WireGuard-App und tragen hier nur den öffentlichen Schlüssel ein. Die Angaben für die
  WireGuard-App sehen Sie danach nur dieses eine Mal.
- **Schlüssel vom Server (Rückfall).** Für ältere Geräte. Der Server erzeugt den Schlüssel. Der
  private Schlüssel liegt dann auch auf dem Server. Die Konfiguration können Sie später wieder
  abrufen.

VPN-Konten, die Sie auf einem anderen Gerät angelegt haben, können Sie hier umbenennen und löschen,
aber nicht anzeigen. Wer auszieht, dessen VPN-Konten werden gesperrt.

## Mail

Im Reiter «VPN & Mail», unter dem VPN (am Computer rechts). Hier stehen Ihre Mailboxen bei Rosenweg.

- **Mailbox beantragen.** Eine gewöhnliche Adresse wird sofort eingerichtet. Die App zeigt das
  Passwort **einmal**. Speichern Sie es in Ihrem Passwortmanager. Löschen Sie danach das Anfangspasswort
  beim Server.
- **Die Technik prüft:** Funktionsadressen wie info@ oder technik@ und jede weitere Mailbox, wenn
  Sie schon drei haben. Sie stehen in der Liste als «Wartet auf die Technik».
- **Antrag zurückziehen.** Das geht, solange der Antrag auf die Technik wartet. Eine
  eingerichtete Mailbox löscht nur die Technik. Melden Sie sich dort.
- **Webmail** öffnet das Postfach im Browser.
- **Spam-Quarantäne.** Das sind Mails, die der Filter als Spam zurückhält. Die Seite fragt nach
  Ihrer Mail-Adresse und schickt Ihnen den Anmelde-Link per Mail.
- **Eigene Mail-Domain (Mail-Relay).** Nur wenn Sie einen eigenen Mailserver betreiben. Sie melden
  die Domain an und setzen ihren MX-Eintrag auf den Mailfilter von Rosenweg. Der Filter hält Spam
  zurück und reicht die Mails an Ihren Server weiter. «MX prüfen» zeigt, ob der Eintrag stimmt.
  Danach bewilligt die Technik die Domain.

## Geteilte Telefone

Auf einem geteilten Telefon meldet Sie die Karte an. Danach haben Sie dieselben Bereiche und
Rechte wie am eigenen Gerät. Nur «Abmelden» fehlt. Das macht Rosenweg Gerät. Ein VPN-Konto legen
Sie besser am eigenen Gerät an: Der Schlüssel liegt auf dem Gerät, auf dem Sie das Konto anlegen.

## Aktualisieren

Die App meldet neue Fassungen selbst («Neue Fassung verfügbar»). Auf den Stationen und mit
Rosenweg Gerät aktualisiert die Technik. Dort kommt kein Hinweis.

---

# Im Browser (Web)

Die App läuft auch im Browser. Sie müssen nichts installieren.

**Adresse:** <https://isp.rosenweg4303.ch/app/isp/>

**Ohne Anmeldung** sehen Sie:

- die Lage: ob die Dienste laufen und welche Wartungen bekannt sind. Die Seite lädt jede Minute
  neu, solange sie offen ist.
- eine **Vorführung**. Sie wählen, als wer Sie sie ansehen wollen (Bewohnerin, Technik, Präsident,
  ohne Wohnung). Alle Daten darin sind erfunden.

**Anmelden.** Tippen Sie auf «Anmelden». Sie melden sich mit Ihrem Rosenweg-Konto an. Sind Sie auf der
Rosenweg-Website schon angemeldet, sind Sie es auch hier. Ein eigenes Passwort für diese Seite
gibt es nicht. Erst nach der Anmeldung sehen Sie Anschluss, WLAN, VPN und Mail.

**Das ist im Browser anders:**

- **VPN-Schlüssel werden nicht gespeichert.** Der Schlüssel entsteht im Browser. Der Browser
  speichert ihn nicht, und Rosenweg kennt ihn nicht. Den QR-Code und die Datei gibt es darum
  **nur einmal**, gleich nach dem Anlegen. Halten Sie das Gerät bereit, das ins VPN soll. Scannen Sie den
  QR-Code sofort oder sichern Sie die Datei. Wollen Sie die Seite vorher verlassen, fragt sie nach.
  Haben Sie den Schlüssel verpasst, löschen Sie das VPN-Konto und legen Sie ein neues an. Nur beim Weg
  «Schlüssel vom Server (Rückfall)» können Sie die Konfiguration später wieder abrufen.
- **Kein Push.** Der Browser schickt Ihnen keine Meldungen, wenn die Seite zu ist. Ist die Seite
  offen, lädt «Start» jede Minute neu.
- **Kein Schutz vor Bildschirmfotos.** Das kann keine Web-Seite. WLAN-Passwörter bleiben darum
  hinter «Zeigen».
- **Manche Links der Technik** gehen nur im Haus oder über das VPN. Das steht jeweils dabei.

Solange die neue Ansicht neben der alten läuft, bringt Sie «Zur bisherigen Ansicht» zurück zu
den alten Seiten.

---

# Für die Technik

Den Bereich «Technik» sehen nur Technik und Präsident – am eigenen Gerät, auf geteilten Telefonen
und im Browser gleich. Ob jemand etwas darf, entscheidet allein der Server. Die App blendet den
Bereich nur ein oder aus. Einige Teile gibt der Server nur der Gruppe Technik, nicht dem
Präsidenten. Das steht unten jeweils dabei.

Die Wörter sind dieselben wie bei den Bewohnern: Anträge **bewilligen** oder **ablehnen**,
Bestehendes **löschen**, Zugänge **sperren**, Bewilligtes **entziehen**.

## Sich zurechtfinden

Die Technik beginnt mit **Aufgaben**: alle offenen Anträge aus allen Bereichen in einer Liste,
die ältesten zuerst. Darunter stehen fünf Gruppen:

| Gruppe | Seiten |
|---|---|
| **Anschlüsse** | Anschlüsse · Erschliessung (Anträge) · Allgemeine Anschlüsse (Ports) · Feste Adressen (Fix-IP) |
| **Netze** | Eigene Netze (mit den Verbindungen, VXLAN) · Router für eigene Netze · IPv6 für eigene Router · Von aussen erreichbar (Portweiterleitung) · Eigene Webadresse (Reverse-Proxy) |
| **Dienste** | VPN-Konten · Mail (Server und Domains) · WLAN-Passwörter · Access Points |
| **Betrieb** | Lagebild (NOC) · Wartungen · Host-Meldungen · App-Versionen · Problemmeldungen · Netzwerk |
| **Nachweise** | Zugriffsprotokoll · Verbindungsnachweis · Mail-Berichte (DMARC) |

- **Am Desktop und am Tablet quer** steht links eine Leiste mit allen Seiten. Dort stehen kurze
  Namen («Von aussen erreichbar»); der volle Name mit dem Fachwort steht über der Seite. Der
  Inhalt nutzt die ganze Breite des Fensters.
- **Am Handy** steht oben, wo Sie sind. Tippen Sie darauf («Menü»), dann erscheinen alle Seiten.
- Neben einer Seite steht eine **Zahl**, wenn dort etwas offen ist. Ein **«?»** heisst: Die Zahl
  liess sich nicht laden. Öffnen Sie die Seite, dort steht der Fehler.

## Listen: suchen, filtern, sortieren

Über den langen Listen (Anschlüsse, feste Adressen, eigene Netze, von aussen erreichbar,
VPN-Konten, Mailboxen) steht ein Suchfeld. Es sucht in allem, was die Karte zeigt: Nummer, Name,
Person, Wohnung, Adresse. Mehrere Wörter müssen alle vorkommen. Daneben stehen Filter, zum
Beispiel «Braucht die Technik» oder «Läuft», je mit der Zahl der Einträge.

- **Am Desktop** steht die Liste als Tabelle. Ein Klick auf einen Spaltenkopf sortiert, ein
  zweiter dreht die Reihenfolge. Ein Klick auf eine Zeile zeigt die Karte mit allen Angaben und
  Knöpfen – bei einem breiten Fenster daneben, sonst an Stelle der Tabelle («Zurück zur Liste»).
- **Am Handy** stehen die Karten untereinander wie bisher.

## Formulare

Die Pflichtfelder stehen oben. Was eine Vorgabe hat, die meistens stimmt, liegt unter **«Weitere
Angaben»**. Beim Bearbeiten ist dieser Teil schon aufgeklappt, wenn dort etwas von der Vorgabe
abweicht.

Alles, was im Netz etwas schaltet oder etwas löscht, fragt vorher nach und sagt, was passiert.
Verlangt der Server für eine Aktion eine frische Anmeldung, fragt die App danach und wiederholt
die Aktion.

## Anträge entscheiden

Offene Anträge stehen unter **Aufgaben** und zusätzlich auf der Seite ihres Bereichs. In den
Aufgaben können Sie die meisten direkt bewilligen oder ablehnen; «Zur Seite» führt dorthin, wo
alle Angaben stehen. Die Rückfragen sind dieselben wie auf der Seite. Einen Antrag auf
Erschliessung schliessen Sie auf seiner Seite ab, weil dazu der Anschluss angelegt sein muss.
Auch eine Portweiterleitung, deren Einrichten scheiterte, steht dort («Erneut einrichten»).
Ein Antrag wartet, bis Sie ihn bewilligen oder ablehnen. Der Bewohner sieht danach «Bewilligt – wird eingerichtet», «Läuft» oder «Abgelehnt».

## Anschlüsse

- **Anschlüsse (Erschliessung).** Liste aller Anschlüsse mit dem Soll-Zustand und dem Zustand,
  den UniFi gerade meldet. Sie können einen Anschluss erfassen, ändern und löschen. Anträge auf
  einen Anschluss übernehmen Sie als Vorlage in einen neuen Anschluss und schliessen sie ab, oder
  Sie lehnen sie ab.
- **Feste Adressen (Fix-IPs).** Fest vergebene Adressen für eine Wohnung oder einen Dienst:
  ansehen, erfassen, löschen.
- **Allgemeine Anschlüsse.** Dosen, die zu keiner Wohnung gehören. Sie legen Dosen an und löschen
  sie. Anträge von Bewohnern für ein Gerät an einer solchen Dose bewilligen Sie oder lehnen sie
  ab. Ein bewilligtes Gerät können Sie wieder entziehen.

### Netze und Geräte an der Dose

Im Dialog «Anschluss bearbeiten» stehen dieselben zwei Abschnitte wie bei den Bewohnern, mit allen
Netzen der Wohnung. «Dose fest eingestellt» (unter «Weitere Angaben») sperrt die Auswahl der Netze.
Hängt ein Zurückstellen, sehen Sie den Grund, die Zahl der Versuche und wie der Port stehen muss.
Stellen Sie ihn in UniFi so ein und wählen Sie dann «Von Hand erledigt».

## Netze

- **Eigene Netze.** Anträge auf eigene Netze bewilligen oder ablehnen. Beim Bewilligen sind VLAN,
  Router und Subnetz vom Server vorbelegt. Ein Netz mit Router richtet der Server gleich ein.
  Beim Einrichten von Hand zeigt die App zuerst den Plan des Servers; erst der ausdrückliche
  Knopf richtet ein. Dazu: einen Antrag von Hand als eingerichtet markieren, Mitnutzer und Router
  ändern, das WLAN-Passwort eines fremden Netzes ansehen (der Server hält das fest).
- **Von aussen erreichbar (Portweiterleitung).** Anträge bewilligen (dabei wird eingerichtet; die
  Häuserwahl des Bewohners können Sie anpassen) oder ablehnen. Bestehende löschen, eine neue
  direkt anlegen, Firewall und Router abgleichen.
- **IPv6 für eigene Router (/60).** Anträge bewilligen (vergibt das nächste freie /60 im Block
  des Hauses und legt die Route an) oder ablehnen. Bei laufenden: Next Hop ändern oder das /60
  entziehen. Ohne Antrag direkt anlegen.
- **Eigene Webadressen (Reverse-Proxy) und Umleitungen.** Die Einträge aller Bewohner: bewilligen
  (schaltet sie aktiv), ändern, löschen, direkt anlegen.
- **Router.** Die Router der eigenen Netze: hinterlegen, ändern, löschen. Fehlende
  Router-Container legt die App nach Rückfrage an. Dazu das IPv6-Verzeichnis zum Lesen.

## Dienste

- **VPN-Konten.** Die VPN-Konten aller: anlegen (auch für andere), umbenennen, sperren, löschen,
  Konfiguration und QR-Code abrufen. Dazu «Zugänge ohne Wohnsitz prüfen» und das Protokoll
  (Änderungen, angesehene Passwörter und Konfigurationen). Die Konfiguration enthält den privaten
  Schlüssel: Sie wird nur auf ausdrücklichen Tipp geholt und nie gespeichert.
- **Mail.** Stand von Mailfilter und Postfach-Server. Eigene Mail-Domains (Mail-Relays) aller:
  erfassen, bewilligen, löschen. Mailbox-Anträge bewilligen oder ablehnen, eine Mailbox direkt
  erstellen, ein Passwort zurücksetzen. Passwörter geteilter Mailboxen erscheinen nur auf Tipp
  und werden nie gespeichert.
- **Access Points** (nur Gruppe Technik). Access Points anlegen, einen Einmal-Code ausstellen,
  ein neues Abbild einspielen (der Access Point startet neu, sein WLAN fällt kurz aus), sperren,
  löschen.
- **WLAN-Passwörter.** Alle Haus-Passwörter und die der eigenen Netze. Die Liste wird erst auf
  ausdrücklichen Tipp geholt. Der Server hält jedes Ansehen fest. Beim Verlassen ist sie weg.

## NOC und Meldungen

- **NOC (Lagebild).** Zeigt den Stand von Netz, Mail, Anschlüssen, Geräten, Stationen, geteilten
  Telefonen, Apps, Runnern, Servern und Backup. Lädt alle 30 Sekunden neu. Im Wandbild-Modus alle
  5 Sekunden, mit grösserer Schrift. Die Unterseite «Actions-Läufe» zeigt laufende und wartende
  Läufe.
- **Wartungen.** Eine geplante Wartung anlegen oder eine Störung sofort melden
  («Spontan-Störung»). Speichern und «senden» schicken E-Mail oder WhatsApp an Bewohner. Darum
  fragt die App nach und sagt, wer die Meldung bekommt. Wartungen löschen.
- **Host-Meldungen.** System- und Cron-Meldungen der Proxmox-Hosts.
- **App-Versionen.** Welche Fassung der Rosenweg-Apps auf den Geräten läuft. Nur lesen.
- **Problemmeldungen** (nur Gruppe Technik). Berichte aus «Problem melden» der Apps. Bericht und
  Log kommen erst auf Tipp und werden nicht aufbewahrt.

## Berichte

- **Zugriffsprotokoll** (nur Gruppe Technik). Wer auf den Fileservern und in Nextcloud Dateien
  angelegt, geändert, umbenannt oder gelöscht hat, mit Zeitleiste je Person. Der Server hält jede
  Suche fest.
- **Verbindungsnachweis.** Wer war wann mit welchem Gerät verbunden. Nichts wird aufbewahrt. Der
  Bildschirm ist geschützt, solange die Seite offen ist.
- **DMARC.** Berichte der Mail-Anbieter zu SPF, DKIM und DMARC.
- **Netzwerk.** UniFi-Geräte, aktive Geräte je Netz und Links zu den Admin-Diensten. Diese Links
  gehen nur im Haus oder über das VPN.
