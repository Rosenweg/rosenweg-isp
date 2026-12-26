// SPDX-License-Identifier: GPL-3.0-or-later
//
// Technik-Sicht (wie isp-admin.html), Teil 8c: Netzwerk-ANTRAEGE aller (eigene Netze, VLANs).
// Mit ANSCHLUESSEN hat das nichts zu tun. Nur fuer Technik und Praesident; ob jemand darf,
// entscheidet allein der Server.
import 'daten.dart';

String? _t(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

int? _z(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

Map<String, dynamic> _objekt(Object? v) => v is Map<String, dynamic> ? v : const <String, dynamic>{};

List<Map<String, dynamic>> _objekte(Object? v) => [
      if (v is List)
        for (final e in v)
          if (e is Map<String, dynamic>) e,
    ];

/// «RouterOS r9-wohnungen» bzw. «CT 213» (wie routerGeraet im Web).
String tkRouterGeraet(String? art, Object? lxc, String? routerosSwitch) => art == 'routeros' ? 'RouterOS ${routerosSwitch ?? '?'}' : 'CT ${lxc ?? '?'}';

/// Usernetz-Router (GET /api/isp/client-vlan-routers), hier nur fuer die Auswahl.
class TkRouter {
  const TkRouter({required this.id, this.clientVlan, this.art, this.lxc, this.routerosSwitch, this.bezeichnung, this.aktiv = true});
  final int id;
  final int? clientVlan;
  final String? art;
  final int? lxc;
  final String? routerosSwitch;
  final String? bezeichnung;
  final bool aktiv;

  factory TkRouter.aus(Map<String, dynamic> j) => TkRouter(
        id: _z(j['id']) ?? 0,
        clientVlan: _z(j['client_vlan_id']),
        art: _t(j['art']),
        lxc: _z(j['lxc_id']),
        routerosSwitch: _t(j['routeros_switch']),
        bezeichnung: _t(j['bezeichnung']),
        aktiv: j['active'] != false,
      );

  String get geraet => tkRouterGeraet(art, lxc, routerosSwitch);

  /// «Client-VLAN 99 / RouterOS r9-wohnungen — Haus 9»
  String get titel => 'Client-VLAN ${clientVlan ?? '?'} / $geraet${bezeichnung != null ? ' — $bezeichnung' : ''}';
}

/// Netzwerk-Antrag, wie ihn die Technik sieht (GET /api/isp/vlan-requests ohne «nur=meine»).
class TkNetzAntrag {
  const TkNetzAntrag({
    required this.id,
    required this.status,
    this.name,
    this.antragsteller,
    this.mitnutzer = const [],
    this.subnet = false,
    this.vxlan = false,
    this.mitWlan = false,
    this.routerId,
    this.routerBezeichnung,
    this.routerGeraet,
    this.routerClientVlan,
    this.vxlanText,
    this.vrfName,
    this.zweck = '',
    this.wohnung,
    this.stweg,
    this.groesse,
    this.geraete,
    this.internet = false,
    this.vlan,
    this.subnetV4,
    this.dhcpGateway,
    this.dhcpVon,
    this.dhcpBis,
    this.unifiNetz,
    this.hatWlanPasswort = false,
    this.ablehnungGrund,
    this.notizen,
    this.erstellt,
  });
  final int id;

  /// 'pending' | 'approved' | 'deployed' | 'rejected'
  final String status;
  final String? name;
  final String? antragsteller;
  final List<String> mitnutzer;

  /// true: Netz mit Router und DHCP von Rosenweg (kind=subnet); false: nur das VLAN.
  final bool subnet;

  /// Netz haengt in einem VXLAN (Bruecke ohne Gateway/DHCP).
  final bool vxlan;
  final bool mitWlan;
  final int? routerId;
  final String? routerBezeichnung;
  final String? routerGeraet;
  final int? routerClientVlan;
  final String? vxlanText;
  final String? vrfName;
  final String zweck;
  final String? wohnung;
  final String? stweg;
  final String? groesse;
  final int? geraete;
  final bool internet;
  final int? vlan;
  final String? subnetV4;
  final String? dhcpGateway;
  final String? dhcpVon;
  final String? dhcpBis;
  final String? unifiNetz;

  /// Das Passwort selbst steht nicht in der Liste: die Technik holt es einzeln, das wird protokolliert.
  final bool hatWlanPasswort;
  final String? ablehnungGrund;
  final String? notizen;

  /// Zeitpunkt des Antrags (`created_at`, ISO).
  final String? erstellt;

  factory TkNetzAntrag.aus(Map<String, dynamic> j) {
    final router = _z(j['assigned_router_id']);
    return TkNetzAntrag(
      id: _z(j['id']) ?? 0,
      status: _t(j['status']) ?? 'pending',
      name: _t(j['gewuenschter_name']),
      antragsteller: _t(j['antragsteller_email']),
      mitnutzer: [for (final e in (j['mitnutzer_emails'] as List? ?? const [])) if (_t(e) != null) _t(e)!],
      subnet: j['kind'] == 'subnet',
      vxlan: j['art'] == 'vxlan',
      mitWlan: j['with_wlan'] == true,
      routerId: router,
      routerBezeichnung: router == null ? null : (_t(j['router_bezeichnung']) ?? 'Router #$router'),
      routerGeraet: router == null ? null : tkRouterGeraet(_t(j['router_art']), j['router_lxc_id'], _t(j['router_routeros_switch'])),
      routerClientVlan: _z(j['router_client_vlan_id']),
      vxlanText: j['art'] != 'vxlan' ? null : 'VXLAN ${_t(j['vxlan_name']) ?? ''} VNI ${j['vxlan_vni'] ?? '?'} · innen ${j['vxlan_innen'] ?? '?'}'.replaceAll('  ', ' '),
      vrfName: _t(j['vrf_name']),
      zweck: _t(j['zweck']) ?? '',
      wohnung: _t(j['wohnung_bezeichnung']),
      stweg: _t(j['stweg']),
      groesse: _t(j['gewuenschte_groesse']),
      geraete: _z(j['geraete_anzahl']),
      internet: j['internet_zugriff'] == true,
      vlan: _z(j['vlan_id']),
      subnetV4: _t(j['subnet_v4']),
      dhcpGateway: _t(j['dhcp_gateway']),
      dhcpVon: _t(j['dhcp_range_from']),
      dhcpBis: _t(j['dhcp_range_to']),
      unifiNetz: _t(j['unifi_network_id']),
      hatWlanPasswort: j['has_wlan_password'] == true,
      ablehnungGrund: _t(j['ablehnung_grund']),
      notizen: _t(j['notizen_technik']),
      erstellt: _t(j['created_at']),
    );
  }

  String get titel => name ?? 'unbenannt';
  bool get offen => status == 'pending';
  bool get genehmigt => status == 'approved';

  /// Genehmigt oder in Betrieb: provisionieren geht (auch erneut).
  bool get laeuft => status == 'approved' || status == 'deployed';

  /// Angaben wie im Web, eine je Zeile.
  List<String> get angaben => [
        if (wohnung != null) 'Wohnung: $wohnung (STWEG ${stweg ?? '?'})',
        if (groesse != null) 'Grösse: $groesse',
        if (geraete != null && geraete != 0) 'Geräte: $geraete',
        'Internet: ${internet ? 'ja' : 'nein'}',
        if (vlan != null) 'VLAN-ID: $vlan',
        if (subnetV4 != null) 'Subnet: $subnetV4',
        if (dhcpGateway != null) 'DHCP-GW: $dhcpGateway',
        if (unifiNetz != null) 'UniFi-Net: ${unifiNetz!.length > 8 ? unifiNetz!.substring(unifiNetz!.length - 8) : unifiNetz}',
      ];
}

/// Vorbelegung fuer «Genehmigen» (GET …/allocation-preview): VLAN-Vorschlag, Router, Subnetz.
class TkNetzVorschau {
  const TkNetzVorschau({this.vlan, this.routerId, this.cidr, this.gateway, this.dhcpVon, this.dhcpBis, this.fehler, this.hinweis});
  final int? vlan;
  final int? routerId;
  final String? cidr;
  final String? gateway;
  final String? dhcpVon;
  final String? dhcpBis;

  /// Das Subnetz liess sich nicht zuteilen (z. B. Pool erschoepft).
  final String? fehler;

  /// Die vorgeschlagene VLAN-Nummer ist nicht gegen UniFi geprüft (Satz des Servers).
  final String? hinweis;

  factory TkNetzVorschau.aus(Map<String, dynamic> j) {
    final a = _objekt(j['allocation']);
    return TkNetzVorschau(
      vlan: _z(j['suggested_vlan_id']),
      routerId: _z(j['assigned_router_id']),
      cidr: _t(a['cidr']),
      gateway: _t(a['gateway']),
      dhcpVon: _t(a['dhcp_from']),
      dhcpBis: _t(a['dhcp_to']),
      fehler: _t(j['allocation_error']),
      hinweis: _t(j['vlan_hinweis']),
    );
  }
}

/// Ergebnis einer Provisionierung (POST …/provision oder beim Genehmigen eines Netzes mit Router).
class TkProvErgebnis {
  const TkProvErgebnis({this.ok = false, this.schritte = const [], this.fehler = const [], this.hatWlanPasswort = false, this.script});
  final bool ok;

  /// «✓ unifi_network (already_exists) — net=1a2b3c4d»
  final List<String> schritte;

  /// «✗ router_lxc: CT 213 nicht erreichbar»
  final List<String> fehler;
  final bool hatWlanPasswort;

  /// Script fuer den Router-CT, falls von Hand auszufuehren.
  final String? script;

  factory TkProvErgebnis.aus(Object? v) {
    final j = _objekt(v);
    String netz(Object? id) {
      final s = '$id';
      return s.length > 8 ? s.substring(s.length - 8) : s;
    }

    return TkProvErgebnis(
      ok: j['ok'] == true,
      schritte: [
        for (final s in _objekte(j['steps']))
          '${s['ok'] == true ? 'ok' : 'Fehler'}: ${s['step'] ?? '?'}'
              '${_t(s['skipped']) != null ? ' (${s['skipped']})' : ''}'
              '${_t(s['unifi_network_id']) != null ? ' — net=${netz(s['unifi_network_id'])}' : ''}'
              '${s['run_manually'] == true ? ' — von Hand ausführen (Script unten)' : ''}',
      ],
      fehler: [for (final e in _objekte(j['errors'])) 'Fehler: ${e['step'] ?? '?'}: ${e['error'] ?? '?'}'],
      hatWlanPasswort: j['has_wlan_password'] == true,
      script: _t(j['router_lxc_script']),
    );
  }
}

/// Was eine Provisionierung tun wuerde (GET …/provision-plan).
class TkProvPlan {
  const TkProvPlan({this.hindernisse = const [], this.unifiNeu = false, this.ppskNeu = false, this.mitWlan = false, this.router, this.script});

  /// Fehlende Voraussetzungen; leer = es kann losgehen.
  final List<String> hindernisse;
  final bool unifiNeu;
  final bool ppskNeu;
  final bool mitWlan;

  /// «CT 213 (Client-VLAN 139)»; null: kein Router zugewiesen.
  final String? router;
  final String? script;

  factory TkProvPlan.aus(Map<String, dynamic> j) {
    final r = j['router'] is Map<String, dynamic> ? j['router'] as Map<String, dynamic> : null;
    return TkProvPlan(
      hindernisse: [for (final i in (j['issues'] as List? ?? const [])) '$i'],
      unifiNeu: j['unifi_network_will_be_created'] == true,
      ppskNeu: j['ppsk_will_be_added'] == true,
      mitWlan: _objekt(j['request'])['with_wlan'] == true,
      router: r == null ? null : '${tkRouterGeraet(_t(r['art']), r['lxc_id'], _t(r['routeros_switch']))} (Client-VLAN ${r['client_vlan_id'] ?? '?'})',
      script: _t(j['router_lxc_script']),
    );
  }

  String get unifiText => unifiNeu ? '› wird angelegt' : 'bereits vorhanden';
  String get ppskText => ppskNeu ? '› wird hinzugefügt' : (mitWlan ? 'Passwort bereits gesetzt' : 'kein WLAN beantragt');
}

extension TechnikNetzApi on IspApi {
  /// Alle Netzwerk-Antraege (offene zuerst).
  Future<List<TkNetzAntrag>> tkNetzAntraege() async => [for (final v in _objekte((await api.objekt('/api/isp/vlan-requests'))['vlan_requests'])) TkNetzAntrag.aus(v)];

  Future<List<TkRouter>> tkRouter() async => [for (final r in _objekte((await api.objekt('/api/isp/client-vlan-routers'))['client_vlan_routers'])) TkRouter.aus(r)];

  Future<TkNetzVorschau> tkNetzVorschau(int id) async => TkNetzVorschau.aus(await api.objekt('/api/isp/vlan-requests/$id/allocation-preview'));

  /// Genehmigen. Ein Netz mit Router und allen Angaben richtet der Server gleich ein: dann kommt das Ergebnis mit.
  /// `hinweis`: die VLAN-Nummer liess sich nicht gegen UniFi prüfen (Satz des Servers).
  Future<({TkProvErgebnis? ergebnis, String? hinweis})> tkNetzGenehmigen(int id, Map<String, dynamic> felder) async {
    final j = await api.put('/api/isp/vlan-requests/$id', {'status': 'approved', ...felder});
    if (j is! Map) return (ergebnis: null, hinweis: null);
    return (ergebnis: j['provisioning'] != null ? TkProvErgebnis.aus(j['provisioning']) : null, hinweis: _t(j['vlan_hinweis']));
  }

  Future<void> tkNetzAblehnen(int id, String grund) => api.put('/api/isp/vlan-requests/$id', {'status': 'rejected', 'ablehnung_grund': grund});

  /// Von Hand als eingerichtet markieren (am Netz wird nichts umgestellt).
  Future<void> tkNetzDeployed(int id) => api.put('/api/isp/vlan-requests/$id', {'status': 'deployed', 'deployed_at': DateTime.now().toUtc().toIso8601String()});

  Future<void> tkNetzMitnutzer(int id, List<String> emails) => api.put('/api/isp/vlan-requests/$id', {'mitnutzer_emails': emails});

  Future<void> tkNetzRouter(int id, int? router) => api.put('/api/isp/vlan-requests/$id', {'assigned_router_id': router});

  Future<TkProvPlan> tkProvPlan(int id) async => TkProvPlan.aus(await api.objekt('/api/isp/vlan-requests/$id/provision-plan'));

  /// UniFi-Netz, WLAN-Passwort (PPSK) und Router einrichten.
  Future<TkProvErgebnis> tkProvisionieren(int id) async => TkProvErgebnis.aus(await api.post('/api/isp/vlan-requests/$id/provision'));

  /// WLAN-Passwort eines fremden privaten Netzes: einzeln holen – der Server protokolliert das.
  Future<String> tkNetzWlanPasswort(int id) async => _t((await api.objekt('/api/isp/vlan-requests/$id/wlan-passwort'))['wlan_password']) ?? '';
}
