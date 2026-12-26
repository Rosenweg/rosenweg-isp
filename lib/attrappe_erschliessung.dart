// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Nachbau von /api/isp/erschliessung/me fuer Tests und Vorfuehrung, mit erfundenen Daten.
/// Regeln wie der Server (Website api/lib/erschliessung.js), soweit es die App betrifft.
/// Mit Anschluss hat die Person kein Objekt ohne Anschluss (der Abschnitt bleibt weg);
/// ohne Anschluss hat sie einen aktiven Kontakt zum Objekt 80.
class ErschlAttrappe {
  static const arten = [
    {'wert': 'glasfaser', 'text': 'Glasfaser'},
    {'wert': 'lan', 'text': 'LAN (Netzwerkkabel)'},
    {'wert': 'wlan-only', 'text': 'nur WLAN'},
    {'wert': 'tv-only', 'text': 'nur TV'},
  ];
  static const kostenHinweis = 'Die Erschliessung neuer Standorte (Verkabelung, Access Points) wird nach Aufwand verrechnet.';
  static const _objekt = {'wohnung_id': 80, 'bezeichnung': 'RW11-2.OG', 'art': 'wohnung'};
  var _naechstes = 7;

  /// false: der Server kennt die Funktion noch nicht (404) – die App laesst den Abschnitt weg.
  bool vorhanden = true;

  final antraege = <Map<String, dynamic>>[];

  static ApiAntwort _nein(int status, String text) => (status: status, json: {'error': text});

  /// null: geht mich nichts an. [ohneAnschluss]: die Person hat ein Objekt ohne Anschluss.
  ApiAntwort? anfrage(String methode, String pfad, Map<dynamic, dynamic> k, {required bool ohneAnschluss}) {
    const basis = '/api/isp/erschliessung/me';
    if (!pfad.startsWith(basis)) return null;
    if (!vorhanden) return _nein(404, 'Not found');
    final offen = antraege.any((a) => a['status'] == 'beantragt');
    if (methode == 'GET' && pfad == basis) {
      return (
        status: 200,
        json: {
          'objekte': [if (ohneAnschluss && !offen) _objekt],
          'antraege': antraege,
          'arten': arten,
          'kosten_hinweis': kostenHinweis,
        },
      );
    }
    if (methode == 'POST' && pfad == basis) {
      if (k['wohnung_id'] is! int) return _nein(400, 'Objekt wählen');
      if (k['art'] is! String) return _nein(400, 'Gewünschte Art des Anschlusses wählen');
      if (!arten.any((a) => a['wert'] == k['art'])) return _nein(400, 'Gewünschte Art des Anschlusses wählen');
      final bemerkung = '${k['bemerkung'] ?? ''}'.trim();
      if (bemerkung.length > 1000 || bemerkung.contains(RegExp('[<>]'))) return _nein(400, 'Bemerkung ist ungültig (höchstens 1000 Zeichen)');
      if (k['kosten_gelesen'] != true) return _nein(400, 'Bitte den Hinweis zu den Kosten bestätigen');
      if (!ohneAnschluss || k['wohnung_id'] != _objekt['wohnung_id']) return _nein(403, 'Zu diesem Objekt haben Sie keinen aktiven Kontakt');
      if (offen) return _nein(409, 'Für dieses Objekt läuft schon ein Antrag auf Erschliessung');
      final neu = <String, dynamic>{
        'id': _naechstes++, 'wohnung_id': 80, 'objekt': 'RW11-2.OG', 'art': k['art'],
        'art_text': arten.firstWhere((a) => a['wert'] == k['art'])['text'],
        'bemerkung': bemerkung.isEmpty ? null : bemerkung, 'status': 'beantragt', 'ablehnung_grund': null,
      };
      antraege.insert(0, neu);
      return (status: 200, json: neu);
    }
    final weg = RegExp(r'^/api/isp/erschliessung/me/(\d+)$').firstMatch(pfad);
    if (methode == 'DELETE' && weg != null) {
      final a = antraege.where((x) => '${x['id']}' == weg.group(1)).firstOrNull;
      if (a == null) return _nein(404, 'Antrag nicht gefunden');
      // wie der Server: nichts wird geloescht – zurueckziehen aendert den Status, danach nur ausblenden
      if (a['status'] == 'beantragt') {
        a['status'] = 'zurueckgezogen';
        return (status: 200, json: {'ok': true, 'status': 'zurueckgezogen'});
      }
      antraege.remove(a);
      return (status: 200, json: {'ok': true});
    }
    return null;
  }
}
