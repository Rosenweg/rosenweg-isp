// SPDX-License-Identifier: GPL-3.0-or-later
//
// Netze und Geräte an der Wohnungsdose (Website #510–#513, Plan «Netze an der Dose»): welche eigenen
// Netze liegen ungetaggt oder getaggt an, und welche Geräte dürfen ohne feste Adresse an die Dose.
// Bewohner und Technik haben je eigene Wege zum Server ([DoseApi], `technik`); die Regeln prüft er.
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';

String? _t(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

int? _z(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

List<Map<String, dynamic>> _objekte(Object? v) => [
      if (v is List)
        for (final e in v)
          if (e is Map<String, dynamic>) e,
    ];

/// Wie ein Netz an der Dose liegt.
enum DoseLage {
  ungetaggt('Ohne Kennzeichnung (ungetaggt)'),
  getaggt('Mit Kennzeichnung (getaggt)'),
  aus('Nicht an dieser Dose');

  const DoseLage(this.text);
  final String text;

  static DoseLage? von(Object? v) => DoseLage.values.where((x) => x.name == v).firstOrNull;
}

/// Ein Netz, das an der Dose liegt oder liegen darf.
class DoseNetz {
  const DoseNetz({required this.id, required this.art, required this.name, this.vlan, this.adressen = false, this.lage});

  /// 'haus' oder die Nummer des eigenen Netzes – so, wie der Server es zurückerwartet.
  final Object id;

  /// 'haus' | 'eigen' | 'fremd' (von der Technik gelegt; Name und VLAN nennt der Server nicht)
  final String art;
  final String name;
  final int? vlan;

  /// Vergibt der Rosenweg in diesem Netz Adressen?
  final bool adressen;

  /// null: die Wahl ruht an dieser Dose, der Server behauptet keine Lage.
  final DoseLage? lage;

  bool get haus => art == 'haus';
  bool get fremd => art == 'fremd';

  static DoseNetz? aus(Map<String, dynamic> j) {
    final id = j['id'] == 'haus' ? 'haus' : _z(j['id']);
    if (id == null) return null;
    return DoseNetz(id: id, art: _t(j['art']) ?? '', name: _t(j['name']) ?? 'Netz', vlan: _z(j['vlan']), adressen: j['adressen'] == true, lage: DoseLage.von(j['lage']));
  }
}

/// Laufende Probe: ohne Bestätigung stellt der Server die Dose von selbst zurück.
class DoseProbe {
  const DoseProbe({required this.restSekunden, this.rueckweg = false, this.versuche, this.fehler, this.naechsterSekunden, this.soll});
  final int restSekunden;

  /// Das Zurückstellen läuft schon (oder hängt); bestätigen geht nicht mehr.
  final bool rueckweg;

  /// Nur für die Technik, wenn das Zurückstellen hängt.
  final int? versuche;
  final String? fehler;
  final int? naechsterSekunden;

  /// «ungetaggt «Hausnetz» (VLAN 99), getaggt keines»
  final String? soll;

  static DoseProbe? aus(Object? j) => j is! Map
      ? null
      : DoseProbe(
          restSekunden: _z(j['rest_sekunden']) ?? 0,
          rueckweg: j['rueckweg'] == true,
          versuche: _z(j['versuche']),
          fehler: _t(j['fehler']),
          naechsterSekunden: _z(j['naechster_sekunden']),
          soll: _t(j['soll']),
        );
}

/// Netze an einer Dose, wie der Server sie dieser Person zeigt.
class DoseNetze {
  const DoseNetze({this.anzeigen = false, this.aenderbar = false, this.grund, this.netze = const [], this.ohneUngetaggtMoeglich = false, this.probe, this.zurueckgestelltAm});

  /// Der Abschnitt erscheint erst mit einem eigenen laufenden Netz.
  final bool anzeigen;
  final bool aenderbar;

  /// Warum sich hier nichts ändern lässt (Satz des Servers).
  final String? grund;
  final List<DoseNetz> netze;
  final bool ohneUngetaggtMoeglich;
  final DoseProbe? probe;
  final DateTime? zurueckgestelltAm;

  factory DoseNetze.aus(Map<String, dynamic> j) => DoseNetze(
        anzeigen: j['anzeigen'] == true,
        aenderbar: j['aenderbar'] == true,
        grund: _t(j['grund']),
        netze: [for (final n in _objekte(j['netze'])) ?DoseNetz.aus(n)],
        ohneUngetaggtMoeglich: j['ohne_ungetaggt_moeglich'] == true,
        probe: DoseProbe.aus(j['probe']),
        zurueckgestelltAm: DateTime.tryParse('${j['zurueckgestellt_am'] ?? ''}')?.toLocal(),
      );

  Map<Object, DoseLage> get lagen => {for (final n in netze) n.id: n.lage ?? DoseLage.aus};
}

/// Stellt ein Netz um; höchstens eines liegt ungetaggt: das bisherige bleibt dann getaggt an der Dose.
Map<Object, DoseLage> doseUmstellen(Map<Object, DoseLage> lagen, Object id, DoseLage neu) => {
      for (final e in lagen.entries)
        e.key: e.key == id ? neu : (neu == DoseLage.ungetaggt && e.value == DoseLage.ungetaggt ? DoseLage.getaggt : e.value),
    };

/// Körper der Anfrage aus den Lagen: `{ungetaggt: 'haus'|Nr|null, getaggt: […]}`.
Map<String, dynamic> doseWahl(Map<Object, DoseLage> lagen) => {
      'ungetaggt': lagen.entries.where((e) => e.value == DoseLage.ungetaggt).firstOrNull?.key,
      'getaggt': [for (final e in lagen.entries) if (e.value == DoseLage.getaggt) e.key],
    };

/// Der Server will den Wechsel des ungetaggten Netzes zuerst bestätigt haben.
class DoseWechselFrage implements Exception {
  const DoseWechselFrage(this.text);
  final String text;
}

/// Der Ausweg der Technik verlangt, dass der Port vorher in UniFi geprüft ist.
class DosePortPruefen implements Exception {
  const DosePortPruefen(this.text);
  final String text;
}

/// Gerät, das ohne feste Adresse an die Dose darf.
class DoseGeraet {
  const DoseGeraet({required this.id, required this.mac, required this.bezeichnung});
  final int id;
  final String mac;
  final String bezeichnung;
}

class DoseGeraete {
  const DoseGeraete({this.geraete = const [], this.hoechstens = 32, this.eingetragen = 0});
  final List<DoseGeraet> geraete;
  final int hoechstens;

  /// Alle Geräte auf der Liste der Dose, auch die mit fester Adresse. 0: die Dose lässt jedes Gerät zu.
  final int eingetragen;

  bool get voll => eingetragen >= hoechstens;

  factory DoseGeraete.aus(Map<String, dynamic> j) => DoseGeraete(
        geraete: [
          for (final g in _objekte(j['geraete']))
            if (_z(g['id']) != null) DoseGeraet(id: _z(g['id'])!, mac: _t(g['mac']) ?? '?', bezeichnung: _t(g['bezeichnung']) ?? 'Gerät'),
        ],
        hoechstens: _z(j['hoechstens']) ?? 32,
        eingetragen: _z(j['eingetragen']) ?? 0,
      );
}

/// Was der Server nach dem Eintragen oder Entfernen eines Geräts dazu sagt (Sätze für Menschen).
class DoseMeldung {
  const DoseMeldung({this.hinweise = const [], this.warnung});

  /// `sperre_text` («Ab jetzt lässt diese Dose nur noch …») und `hinweis`
  final List<String> hinweise;
  final String? warnung;

  factory DoseMeldung.aus(Object? j) => j is! Map ? const DoseMeldung() : DoseMeldung(hinweise: [?_t(j['sperre_text']), ?_t(j['hinweis'])], warnung: _t(j['warnung']));

  bool get leer => hinweise.isEmpty && warnung == null;
}

extension DoseApi on IspApi {
  String _pfad(int id, bool technik) => '/api/isp/subscribers/${technik ? '' : 'me/'}$id';

  /// null: der Server kennt die Funktion (noch) nicht.
  Future<DoseNetze?> doseNetze(int id, {bool technik = false}) async {
    try {
      return DoseNetze.aus(await api.objekt('${_pfad(id, technik)}/dose-netze'));
    } on ApiFehler catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  /// Wirft [DoseWechselFrage], wenn das ungetaggte Netz wechselt und [wechselOk] fehlt.
  Future<DoseNetze> doseNetzeSetzen(int id, Map<Object, DoseLage> lagen, {bool technik = false, bool wechselOk = false}) async {
    try {
      return _sicht(await api.put('${_pfad(id, technik)}/dose-netze', {...doseWahl(lagen), if (wechselOk) 'wechsel_ok': true}));
    } on ApiFehler catch (e) {
      if (e.feld('code') == 'wechsel_bestaetigen') throw DoseWechselFrage(e.text);
      rethrow;
    }
  }

  Future<DoseNetze> doseBestaetigen(int id, {bool technik = false}) async => _sicht(await api.post('${_pfad(id, technik)}/dose-netze/bestaetigen'));

  /// Während der Probe: sofort auf den Stand davor; sonst liegt danach wieder das Hausnetz ungetaggt an.
  Future<DoseNetze> doseZurueck(int id, {bool technik = false}) async => _sicht(await api.post('${_pfad(id, technik)}/dose-netze/zurueck'));

  /// Nur Technik: hängendes Zurückstellen beenden, ohne den Port anzufassen. Ohne [geprueft] wirft
  /// der Aufruf [DosePortPruefen] mit dem, was am Port eingestellt sein muss.
  Future<DoseNetze> doseAufgeben(int id, {bool geprueft = false}) async {
    try {
      return _sicht(await api.post('${_pfad(id, true)}/dose-netze/aufgeben', {if (geprueft) 'port_geprueft': true}));
    } on ApiFehler catch (e) {
      if (e.feld('code') == 'port_pruefen') throw DosePortPruefen(e.text);
      rethrow;
    }
  }

  DoseNetze _sicht(Object? j) => DoseNetze.aus(j is Map<String, dynamic> ? j : const {});

  /// null: der Server kennt die Funktion (noch) nicht.
  Future<DoseGeraete?> doseGeraete(int id, {bool technik = false}) async {
    try {
      return DoseGeraete.aus(await api.objekt('${_pfad(id, technik)}/geraete'));
    } on ApiFehler catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  Future<DoseMeldung> doseGeraetEintragen(int id, {required String mac, required String bezeichnung, bool technik = false}) async =>
      DoseMeldung.aus(await api.post('${_pfad(id, technik)}/geraete', {'mac': mac, 'bezeichnung': bezeichnung}));

  Future<DoseMeldung> doseGeraetEntfernen(int id, int geraet, {bool technik = false}) async => DoseMeldung.aus(await api.delete('${_pfad(id, technik)}/geraete/$geraet'));
}
