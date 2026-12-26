// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Netze und Geräte an der Dose des Anschlusses 1, wie der Server sie führt (erfundene Daten):
/// die Wege der Bewohner (`/subscribers/me/1/…`) und der Technik (`/subscribers/1/…`) sehen dasselbe.
class DoseAttrappe {
  /// Uhr der Probe; Tests stellen daran.
  DateTime Function() jetzt = DateTime.now;

  /// Netze, die die Technik an die Dose gelegt hat und die Bewohner nur ohne Namen sehen (Tests).
  final fremde = <Map<String, dynamic>>[];

  /// Grund, warum sich an der Dose nichts ändern lässt (Tests): Satz des Servers.
  String? grund;

  /// Das Zurückstellen scheitert (Tests).
  bool rueckwegHaengt = false;

  Object? ungetaggt = 'haus';
  var getaggt = <Object>[];
  (Object?, List<Object>)? vorher;
  DateTime? bis;
  bool rueckweg = false;
  DateTime? zurueckgestellt;

  var _naechstes = 32;
  final geraete = <Map<String, dynamic>>[
    {'id': 31, 'mac': 'b8:27:eb:10:20:41', 'bezeichnung': 'Messgerät Werkstatt'},
  ];

  static final _muster = RegExp(r'^/api/isp/subscribers/(me/)?(\d+)/(dose-netze|geraete)(?:/(\w+))?$');

  List<Map<String, dynamic>> _netze(List<Map<String, dynamic>> antraege, bool technik) => [
        {'id': 'haus', 'art': 'haus', 'name': 'Hausnetz', 'vlan': 99, 'adressen': true},
        for (final v in antraege)
          if (v['status'] == 'deployed' && v['wohnung_id'] == 3) {'id': v['id'], 'art': 'eigen', 'name': v['gewuenschter_name'], 'vlan': v['vlan_id'], 'adressen': v['kind'] == 'subnet'},
        for (final f in fremde)
          if (technik) f else if (_lage(f['id'] as Object) != 'aus') {'id': f['id'], 'art': 'fremd', 'name': 'Ein weiteres Netz', 'vlan': null},
      ];

  String _lage(Object id) => ungetaggt == id ? 'ungetaggt' : (getaggt.contains(id) ? 'getaggt' : 'aus');

  void _zurueckstellen() {
    final (u, g) = vorher!;
    ungetaggt = u;
    getaggt = g;
    rueckweg = rueckwegHaengt;
    if (!rueckweg) {
      vorher = null;
      bis = null;
      zurueckgestellt = jetzt();
    }
  }

  Map<String, dynamic> _sicht(List<Map<String, dynamic>> netze, bool technik) => {
        'anzeigen': netze.length > 1,
        'aenderbar': netze.length > 1 && grund == null,
        'grund': ?grund,
        'netze': [for (final n in netze) {...n, 'lage': _lage(n['id'] as Object)}],
        'gastnetz': false,
        'ohne_ungetaggt_moeglich': false,
        'probe': vorher == null
            ? null
            : {
                'rest_sekunden': rueckweg ? 0 : bis!.difference(jetzt()).inSeconds.clamp(0, 300),
                'rueckweg': rueckweg,
                if (technik && rueckweg) ...{'versuche': 12, 'fehler': 'Switch "sw-haus9" antwortet nicht', 'naechster_sekunden': 1500, 'soll': 'ungetaggt «Hausnetz» (VLAN 99), getaggt keines'},
              },
        'zurueckgestellt_am': zurueckgestellt?.toUtc().toIso8601String(),
      };

  static ApiAntwort _nein(int status, String text, [String? code]) => (status: status, json: {'error': text, 'code': ?code});

