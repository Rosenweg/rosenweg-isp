// SPDX-License-Identifier: GPL-3.0-or-later
//
// Wortliste der App (Welle B «Sprache», Konzept ISP 24.12.2026, Abschnitt 4.3).
//
// Regeln – gelten fuer jede Seite, Bewohner wie Technik:
//
//  1. Alltagswort zuerst, Fachwort klein dahinter: `mitFach('Netze verbinden', 'VXLAN')`
//     ergibt im Modus «Experte» «Netze verbinden (VXLAN)», im Modus «Einfach» nur das Alltagswort.
//     Die Technik-Seiten nehmen `mitFachImmer`. Nie nur das Fachwort.
//  2. Ein Wort je Handlung, ueberall dasselbe ([Tun]). Nie mehr: Genehmigen, Bestaetigen,
//     Freigeben (fuer Antraege), Zuruecknehmen, Loesen, Austragen. «Entfernen» nur fuer ein Geraet am
//     Anschluss («Gerät eintragen» / «Gerät entfernen», Stefan 25.12.2026).
//  3. Zustaende deutsch und gleich ([Stand]); nie pending/approved/deployed zeigen.
//  4. Dinge heissen ueberall gleich ([Wort]): Wohnung (nicht Objekt, Einheit, «Gehört zu»),
//     Anschluss mit dem Namen der Erschliessung (nie «Mein Anschluss», Stefan 24.12.2026),
//     eigenes Netz (nicht Netzwerk-Antrag, Usernetz, privates Netz), Rosenweg-Netz (nicht GBT).
//  5. Erklaerungen sind ruhig gestaltet ([Erklaerung], grau) – Rot und Gelb nur, wenn wirklich
//     etwas nicht stimmt (`Hinweis(..., art: HinweisArt.warnung/fehler)`, `WarnKarte`).
//  6. Fehler: ein Satz, was passiert ist und was man tun kann ([zeigeFehler]); der rohe Text des
//     Servers steht unter «Einzelheiten», wenn er nicht selbst schon dieser Satz ist.
//
// Anschluss ≠ eigenes Netz: «Anschluss» ist die Dose der Wohnung, «eigenes Netz» der Antrag auf
// ein Netz (Regel «Anträge ≠ Anschlüsse»). Die Woerter nie mischen.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'modus.dart';

/// «Alltagswort (Fachwort)». Einzige Stelle, an der der Zusatz entsteht: im Modus «Einfach»
/// (Vorgabe, `modus.dart`) bleibt das Fachwort weg, im Modus «Experte» steht es dahinter.
String mitFach(String alltag, String fach) => experte.value ? '$alltag ($fach)' : alltag;

/// Wie [mitFach], aber immer mit dem Fachwort: für die Seiten der Technik, die damit arbeitet.
String mitFachImmer(String alltag, String fach) => '$alltag ($fach)';

/// Handlungen: ein Wort je Handlung, fuer Bewohner und Technik gleich.
abstract final class Tun {
  /// Bewohner stellt einen Antrag.
  static const beantragen = 'Beantragen';

  /// Bewohner nimmt einen eigenen, noch offenen Antrag zurueck (nie «zurücknehmen»).
  static const zurueckziehen = 'Zurückziehen';
  static const antragZurueckziehen = 'Antrag zurückziehen';

  /// Technik entscheidet ueber einen Antrag (nie Genehmigen, Bestaetigen, Freigeben, Zustimmen).
  static const bewilligen = 'Bewilligen';
  static const ablehnen = 'Ablehnen';

  /// Etwas gibt es danach nicht mehr (nie Loesen, Austragen; Entfernen nur bei Geraeten am Anschluss).
  static const loeschen = 'Löschen';

  /// Ein Zugang bleibt bestehen, geht aber nicht mehr (VPN-Konto, Access Point, Geraet).
  static const sperren = 'Sperren';
  static const entsperren = 'Entsperren';

  /// Etwas Bewilligtes wieder wegnehmen (IPv6-Netze, Geraet am allgemeinen Anschluss).
  static const entziehen = 'Entziehen';

  static const anlegen = 'Anlegen';
  static const aendern = 'Ändern';
  static const speichern = 'Speichern';
  static const abbrechen = 'Abbrechen';
  static const schliessen = 'Schliessen';

  /// Geraet an einem Anschluss: «Gerät eintragen» / «Gerät entfernen» (Stefan 25.12.2026; bisher
  /// «Adresse reservieren» / «Lösen»). Einzige Stelle, an der «entfernen» richtig ist.
  static const geraetEintragen = 'Gerät eintragen';
  static const geraetEntfernen = 'Gerät entfernen';
}

/// Zustaende eines Antrags, ueberall gleich.
abstract final class Stand {
  static const wartet = 'Wartet auf die Technik';
  static const bewilligt = 'Bewilligt – wird eingerichtet';
  static const laeuft = 'Läuft';
  static const abgelehnt = 'Abgelehnt';
  static const gesperrt = 'Gesperrt';

