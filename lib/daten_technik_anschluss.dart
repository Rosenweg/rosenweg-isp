// SPDX-License-Identifier: GPL-3.0-or-later
//
// Technik-Sicht (wie isp-admin.html), Teil 8b: Anschluesse (Reiter «Erschliessung») und
// Fix-IPs. Nur fuer Technik und Praesident; ob jemand darf, entscheidet allein der Server.
// Die App haelt davon nichts fest.
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';
import 'daten_dose.dart';

String? _t(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

int? _z(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

double? _k(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

List<Map<String, dynamic>> _objekte(Object? v) => [
      if (v is List)
        for (final e in v)
          if (e is Map<String, dynamic>) e,
    ];

/// Live-Zustand eines Anschlusses aus UniFi (Port, MAC, IP gegen das Soll).
class TkLive {
  const TkLive({required this.state, this.portUp, this.mac, this.macOk, this.ip, this.ipOk, this.macFilter = false, this.dot1x});
  final String state;
  final bool? portUp;
  final String? mac;
  final bool? macOk;
  final String? ip;
  final bool? ipOk;
  final bool macFilter;
  final String? dot1x;

  /// null: der Server hat nicht geprueft (kein Port, UniFi nicht erreichbar, MikroTik).
  static TkLive? aus(Object? j) {
    if (j is! Map || j['checked'] != true) return null;
    return TkLive(
      state: _t(j['state']) ?? '',
      portUp: j['port_up'] is bool ? j['port_up'] as bool : null,
      mac: _t(j['connected_mac']),
      macOk: j['mac_ok'] is bool ? j['mac_ok'] as bool : null,
      ip: _t(j['ip_actual']),
      ipOk: j['ip_ok'] is bool ? j['ip_ok'] as bool : null,
      macFilter: j['mac_filter'] == true,
      dot1x: _t(j['dot1x_ctrl']),
    );
  }

  String get text => switch (state) {
        'ok' => 'aktiv',
        'no_device' => 'kein Gerät',
        'wrong_mac' => 'falsche MAC',
        'no_ip' => 'Gerät, keine IP',
        'ip_mismatch' => 'IP abweichend',
        'blocked_dot1x' => '802.1X blockiert',
        'switch_not_found' => 'Switch fehlt',
        'port_not_found' => 'Port fehlt',
        _ => state,
      };

  StatusArt get art => switch (state) {
        'ok' => StatusArt.gut,
        'wrong_mac' || 'blocked_dot1x' => StatusArt.schlecht,
        'no_ip' || 'ip_mismatch' => StatusArt.warn,
        _ => StatusArt.grau,
      };

  /// «Port up · MAC aa:… ✓ · IP 100.64.… (≠Soll)» – im Web der Tooltip, hier eine Zeile.
  String get details => [
        if (portUp != null) 'Port ${portUp! ? 'verbunden' : 'ohne Verbindung'}',
        if (mac != null) 'MAC $mac${macOk == false ? ' (≠Soll)' : macOk == true ? ' (stimmt)' : ''}',
        if (ip != null) 'IP $ip${ipOk == false ? ' (≠Soll)' : ipOk == true ? ' (stimmt)' : ''}',
        if (macFilter) 'MAC-Filter aktiv',
        if (dot1x != null && dot1x != 'force_authorized') '802.1X=$dot1x',
      ].join(' · ');
}

/// Anschluss, wie ihn die Technik sieht (GET /api/isp/subscribers).
class TkAnschluss {
  const TkAnschluss({
    this.id,
    this.wohnungId,
    this.wohnung,
    this.stweg,
    this.status = 'geplant',
    this.typ,
    this.switchName,
    this.switchPort,
    this.vlan,
    this.portProfil,
    this.down,
    this.up,
    this.eigenleistung,
    this.eigenleistungDatum,
    this.mac,
    this.fixeIp,
    this.gastnetz = false,
    this.doseFest = false,
    this.notizen,
    this.live,
  });

  /// null = noch nicht angelegt (Formular «Neuen Anschluss erfassen»).
  final int? id;
  final int? wohnungId;
  final String? wohnung;
  final String? stweg;

  /// Soll-Status (von Hand): 'geplant' | 'aktiv' | 'inaktiv' | 'gekuendigt'
  final String status;
  final String? typ;
  final String? switchName;
  final String? switchPort;
  final int? vlan;
  final String? portProfil;
  final int? down;
  final int? up;
  final double? eigenleistung;

  /// JJJJ-MM-TT
  final String? eigenleistungDatum;

  /// Alt, nur fuer Anschluesse ohne Adressblock: sperrt die Dose auf diese MAC.
  final String? mac;
  final String? fixeIp;
  final bool gastnetz;

  /// Die Technik hat die Netze an der Dose fest eingestellt: Bewohner ändern sie nicht.
  final bool doseFest;
  final String? notizen;
  final TkLive? live;

  factory TkAnschluss.aus(Map<String, dynamic> j) {
    final d = _t(j['eigenleistung_datum']);
    return TkAnschluss(
      id: _z(j['id']),
      wohnungId: _z(j['wohnung_id']),
      wohnung: _t(j['wohnung_bezeichnung']),
      stweg: _t(j['stweg']),
      status: _t(j['status']) ?? 'geplant',
      typ: _t(j['anschluss_typ']),
      switchName: _t(j['switch_name']),
      switchPort: _t(j['switch_port']),
      vlan: _z(j['vlan']),
      portProfil: _t(j['port_profile_id']),
      down: _z(j['bandbreite_down_mbps']),
      up: _z(j['bandbreite_up_mbps']),
      eigenleistung: _k(j['eigenleistung_chf']),
      eigenleistungDatum: d == null ? null : (d.length > 10 ? d.substring(0, 10) : d),
      mac: _t(j['mac_dot1x']),
      fixeIp: _t(j['fixed_ip']),
      gastnetz: j['gastnetz'] == true,
      doseFest: j['dose_fest'] == true,
      notizen: _t(j['notizen']),
      live: TkLive.aus(j['live']),
    );
  }

  StatusArt get statusArt => switch (status) {
        'aktiv' => StatusArt.gut,
        'geplant' => StatusArt.warn,
        _ => StatusArt.grau,
      };

  /// «sw-haus9 :12»
  String get ort => '${switchName ?? '—'}${switchPort != null ? ' :$switchPort' : ''}';

  /// «1000↓ 1000↑»
  String get bandbreite => [if (down != null && down != 0) 'Down $down', if (up != null && up != 0) 'Up $up'].join(' ');
}

/// Statuswerte und Typen des Formulars, in der Reihenfolge des Web.
const tkAnschlussStatus = ['geplant', 'aktiv', 'inaktiv', 'gekuendigt'];
const tkAnschlussTypen = ['glasfaser', 'lan', 'wlan-only', 'tv-only'];

/// Wohnung (Objekt) fuer die Auswahl im Formular.
class TkWohnung {
  const TkWohnung({required this.id, required this.bezeichnung, this.stweg});
  final int id;
  final String bezeichnung;
  final String? stweg;

  String get titel => 'STWEG ${stweg ?? '?'} · $bezeichnung';
}

/// Port eines Switches (UniFi: Nummer; MikroTik: Name des Interface).
class TkSwitchPort {
  const TkSwitchPort({required this.idx, required this.titel, this.uplink = false});
  final String idx;
  final String titel;

  /// MikroTik: der Uplink ist nicht waehlbar.
  final bool uplink;

  factory TkSwitchPort.aus(Map<String, dynamic> p, {required bool routeros}) {
    final idx = '${p['idx'] ?? ''}';
    final name = _t(p['name']) ?? idx;
    if (!routeros) return TkSwitchPort(idx: idx, titel: '$idx: $name${_t(p['media']) != null ? ' [${p['media']}]' : ''}');
    // MikroTik: Name, Kommentar, Zustand und die VLAN-Interfaces des Ports mit ihrer Bridge
    final uplink = p['uplink'] == true;
    final vlans = [for (final v in _objekte(p['vlans'])) '${v['vlan']}›${_t(v['bridge']) ?? 'keine Bridge'}${v['juro'] == true ? ' (Juro)' : ''}'];
    return TkSwitchPort(
      idx: idx,
      uplink: uplink,
      titel: '$name${_t(p['comment']) != null ? ' · ${p['comment']}' : ''}${uplink ? ' (Uplink)' : ''}'
          '${p['running'] == true ? ' [aktiv${_t(p['speed']) != null ? ' ${p['speed']}' : ''}]' : ''}'
          '${vlans.isEmpty ? '' : ' — ${vlans.join(', ')}'}',
    );
  }
}

class TkSwitch {
  const TkSwitch({required this.name, this.modell, this.routeros = false, this.fehler = false, this.ports = const []});
  final String name;
  final String? modell;
  final bool routeros;

  /// Der Switch war beim Abfragen nicht erreichbar.
  final bool fehler;
  final List<TkSwitchPort> ports;

  factory TkSwitch.aus(Map<String, dynamic> j) {
    final routeros = j['typ'] == 'routeros';
    return TkSwitch(
      name: _t(j['name']) ?? '',
      modell: _t(j['model']),
      routeros: routeros,
      fehler: j['fehler'] != null && j['fehler'] != false,
      ports: [for (final p in _objekte(j['ports'])) TkSwitchPort.aus(p, routeros: routeros)],
    );
  }

  String get titel => '$name (${modell ?? '?'})${routeros ? ' (MikroTik)' : ''}${fehler ? ' – nicht erreichbar' : ''}';
}

/// Auswahl «VLAN» im Formular: ein VLAN-Tag ('vlan:99') oder ein Port-Profil ('profile:…').
class TkVlanWahl {
  const TkVlanWahl({required this.wert, required this.titel});
  final String wert;
  final String titel;
}

/// Switches, VLANs und Port-Profile aus UniFi/MikroTik (GET /api/isp/unifi-options).
class TkUnifiOptionen {
  const TkUnifiOptionen({this.switches = const [], this.vlans = const []});
  final List<TkSwitch> switches;
  final List<TkVlanWahl> vlans;

  factory TkUnifiOptionen.aus(Map<String, dynamic> j) => TkUnifiOptionen(
        switches: [for (final s in _objekte(j['switches'])) if (_t(s['name']) != null) TkSwitch.aus(s)],
        vlans: [
          for (final v in _objekte(j['vlans'])) TkVlanWahl(wert: 'vlan:${v['vlan']}', titel: 'VLAN ${v['vlan']} — ${v['name'] ?? ''}'),
          for (final p in _objekte(j['port_profiles'])) TkVlanWahl(wert: 'profile:${p['id']}', titel: 'Port-Profil: ${p['name'] ?? p['id']}'),
        ],
      );
}

/// Ergebnis des Abgleichs mit UniFi nach dem Speichern.
class TkUnifiSync {
  const TkUnifiSync({this.ok = true, this.fehler = const []});
  final bool ok;

  /// «port_config: …» je Schritt, der nicht ging.
  final List<String> fehler;

  factory TkUnifiSync.aus(Object? j) {
    if (j is! Map) return const TkUnifiSync();
    return TkUnifiSync(ok: j['ok'] != false, fehler: [for (final e in _objekte(j['errors'])) '${e['step'] ?? '?'}: ${e['error'] ?? ''}']);
  }
}

/// Fest vergebene Adresse (GET /api/isp/fixed-ips).
class TkFixIp {
  const TkFixIp({required this.id, required this.ip, required this.typ, this.wohnung, this.stweg, this.service, this.hostname, this.zweck});
  final int id;
  final String ip;
  final String typ;
  final String? wohnung;
  final String? stweg;
  final String? service;
  final String? hostname;
  final String? zweck;

  factory TkFixIp.aus(Map<String, dynamic> j) => TkFixIp(
        id: _z(j['id']) ?? 0,
        ip: _t(j['ip_address']) ?? '',
        typ: _t(j['ip_typ']) ?? '',
        wohnung: _t(j['wohnung_bezeichnung']),
        stweg: _t(j['stweg']),
        service: _t(j['service_name']),
        hostname: _t(j['hostname']),
        zweck: _t(j['zweck']),
      );

  /// «9.3.1 (STWEG RW9)» oder «Service: pmg»
  String get zugeordnet => wohnung != null ? '$wohnung (STWEG ${stweg ?? '?'})' : (service != null ? 'Dienst: $service' : '—');
}

/// Typen einer Fix-IP mit ihrer Beschriftung, in der Reihenfolge des Web.
const tkFixIpTypen = {'lan': 'lan (intern)', 'public_v4': 'public_v4', 'public_v6': 'public_v6', 'mgmt': 'mgmt'};

extension TechnikAnschlussApi on IspApi {
  Future<List<TkAnschluss>> tkAnschluesse() async {
    final j = await api.objekt('/api/isp/subscribers');
    return [for (final s in _objekte(j['subscribers'])) TkAnschluss.aus(s)];
  }

  Future<List<TkWohnung>> tkWohnungen() async {
    final j = await api.objekt('/api/isp/wohnungen-options');
    return [
      for (final w in _objekte(j['wohnungen']))
        if (_z(w['id']) != null) TkWohnung(id: _z(w['id'])!, bezeichnung: _t(w['bezeichnung']) ?? '?', stweg: _t(w['stweg'])),
    ];
  }

  Future<TkUnifiOptionen> tkUnifiOptionen() async => TkUnifiOptionen.aus(await api.objekt('/api/isp/unifi-options'));

  /// Anlegen ([id] null) oder aendern. Der Server gleicht danach den Switch-Port mit UniFi ab;
  /// geht das bei Status «aktiv» nicht, setzt er den Anschluss auf «geplant» zurueck.
  Future<TkUnifiSync> tkAnschlussSpeichern(int? id, Map<String, dynamic> felder) async {
    final j = id == null ? await api.post('/api/isp/subscribers', felder) : await api.put('/api/isp/subscribers/$id', felder);
    return TkUnifiSync.aus(j is Map ? j['unifi_sync'] : null);
  }

  /// Der Server verweigert es, solange aktive IPv6-Praefixe oder Geraete an allgemeinen Ports daran haengen.
  Future<void> tkAnschlussLoeschen(int id) => api.delete('/api/isp/subscribers/$id');

  /// Adressblock des Anschlusses wie in «Mein Zugang»; null, wenn der Server keinen Anschluss liefert.
  Future<Anschluss?> tkAdressblock(int id) async {
    final a = (await api.objekt('/api/isp/subscribers/$id/adressblock'))['anschluss'];
    return a is Map<String, dynamic> ? Anschluss.aus(a) : null;
  }

  Future<DoseMeldung> tkReservieren(int id, {required String ip, required String mac, required String bezeichnung}) async =>
      DoseMeldung.aus(await api.post('/api/isp/subscribers/$id/reservierungen', {'ip': ip, 'mac': mac, 'bezeichnung': bezeichnung}));

  Future<DoseMeldung> tkReservierungLoesen(int id, int reservierung) async => DoseMeldung.aus(await api.delete('/api/isp/subscribers/$id/reservierungen/$reservierung'));

  Future<List<TkFixIp>> tkFixIps() async {
    final j = await api.objekt('/api/isp/fixed-ips');
    return [for (final f in _objekte(j['fixed_ips'])) TkFixIp.aus(f)];
  }

  Future<void> tkFixIpAnlegen(Map<String, dynamic> felder) => api.post('/api/isp/fixed-ips', felder);

  Future<void> tkFixIpLoeschen(int id) => api.delete('/api/isp/fixed-ips/$id');
}