  /// Antwort oder null (anderer Pfad). [sonstEingetragen]: Geräte mit fester Adresse und die MAC am Anschluss.
  ApiAntwort? anfrage(String methode, String pfad, Map k, {required bool darf, required List<Map<String, dynamic>> antraege, required int sonstEingetragen}) {
    final m = _muster.firstMatch(pfad);
    if (m == null) return null;
    final technik = m.group(1) == null;
    if (technik && !darf) return _nein(403, 'Nur Technik/Präsident');
    final eigen = m.group(2) == '1';
    if (!technik && !eigen) return _nein(403, 'Das ist nicht Ihr Anschluss.');
    if (m.group(3) == 'geraete') return _geraete(methode, m.group(4), k, eigen: eigen, sonst: sonstEingetragen);
    if (!eigen) return methode == 'GET' ? (status: 200, json: {'anzeigen': false, 'aenderbar': false, 'netze': <Object>[]}) : _nein(409, 'An diesem Anschluss läuft kein eigenes Netz.');
    if (vorher != null && !rueckweg && !bis!.isAfter(jetzt())) _zurueckstellen();
    final netze = _netze(antraege, technik);
    ApiAntwort ok() => (status: 200, json: {'ok': true, ..._sicht(_netze(antraege, technik), technik)});
    switch ('$methode ${m.group(4) ?? ''}') {
      case 'GET ':
        return (status: 200, json: _sicht(netze, technik));
      case 'PUT ':
        if (grund != null) return _nein(409, grund!);
        if (vorher != null) return _nein(409, 'An dieser Dose läuft noch ein Wechsel. Bitte bestätigen Sie ihn zuerst oder stellen Sie die Dose zurück.', 'probe_laeuft');
        final u = k['ungetaggt'];
        final g = [for (final x in k['getaggt'] as List) x as Object];
        final da = {for (final n in netze) n['id']};
        if (![?u, ...g].every(da.contains)) return _nein(409, 'Eines dieser Netze gehört nicht zu diesem Anschluss, läuft noch nicht oder ist nicht für Sie eingetragen.');
        if (u == null) return _nein(409, 'Eine Dose ganz ohne ungetaggtes Netz ist hier noch nicht möglich.', 'ohne_ungetaggt');
        final wechsel = u != ungetaggt;
        if (wechsel && k['wechsel_ok'] != true) {
          final name = netze.firstWhere((n) => n['id'] == u)['name'];
          return _nein(
              409,
              'Geräte, die direkt an dieser Dose hängen, wechseln ins Netz «$name» und bekommen eine neue Adresse. '
              'Bestätigen Sie den Wechsel innert 5 Minuten – sonst stellen wir die Dose von selbst zurück.',
              'wechsel_bestaetigen');
        }
        if (wechsel) {
          vorher = (ungetaggt, getaggt);
          bis = jetzt().add(const Duration(minutes: 5));
        }
        ungetaggt = u;
        getaggt = g;
        zurueckgestellt = null;
        return ok();
      case 'POST bestaetigen':
        if (vorher == null || rueckweg) return _nein(409, 'Es läuft kein Wechsel mehr. Die Frist ist abgelaufen oder der Wechsel ist schon erledigt.', 'keine_probe');
        vorher = null;
        bis = null;
        return ok();
      case 'POST zurueck':
        if (vorher != null) {
          _zurueckstellen();
          if (rueckweg) return _nein(502, 'Der Switch hat das Zurückstellen noch nicht angenommen. Wir versuchen es von selbst erneut.');
        } else {
          getaggt = [for (final x in getaggt) if (x != 'haus') x];
          ungetaggt = 'haus';
        }
        return ok();
      case 'POST aufgeben' when technik:
        if (!rueckweg) return _nein(409, 'An dieser Dose hängt kein Zurückstellen.', 'kein_rueckweg');
        if (k['port_geprueft'] != true) {
          return _nein(409, 'Bitte stellen Sie den Port zuerst in UniFi ein: ungetaggt «Hausnetz» (VLAN 99), getaggt keines. Bestätigen Sie danach, dass Sie ihn geprüft haben.', 'port_pruefen');
        }
        rueckweg = false;
        vorher = null;
        bis = null;
        return ok();
    }
    return _nein(404, 'Nicht gefunden');
  }

  ApiAntwort _geraete(String methode, String? gid, Map k, {required bool eigen, required int sonst}) {
    final liste = eigen ? geraete : <Map<String, dynamic>>[];
    final anzahl = eigen ? sonst + liste.length : 0;
    if (methode == 'GET') return (status: 200, json: {'geraete': liste, 'hoechstens': 32, 'eingetragen': anzahl});
    if (!eigen) return _nein(409, 'Dieser Anschluss hat noch keinen Switch-Port. Bitte melden Sie sich bei der Technik.');
    if (methode == 'POST') {
      final mac = '${k['mac'] ?? ''}'.toLowerCase();
      if (liste.any((g) => g['mac'] == mac)) return _nein(409, 'Dieses Gerät ist an diesem Anschluss schon eingetragen.');
      liste.add({'id': _naechstes++, 'mac': mac, 'bezeichnung': k['bezeichnung']});
      return (status: 200, json: {'ok': true, if (anzahl == 0) ...{'sperre_neu': true, 'sperre_text': 'Ab jetzt lässt diese Netzwerkdose nur noch eingetragene Geräte zu.'}});
    }
    final vorherAnzahl = liste.length;
    liste.removeWhere((g) => '${g['id']}' == gid);
    if (liste.length == vorherAnzahl) return _nein(404, 'Dieses Gerät ist an diesem Anschluss nicht eingetragen.');
    return (status: 200, json: {'ok': true, if (anzahl == 1) ...{'sperre_offen': true, 'sperre_text': 'An dieser Netzwerkdose ist kein Gerät mehr eingetragen. Sie lässt jetzt wieder jedes Gerät zu.'}});
  }
}