  /// Kurz, fuer Marken in Listen der Technik.
  static const wartetKurz = 'wartet';
  static const bewilligtKurz = 'bewilligt';
  static const laeuftKurz = 'läuft';
  static const abgelehntKurz = 'abgelehnt';

  /// Rohwert der API (`pending`, `approved`, `deployed`/`active`/`aktiv`, `rejected`) › Text.
  /// Unbekanntes bleibt stehen, damit nichts verschwindet.
  static String von(String? roh, {bool kurz = false}) => switch (roh) {
        'pending' || 'beantragt' || 'offen' => kurz ? wartetKurz : wartet,
        'approved' || 'bewilligt' || 'genehmigt' => kurz ? bewilligtKurz : bewilligt,
        'deployed' || 'active' || 'aktiv' => kurz ? laeuftKurz : laeuft,
        'rejected' || 'abgelehnt' => kurz ? abgelehntKurz : abgelehnt,
        null || '' => '',
        _ => roh,
      };
}

/// Dinge und Bereiche: so heissen sie – bei Bewohnern und in der Technik gleich.
abstract final class Wort {
  static const wohnung = 'Wohnung';
  static const anschluss = 'Anschluss';
  static const allgemeinerAnschluss = 'Gerät an einem allgemeinen Anschluss';
  static const rosenwegNetz = 'Rosenweg-Netz';
  static const nurNachbarn = 'nur für Nachbarn im Rosenweg';
  static const ausInternet = 'auch aus dem Internet';

  static const eigenesNetz = 'Eigenes Netz';
  static const eigeneNetze = 'Eigene Netze';

  /// Portweiterleitung.
  static const vonAussen = 'Gerät von aussen erreichbar machen';
  static const vonAussenKurz = 'Von aussen erreichbar';
  static const vonAussenFach = 'Portweiterleitung';

  /// IPv6-/60 fuer einen eigenen Router.
  static const v6Router = 'IPv6 für meinen eigenen Router';
  static const v6RouterFach = '/60, 16 Netze';

  /// VRF.
  static const netzeReden = 'Welche meiner Netze dürfen miteinander reden?';
  static const netzeRedenKurz = 'Netz-Gruppe';
  static const netzeRedenFach = 'VRF';

  /// VXLAN.
  static const netzeVerbinden = 'Netze in verschiedenen Wohnungen verbinden';
  static const netzeVerbindenKurz = 'Netze verbinden';
  static const netzeVerbindenFach = 'VXLAN';

  /// Reverse-Proxy und Umleitung (zusammen: Web-Routing).
  static const webadresse = 'Eigene Webadresse';
  static const webadresseAufGeraet = 'Eigene Webadresse auf mein Gerät zeigen';
  static const webadresseFach = 'Reverse-Proxy';
  static const umleitung = 'Webadresse weiterleiten';
  static const umleitungFach = 'Umleitung';
  static const umleitungDauerhaft = 'dauerhaft';
  static const umleitungVorlaeufig = 'vorübergehend';

  /// Mail-Relay / Smarthost.
  static const mailDomain = 'Eigene Mail-Domain';
  static const mailDomainFach = 'Mail-Relay';

  /// Gastnetz an der Dose (VLAN 8, getaggt).
  static const gastUeberEigenenSender = 'Gast-WLAN über meinen eigenen WLAN-Sender ausstrahlen';
  static const gastUeberEigenenSenderFach = 'VLAN 8, getaggt';

  /// Reservierungen im Adressblock.
  static const meineGeraete = 'Meine Geräte';
  static const meineGeraeteFach = 'feste Adressen';

  /// Eigene Netze an der Netzwerkdose der Wohnung (nicht der Antrag auf ein Netz).
  static const netzeAnDose = 'Netze an dieser Dose';

  /// Geräte auf der Freigabeliste der Dose, die keine Adresse im Hausnetz brauchen.
  static const geraeteOhneAdresse = 'Geräte ohne feste Adresse';
}

/// Ruhige Erklaerung (grau, «i»): fuer alles, was nur erklaert. Ersetzt den farbigen `Hinweis`
/// der Basis ueberall dort, wo nichts schiefgelaufen ist – in dieser App ist die Grundfarbe rot,
/// ein Info-Kasten sah darum aus wie eine Fehlermeldung (Stefan 25.12.2026).
class Erklaerung extends StatelessWidget {
  const Erklaerung(this.text, {super.key, this.titel});
  final String text;
  final String? titel;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: f.onSurface.withValues(alpha: 0.04),
        border: Border.all(color: f.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline, color: f.onSurfaceVariant, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (titel != null) Text(titel!, style: t.titleSmall),
            Text(text, style: t.bodyMedium?.copyWith(color: f.onSurface)),
          ]),
        ),
      ]),
    );
  }
}

