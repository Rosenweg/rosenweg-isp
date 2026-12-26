// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Nachbau von /api/isp/allgemeine-ports/me fuer Tests und Vorfuehrung, mit erfundenen Daten.
/// Regeln wie der Server (Website api/lib/allgemeine-ports.js), soweit es die App betrifft.
/// Die Person hat den Anschluss 1 (RW9-3.OG).
class AllgAttrappe {
  static const hoechstens = 5;
  var _naechstes = 43;

  /// false: der Server kennt die Funktion noch nicht (404) – die App laesst den Abschnitt weg.
  bool vorhanden = true;

  final ports = <Map<String, dynamic>>[
    // wie vom Server: fuer Bewohner nie Switch, Port oder Notiz
    {'id': 2, 'bezeichnung': 'Zivilschutz Nord, Dose 3', 'haus': 13},
    {'id': 3, 'bezeichnung': 'Veloraum, Dose links', 'haus': 9},
  ];

  final antraege = <Map<String, dynamic>>[
    {
      'id': 41, 'subscriber_id': 1, 'port_id': 2, 'port_bezeichnung': 'Zivilschutz Nord, Dose 3', 'ort': null,
      'mac': '02:aa:00:00:00:41', 'bezeichnung': 'Access Point Keller', 'ip': '100.64.99.61', 'status': 'aktiv', 'ablehnung_grund': null,
      // wie vom Server: Angaben des Hausnetzes der Wohnung, nur bei aktiven (Link-Local erfunden)
      'angaben': {
        'ip': '100.64.99.61', 'praefix': 24, 'maske': '255.255.255.0', 'gateway': '100.64.99.1', 'dns': ['100.64.99.1'],
        'ipv6': {'praefix': '2a02:16a:1400:15::/64', 'praefixlaenge': 64, 'gateway': '2a02:16a:1400:15::1', 'gateway_link_local': 'fe80::1:2ff:fe03:405', 'dns': ['2a02:16a:1400:15::1'], 'automatisch': true},
      },
    },
    {
      'id': 42, 'subscriber_id': 1, 'port_id': null, 'port_bezeichnung': null, 'ort': 'Waschküche Haus 9, neben dem Fenster',
      'mac': '02:aa:00:00:00:42', 'bezeichnung': 'Sensor Waschküche', 'ip': '100.64.99.62', 'status': 'abgelehnt', 'ablehnung_grund': 'Dort gibt es keine Dose',
    },
  ];

  static ApiAntwort _nein(int status, String text) => (status: status, json: {'error': text});

  /// null: geht mich nichts an.
  ApiAntwort? anfrage(String methode, String pfad, Map<dynamic, dynamic> k) {
    if (!pfad.startsWith('/api/isp/allgemeine-ports/me')) return null;
    if (!vorhanden) return _nein(404, 'Not found');
    if (methode == 'GET' && pfad == '/api/isp/allgemeine-ports/me') {
      return (
        status: 200,
        json: {
          'ports': ports,
          'antraege': antraege,
          'anschluesse': [
            {'id': 1, 'label': 'RW9-3.OG', 'haus': 9},
          ],
          'hoechstens': hoechstens,
        },
      );
    }
    if (methode == 'POST' && pfad == '/api/isp/allgemeine-ports/me') {
      if (k['subscriber_id'] != 1) return _nein(403, 'Das ist nicht Ihr Anschluss');
      final port = k['port_id'];
      final ort = '${k['ort'] ?? ''}'.trim();
      if (port == null && ort.isEmpty) return _nein(400, 'Dose aus der Liste wählen oder den Ort beschreiben');
      if (port != null && ort.isNotEmpty) return _nein(400, 'Entweder eine Dose aus der Liste wählen oder den Ort beschreiben – nicht beides');
      final p = port == null ? null : ports.where((x) => x['id'] == port).firstOrNull;
      if (port != null && p == null) return _nein(400, 'Diesen allgemeinen Anschluss gibt es nicht (mehr)');
      final mac = '${k['mac'] ?? ''}';
      if (!RegExp(r'^[0-9a-f]{2}(:[0-9a-f]{2}){5}$').hasMatch(mac)) return _nein(400, 'Keine gültige MAC-Adresse');
      final bez = '${k['bezeichnung'] ?? ''}'.trim();
      if (bez.isEmpty) return _nein(400, 'Bezeichnung fehlt oder ist ungültig (höchstens 80 Zeichen)');
      final ip = '${k['ip'] ?? ''}';
      if (!ip.startsWith('100.64.99.')) return _nein(400, 'Die Adresse liegt nicht im Block Ihrer Wohnung');
      final offen = antraege.where((a) => a['status'] == 'beantragt' || a['status'] == 'aktiv').toList();
      if (offen.any((a) => a['mac'] == mac)) return _nein(409, 'Für dieses Gerät gibt es schon einen offenen oder aktiven Antrag');
      if (offen.any((a) => a['ip'] == ip)) return _nein(409, 'Diese Adresse ist schon in einem anderen Antrag vorgesehen');
      if (offen.length >= hoechstens) return _nein(409, 'Je Anschluss höchstens $hoechstens Geräte an allgemeinen Anschlüssen');
      final neu = <String, dynamic>{
        'id': _naechstes++, 'subscriber_id': 1, 'port_id': port, 'port_bezeichnung': p?['bezeichnung'], 'ort': port == null ? ort : null,
        'mac': mac, 'bezeichnung': bez, 'ip': ip, 'status': 'beantragt', 'ablehnung_grund': null,
      };
      antraege.insert(0, neu);
      return (status: 200, json: neu);
    }
    final weg = RegExp(r'^/api/isp/allgemeine-ports/me/(\d+)$').firstMatch(pfad);
    if (methode == 'DELETE' && weg != null) {
      final a = antraege.where((x) => '${x['id']}' == weg.group(1)).firstOrNull;
      if (a == null) return _nein(404, 'Antrag nicht gefunden');
      if (a['status'] == 'aktiv') {
        // zurueckgeben: Reservierung geloest, der Eintrag bleibt als «beendet» stehen
        a['status'] = 'entzogen';
        a['ablehnung_grund'] = 'Vom Bewohner zurückgegeben';
      } else {
        antraege.remove(a);
      }
      return (status: 200, json: {'ok': true});
    }
    return null;
  }
}