/// Kleines «i» neben einem Fachbegriff: ein Satz Erklaerung beim Antippen (und als Tooltip).
class InfoKnopf extends StatelessWidget {
  const InfoKnopf(this.text, {super.key, this.titel});
  final String text;
  final String? titel;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: text,
        visualDensity: VisualDensity.compact,
        iconSize: 18,
        icon: const Icon(Icons.info_outline),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: titel == null ? null : Text(titel!),
            content: Text(text),
            actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text(Tun.schliessen))],
          ),
        ),
      );
}

/// Was dem Menschen gesagt wird, wenn etwas nicht ging.
class FehlerSatz {
  const FehlerSatz(this.satz, {this.einzelheiten});

  /// Was ist passiert, was können Sie tun.
  final String satz;

  /// Roher Text (Server, Netz); null = der Satz sagt schon alles.
  final String? einzelheiten;
}

/// Ausnahme › Satz. Antworten des Servers mit einem eigenen Satz (400, 409 …: «Dieses Passwort
/// ist schon vergeben – bitte ein anderes wählen») bleiben wie sie sind: sie SIND die Erklaerung.
/// Alles andere bekommt einen Satz mit Rat, der Rohtext wandert unter «Einzelheiten».
/// [was]: was die Person tun wollte, als Satzanfang («Das Netz liess sich nicht beantragen»).
FehlerSatz fehlerSatz(Object e, {String? was}) {
  final vorn = was == null ? '' : '$was. ';
  if (e is KeineBerechtigung) {
    return FehlerSatz('${vorn}Dafür fehlt Ihnen die Berechtigung. Wenn das nicht stimmt, melden Sie sich bitte bei der Technik.', einzelheiten: e.text);
  }
  if (e is ApiFehler) {
    final roh = e.text;
    if (e.status >= 500) {
      return FehlerSatz('${vorn}Der Server hat gerade ein Problem. Es liegt nicht an Ihnen – bitte in ein paar Minuten nochmals versuchen.', einzelheiten: '$roh (${e.status})');
    }
    if (_technisch(roh)) {
      return FehlerSatz('${vorn}Der Server hat die Angaben nicht angenommen. Bitte prüfen und nochmals versuchen.', einzelheiten: '$roh (${e.status})');
    }
    return FehlerSatz(roh);
  }
  // Netz, Zeitueberschreitung, Unerwartetes: die Basis hat dafuer schon Saetze
  final f = fehlerFuerPerson(e);
  return FehlerSatz('$vorn${f.text}', einzelheiten: f.details?.toString());
}

/// Sieht der Text des Servers nach Technik aus (JSON, englische Meldung, Feldname) statt nach
/// einem Satz fuer Menschen?
bool _technisch(String s) {
  final t = s.trim();
  if (t.isEmpty || t.startsWith('{') || t.startsWith('[')) return true;
  if (RegExp(r'^[a-z_]+( [a-z_]+){0,3}$').hasMatch(t)) return true; // «zweck erforderlich», «invalid input»
  return RegExp(r'\b(error|invalid|failed|exception|undefined|null|timeout|required|not found|unexpected|ECONN\w*|ETIMEDOUT)\b', caseSensitive: false).hasMatch(t);
}

/// Fehler als Meldung unten: der Satz, und – wenn es mehr gibt – ein Knopf «Einzelheiten» mit dem
/// rohen Text zum Kopieren (fuer die Meldung an die Technik).
void zeigeFehler(BuildContext context, Object e, {String? was}) {
  final f = fehlerSatz(e, was: was);
  final roh = f.einzelheiten;
  // Ins Protokoll nur Art und Status – der rohe Text des Servers bleibt im Dialog «Einzelheiten»
  // (das Protokoll kann mit «Problem melden» verschickt werden).
  if (roh != null) Protokoll.schreiben('Fehler', e is ApiFehler ? 'HTTP ${e.status}' : '${e.runtimeType}');
  final farben = Theme.of(context).colorScheme;
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(f.satz, style: TextStyle(color: farben.onErrorContainer)),
      backgroundColor: farben.errorContainer,
      duration: Duration(seconds: roh == null ? 6 : 10),
      action: roh == null
          ? null
          : SnackBarAction(
              label: 'Einzelheiten',
              textColor: farben.onErrorContainer,
              onPressed: () => showDialog<void>(
                context: navigator.context,
                builder: (c) => AlertDialog(
                  title: const Text('Einzelheiten'),
                  content: SingleChildScrollView(child: Text(roh, style: const TextStyle(fontFamily: 'monospace', fontSize: 12))),
                  actions: [
                    TextButton(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: roh));
                        if (c.mounted) Navigator.pop(c);
                      },
                      child: const Text('Kopieren'),
                    ),
                    FilledButton(onPressed: () => Navigator.pop(c), child: const Text(Tun.schliessen)),
                  ],
                ),
              ),
            ),
    ));
}
