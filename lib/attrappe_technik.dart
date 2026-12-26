// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Nachbau der Technik-Endpunkte fuer Tests (Welle 8a/8b): /api/isp/erschliessung,
/// /api/isp/allgemeine-ports, /api/isp/subscribers (Technik-Sicht), /api/isp/fixed-ips und die
/// Auswahllisten, mit erfundenen Daten. Regeln wie der Server, soweit es die App
/// betrifft; ohne die Rolle antwortet alles mit 403 «Nur Technik/Präsident».
class TechnikAttrappe {
  static ApiAntwort _nein(int status, String text, [Map<String, dynamic> mehr = const {}]) => (status: status, json: {'error': text, ...mehr});
  static const ApiAntwort _ok = (status: 200, json: {'ok': true});

  var _naechsterPort = 4;
  var _naechsterAnschluss = 10;
  var _naechsteReservierung = 22;
  var _naechsteFixIp = 7;

  var _naechstePf = 93;

  /// Naechstes Einrichten einer Portweiterleitung (bewilligen, direkt anlegen) geht nicht: Status «fehler», Antwort 502.
  bool einrichtenFehler = false;

  /// Naechster Abgleich der Portweiterleitungen meldet Fehler (502 mit Liste `fehler`).
  bool abgleichFehler = false;

  final pfHaeuser = <int>[9, 11, 13, 0];

  /// Portweiterleitungen aller, in der Reihenfolge des Servers: beantragt, Fehler, aktiv.
  final pf = <Map<String, dynamic>>[
    {
      'id': 91, 'art': 'geraet', 'subscriber_id': 5, 'vlan_request_id': null, 'wohnung_bezeichnung': '13.EG.2', 'usernetz_name': null, 'haus': 13,
      'ziel_ip': '100.64.139.21', 'ziel_ip6': null, 'ziel_port': 8080, 'protokoll': 'tcp', 'umfang': 'gbt', 'quell_haeuser': [13], 'quell_text': 'Haus 13',
      'oeffentlicher_port': null, 'ausgang': null, 'bezeichnung': 'Kamera Keller', 'status': 'beantragt', 'erstellt_von': 'nora.neu@example.org', 'created_at': '2026-12-23T07:45:00Z',
      'bewilligt_von': null, 'bewilligt_am': null, 'ablehnung_grund': null, 'fehler': null, 'hinweis': null,
      'erreichbar': [
        {'wo': 'GBT', 'adresse': '100.64.139.21:8080'},
      ],
    },
    {
      'id': 92, 'art': 'usernetz', 'subscriber_id': null, 'vlan_request_id': 12, 'wohnung_bezeichnung': 'RW9-3.OG', 'usernetz_name': 'büro', 'haus': 9,
      'ziel_ip': '10.99.12.5', 'ziel_ip6': null, 'ziel_port': 443, 'protokoll': 'beide', 'umfang': 'internet', 'quell_haeuser': <int>[], 'quell_text': 'keine Häuser',
      'oeffentlicher_port': 40001, 'ausgang': '203.0.113.7', 'bezeichnung': 'Webserver Büro', 'status': 'fehler', 'erstellt_von': 'erika.muster@example.org', 'created_at': '2026-12-24T20:00:00Z',
      'bewilligt_von': null, 'bewilligt_am': null, 'ablehnung_grund': null, 'fehler': 'Router nicht erreichbar', 'hinweis': null,
      'erreichbar': [
        {'wo': 'Internet', 'adresse': '203.0.113.7:40001'},
      ],
    },
    {
      'id': 90, 'art': 'geraet', 'subscriber_id': 1, 'vlan_request_id': null, 'wohnung_bezeichnung': 'RW9-3.OG', 'usernetz_name': null, 'haus': 9,
      'ziel_ip': '100.64.99.31', 'ziel_ip6': null, 'ziel_port': 631, 'protokoll': 'tcp', 'umfang': 'gbt', 'quell_haeuser': [9, 13], 'quell_text': 'Häuser 9, 13',
      'oeffentlicher_port': null, 'ausgang': null, 'bezeichnung': 'Drucker für Haus 13', 'status': 'aktiv', 'erstellt_von': 'erika.muster@example.org',
      'bewilligt_von': 'technik@example.org', 'bewilligt_am': '2026-12-20T10:00:00Z', 'ablehnung_grund': null, 'fehler': null, 'hinweis': null,
      'erreichbar': [
        {'wo': 'GBT', 'adresse': '100.64.99.31:631'},
      ],
    },
  ];

  /// Naechstes Einrichten eines Netzes (beim Genehmigen oder Provisionieren) gelingt nur zum Teil.
  bool provFehler = false;

  /// Die Vorschau zum Genehmigen kann kein Subnetz zuteilen.
  bool vorschauFehler = false;

  /// WLAN-Passwoerter stehen nie in der Liste: nur einzeln ueber …/wlan-passwort.
  final netzPasswort = <int, String>{12: 'Beispiel-Buero-42'};

  /// Usernetz-Router (hier nur fuer die Auswahl beim Genehmigen und Zuweisen).
  final router = <Map<String, dynamic>>[
    {
      'id': 1, 'client_vlan_id': 99, 'art': 'routeros', 'routeros_switch': 'r9-wohnungen', 'lxc_id': null, 'bezeichnung': 'Haus 9', 'active': true,
      'pve_host': null, 'mgmt_ip': '100.64.99.1', 'upstream_gateway': '10.0.99.1', 'notizen': null,
    },
    {
      'id': 2, 'client_vlan_id': 139, 'art': 'lxc', 'routeros_switch': null, 'lxc_id': 213, 'bezeichnung': 'Haus 13', 'active': true,
      'pve_host': 'pve2', 'mgmt_ip': '100.64.139.1', 'upstream_gateway': '10.0.139.1', 'notizen': 'Umzug auf RouterOS geplant',
    },
    {
      'id': 3, 'client_vlan_id': 118, 'art': 'lxc', 'routeros_switch': null, 'lxc_id': 218, 'bezeichnung': 'ausser Betrieb', 'active': false,
      'pve_host': null, 'mgmt_ip': null, 'upstream_gateway': null, 'notizen': null,
    },
  ];

  /// Router-CTs, die es im Cluster gibt (LXC-ID › Knoten); was fehlt, laesst sich anlegen.
  final routerCts = <int, String>{213: 'pve2'};

  /// Tests: der Cluster laesst sich nicht abfragen bzw. das Anlegen scheitert.
  String? pveFehler;
  String? bootstrapFehler;
  var _naechsterRouter = 4;

  static const _initScript = '#!/usr/bin/env bash\n# Inner-Setup für die Router-LXCs\nset -euo pipefail\napt-get install -y -q dnsmasq nftables iproute2\n';

  /// IPv6-Verzeichnis (nur lesen).
  final v6Verzeichnis = <Map<String, dynamic>>[
    {
      'praefix': '2a02:16a:1400:f000::/60', 'zweck': 'rk', 'bereich': 'rk', 'router_lxc_id': null, 'router_art': null, 'router_routeros_switch': null,
      'router_bezeichnung': null, 'usernetze': 0, 'bemerkung': 'Kooperation', 'erstellt_am': '2026-11-02T09:00:00Z', 'erstellt_von': null,
    },
    {
      'praefix': '2a02:16a:1400:f090::/60', 'zweck': 'usernetz-router', 'bereich': 'haeuser', 'router_lxc_id': null, 'router_art': 'routeros',
      'router_routeros_switch': 'r9-wohnungen', 'router_bezeichnung': 'Haus 9', 'usernetze': 2, 'bemerkung': null, 'erstellt_am': '2026-12-01T10:00:00Z',
      'erstellt_von': 'technik@example.org',
    },
    {
      'praefix': '2a02:16a:1400:f900::/60', 'zweck': 'client-router', 'bereich': 'einheiten', 'router_lxc_id': null, 'router_art': null, 'router_routeros_switch': null,
      'router_bezeichnung': null, 'subscriber_id': 1, 'wohnung_bezeichnung': 'RW9-3.OG', 'next_hop': '2a02:16a:1400:9::1234', 'usernetze': 0, 'bemerkung': null,
      'erstellt_am': '2026-12-15T10:00:00Z', 'erstellt_von': 'technik@example.org',
    },
  ];

  /// Router mit dem Stand, den der Server live dazu liefert (Cluster bzw. RouterOS-Geraet).
  Map<String, dynamic> _routerZeile(Map<String, dynamic> r) {
    final ros = r['art'] == 'routeros';
    final knoten = routerCts[r['lxc_id']];
    return {
      ...r,
      'assigned_count': netzAntraege.where((a) => a['assigned_router_id'] == r['id'] && const ['approved', 'deployed'].contains(a['status'])).length,
      'live_node': ros ? r['routeros_switch'] : (pveFehler == null ? knoten : null),
      'live_status': ros ? 'running' : (pveFehler != null ? null : (knoten != null ? 'running' : 'missing')),
      if (ros) 'live_usernetze': [{'vlan': 907}, {'vlan': 912}],
      if (ros) 'live_fehler': null,
    };
  }

  Map<String, dynamic> _ctAnlegen(Map<String, dynamic> r) {
    final lxc = r['lxc_id'] as int;
    if (routerCts.containsKey(lxc)) return {'vmid': lxc, 'node': routerCts[lxc], 'hostname': 'router-vlan${r['client_vlan_id']}', 'skipped': 'existiert schon'};
    routerCts[lxc] = 'pve${lxc % 3 + 1}';
    return {'vmid': lxc, 'node': routerCts[lxc], 'hostname': 'router-vlan${r['client_vlan_id']}'};
  }

  /// Usernetz-Router hinterlegen, aendern, loeschen, CTs anlegen (alles nur Technik).
  ApiAntwort? _routerTechnik(String methode, String p, Map<dynamic, dynamic> k) {
    if (p == '/api/isp/ipv6-praefixe' && methode == 'GET') return (status: 200, json: {'praefixe': v6Verzeichnis});
    const basis = '/api/isp/client-vlan-routers';
    if (p == basis && methode == 'GET') return (status: 200, json: {'client_vlan_routers': [for (final r in router) _routerZeile(r)], 'pve_error': pveFehler});
    if (p == '$basis/bootstrap-all' && methode == 'POST') {
      if (bootstrapFehler != null) return _nein(500, bootstrapFehler!);
      return (
        status: 200,
        json: {
          'results': [
            for (final r in router)
              if (r['active'] == true && r['art'] != 'routeros') {'router_id': r['id'], 'lxc_id': r['lxc_id'], 'ok': true, ..._ctAnlegen(r)},
          ],
          'init_script': _initScript,
        }
      );
    }
    String? pruefen(Map<dynamic, dynamic> b, {int? ausser}) {
      final art = b['art'] == 'routeros' ? 'routeros' : 'lxc';
      final vlan = b['client_vlan_id'];
      if (vlan == null || (art == 'lxc' && b['lxc_id'] == null) || (art == 'routeros' && '${b['routeros_switch'] ?? ''}'.isEmpty)) {
        return art == 'lxc' ? 'client_vlan_id und lxc_id sind Pflicht' : 'client_vlan_id und routeros_switch sind Pflicht';
      }
      if (vlan is! int || vlan < 1 || vlan > 4094) return 'client_vlan_id muss 1-4094 sein';
      if (art == 'lxc' && (b['lxc_id'] is! int || (b['lxc_id'] as int) < 100)) return 'lxc_id muss eine valide CT-ID sein';
      if (art == 'routeros' && !const ['r9-wohnungen', 'r11-wohnungen', 'r13-wohnungen'].contains(b['routeros_switch'])) return 'RouterOS-Gerät "${b['routeros_switch']}" ist nicht in ROUTEROS_SWITCHES';
      return null;
    }

    const felder = ['client_vlan_id', 'bezeichnung', 'lxc_id', 'pve_host', 'mgmt_ip', 'upstream_gateway', 'active', 'notizen', 'art', 'routeros_switch'];
    if (p == basis && methode == 'POST') {
      final f = pruefen(k);
      if (f != null) return _nein(400, f);
      if (router.any((r) => r['client_vlan_id'] == k['client_vlan_id'])) return _nein(409, 'Client-VLAN bereits vergeben');
      final neu = <String, dynamic>{'id': _naechsterRouter++, for (final n in felder) n: k[n], 'art': k['art'] == 'routeros' ? 'routeros' : 'lxc', 'active': k['active'] ?? true};
      router.add(neu);
      return (status: 200, json: neu);
    }
    final m = RegExp(r'^/api/isp/client-vlan-routers/(\d+)(/bootstrap)?$').firstMatch(p);
    if (m == null) return null;
    final r = router.where((x) => '${x['id']}' == m.group(1)).firstOrNull;
    final belegt = r == null ? 0 : netzAntraege.where((a) => a['assigned_router_id'] == r['id'] && const ['approved', 'deployed'].contains(a['status'])).length;
    if (m.group(2) != null) {
      if (methode != 'POST') return null;
      if (r == null) return _nein(404, 'Nicht gefunden');
      if (r['art'] == 'routeros') return _nein(400, 'RouterOS-Router brauchen keinen CT-Bootstrap');
      if (bootstrapFehler != null) return _nein(500, bootstrapFehler!);
      return (status: 200, json: {'ok': true, ..._ctAnlegen(r), 'init_script': _initScript});
    }
    if (methode == 'DELETE') {
      if (belegt > 0) return _nein(409, 'Router wird noch von $belegt aktiven Antraegen benutzt — erst neu zuweisen');
      router.remove(r);
      return _ok;
    }
    if (methode != 'PUT') return null;
    if (r == null) return _nein(404, 'Nicht gefunden');
    final neu = {...r, for (final n in felder) if (k.containsKey(n)) n: k[n]};
    final f = pruefen(neu);
    if (f != null) return _nein(400, f);
    final wechsel = neu['art'] != r['art'] || neu['routeros_switch'] != r['routeros_switch'] || neu['lxc_id'] != r['lxc_id'];
    if (wechsel && belegt > 0) return _nein(409, 'Router hat $belegt ausgerollte Usernetze — Gerät erst nach dem Umzug wechseln');
    if (router.any((x) => x != r && x['client_vlan_id'] == neu['client_vlan_id'])) return _nein(409, 'Client-VLAN bereits vergeben');
    r.addAll(neu);
    return (status: 200, json: r);
  }

  /// Netzwerk-Antraege aller, in der Reihenfolge des Servers: offen, genehmigt, in Betrieb, abgelehnt.
  final netzAntraege = <Map<String, dynamic>>[
    {
      'id': 13, 'kind': 'subnet', 'art': 'vlan', 'status': 'pending', 'gewuenschter_name': 'labor', 'zweck': 'Messgeräte getrennt vom Hausnetz',
      'antragsteller_email': 'nora.neu@example.org', 'mitnutzer_emails': <String>[], 'with_wlan': true, 'wohnung_bezeichnung': '13.EG.2', 'stweg': 'RW13',
      'created_at': '2026-12-19T11:20:00Z', 'gewuenschte_groesse': '/28', 'geraete_anzahl': 6, 'internet_zugriff': true, 'vlan_id': null, 'subnet_v4': null, 'assigned_router_id': null,
      'dhcp_gateway': null, 'dhcp_range_from': null, 'dhcp_range_to': null, 'unifi_network_id': null, 'ablehnung_grund': null, 'notizen_technik': null,
    },
    {
      'id': 14, 'kind': 'subnet', 'art': 'vlan', 'status': 'approved', 'gewuenschter_name': 'werkbank', 'zweck': 'Maschinen im Hobbyraum',
      'antragsteller_email': 'nora.neu@example.org', 'mitnutzer_emails': ['max@beispiel.example'], 'with_wlan': true, 'wohnung_bezeichnung': '13.EG.2', 'stweg': 'RW13',
      'gewuenschte_groesse': '/28', 'geraete_anzahl': 4, 'internet_zugriff': false, 'vlan_id': 1305, 'subnet_v4': '192.168.113.16/28', 'assigned_router_id': 2,
      'dhcp_gateway': '192.168.113.17', 'dhcp_range_from': '192.168.113.18', 'dhcp_range_to': '192.168.113.30', 'unifi_network_id': null,
      'ablehnung_grund': null, 'notizen_technik': 'Router-CT 213 war im Wartungsfenster',
    },
    {
      'id': 12, 'kind': 'subnet', 'art': 'vlan', 'status': 'deployed', 'gewuenschter_name': 'büro', 'zweck': 'Büro im dritten Stock',
      'antragsteller_email': 'erika.muster@example.org', 'mitnutzer_emails': <String>[], 'with_wlan': true, 'wohnung_bezeichnung': 'RW9-3.OG', 'stweg': 'RW9',
      'gewuenschte_groesse': '/24', 'geraete_anzahl': 20, 'internet_zugriff': true, 'vlan_id': 912, 'subnet_v4': '10.99.12.0/24', 'assigned_router_id': 1,
      'dhcp_gateway': '10.99.12.1', 'dhcp_range_from': '10.99.12.10', 'dhcp_range_to': '10.99.12.250', 'unifi_network_id': '65f0aa11bb22cc33dd44ee12',
      'ablehnung_grund': null, 'notizen_technik': null, 'vrf_name': null,
    },
    {
      'id': 11, 'kind': 'vlan', 'art': 'vlan', 'status': 'rejected', 'gewuenschter_name': null, 'zweck': 'Gäste-WLAN fürs ganze Haus',
      'antragsteller_email': 'hans.beispiel@example.org', 'mitnutzer_emails': <String>[], 'with_wlan': false, 'wohnung_bezeichnung': null, 'stweg': null,
      'gewuenschte_groesse': null, 'geraete_anzahl': null, 'internet_zugriff': true, 'vlan_id': null, 'subnet_v4': null, 'assigned_router_id': null,
      'dhcp_gateway': null, 'dhcp_range_from': null, 'dhcp_range_to': null, 'unifi_network_id': null,
      'ablehnung_grund': 'Dafür gibt es das Gastnetz', 'notizen_technik': null,
    },
  ];

  var _naechsterV6 = 63;

  /// Naechstes Vergeben, Umstellen oder Entziehen eines IPv6-/60: die UDM nimmt die Route nicht an (502, nichts geaendert).
  bool routeFehler = false;

  static const v6Frei = '2a02:16a:1400:f940::/60';

  /// Antraege auf ein IPv6-/60 fuer Client-Router aller, in der Reihenfolge des Servers: offen, aktiv, Rest.
  final v6 = <Map<String, dynamic>>[
    {
      'id': 61, 'subscriber_id': 1, 'geraet_mac': 'd8:3a:dd:10:20:31', 'geraet_bezeichnung': 'Fritzbox Büro', 'geraet_ip': '100.64.99.52', 'status': 'beantragt',
      'praefix': null, 'praefix_historie': null, 'wohnung_bezeichnung': 'RW9-3.OG', 'haus': 9, 'anschluss_status': 'aktiv', 'ablehnung_grund': null,
      'created_at': '2026-12-22T08:30:00Z', 'bearbeitet_am': null, 'bearbeitet_von': null, 'next_hop': null, 'erstellt_von': 'erika.muster@example.org',
    },
    {
      'id': 60, 'subscriber_id': 1, 'geraet_mac': '94:2a:6f:1c:3b:af', 'geraet_bezeichnung': 'Router am Anschluss', 'geraet_ip': '100.64.99.50', 'status': 'aktiv',
      'praefix': '2a02:16a:1400:f930::/60', 'praefix_historie': '2a02:16a:1400:f930::/60', 'wohnung_bezeichnung': 'RW9-3.OG', 'haus': 9, 'anschluss_status': 'aktiv',
      'ablehnung_grund': null, 'created_at': '2026-12-10T08:00:00Z', 'bearbeitet_am': '2026-12-11T09:00:00Z', 'bearbeitet_von': 'technik@example.org',
      'next_hop': '2a02:16a:1400:9:962a:6fff:fe1c:3baf', 'erstellt_von': 'erika.muster@example.org',
    },
    {
      'id': 58, 'subscriber_id': 9, 'geraet_mac': '02:cc:00:00:00:09', 'geraet_bezeichnung': null, 'geraet_ip': null, 'status': 'abgelehnt',
      'praefix': null, 'praefix_historie': null, 'wohnung_bezeichnung': 'Hobbyraum 9-U2', 'haus': 9, 'anschluss_status': 'geplant',
      'ablehnung_grund': 'Anschluss ist noch nicht in Betrieb', 'created_at': '2026-12-02T08:00:00Z', 'bearbeitet_am': '2026-12-03T09:00:00Z',
      'bearbeitet_von': 'technik@example.org', 'next_hop': null, 'erstellt_von': 'nora.neu@example.org',
    },
    {
      'id': 57, 'subscriber_id': 1, 'geraet_mac': 'd8:3a:dd:10:20:40', 'geraet_bezeichnung': 'Alter Router', 'geraet_ip': null, 'status': 'entzogen',
      'praefix': null, 'praefix_historie': '2a02:16a:1400:f920::/60', 'wohnung_bezeichnung': 'RW9-3.OG', 'haus': 9, 'anschluss_status': 'aktiv',
      'ablehnung_grund': null, 'created_at': '2026-11-02T08:00:00Z', 'bearbeitet_am': '2026-11-20T09:00:00Z', 'bearbeitet_von': 'technik@example.org',
      'next_hop': '2a02:16a:1400:9::40', 'erstellt_von': 'erika.muster@example.org',
    },
  ];

  /// Geraete je Anschluss, die ein /60 bekommen koennen, mit dem Vorschlag fuer den Next Hop.
  final v6Geraete = <int, List<Map<String, dynamic>>>{
    1: [
      {
        'ip': '100.64.99.50', 'mac': '94:2a:6f:1c:3b:af', 'bezeichnung': 'Router am Anschluss', 'anschluss_router': true,
        'vorschlag': {'nexthop': '2a02:16a:1400:9:962a:6fff:fe1c:3baf', 'quelle': 'gesehen-eui64', 'hinweis': null, 'gesehen': ['2a02:16a:1400:9:962a:6fff:fe1c:3baf'], 'hausnetz64': '2a02:16a:1400:9::/64'},
      },
      {
        'ip': '100.64.99.52', 'mac': 'd8:3a:dd:10:20:31', 'bezeichnung': 'Fritzbox Büro',
        'vorschlag': {
          'nexthop': '2a02:16a:1400:9:da3a:ddff:fe10:2031', 'quelle': 'gesehen-eui64', 'hinweis': null,
          'gesehen': ['2a02:16a:1400:9:da3a:ddff:fe10:2031', '2a02:16a:1400:9::1234'], 'hausnetz64': '2a02:16a:1400:9::/64',
        },
      },
      {
        'ip': '100.64.99.53', 'mac': 'd8:3a:dd:10:20:32', 'bezeichnung': null,
        'vorschlag': {
          'nexthop': '2a02:16a:1400:9:da3a:ddff:fe10:2032', 'quelle': 'berechnet-eui64', 'hinweis': 'Gerät einschalten und Adresse prüfen', 'gesehen': <String>[],
          'hausnetz64': '2a02:16a:1400:9::/64',
        },
      },
    ],
    6: [],
    9: [],
  };

  /// Naechstes Speichern eines Anschlusses: der Abgleich mit UniFi geht nicht (Status faellt auf «geplant»).
  bool syncFehler = false;

  final wohnungen = <Map<String, dynamic>>[
    {'id': 40, 'bezeichnung': '13.2.1', 'stweg': 'RW13'},
    {'id': 44, 'bezeichnung': 'Gemeinschaftsraum 13', 'stweg': 'RW13'},
    {'id': 41, 'bezeichnung': 'Hobbyraum 9-U2', 'stweg': 'RW9'},
    {'id': 43, 'bezeichnung': 'RW9-3.OG', 'stweg': 'RW9'},
  ];

  final unifi = <String, dynamic>{
    'switches': [
      {
        'name': 'r9-wohnungen', 'model': 'CRS309', 'typ': 'routeros',
        'ports': [
          {'idx': 'sfp1-uplink', 'name': 'sfp1-uplink', 'uplink': true, 'running': true, 'speed': '10G', 'vlans': <Map<String, dynamic>>[]},
          {
            'idx': 'sfp6-9.EG.3', 'name': 'sfp6-9.EG.3', 'comment': 'Whg 9.EG.3', 'uplink': false, 'running': true, 'speed': '1G',
            'vlans': [
              {'vlan': 99, 'bridge': 'br-haus9', 'juro': false},
            ],
          },
        ],
      },
      {
        'name': 'sw-haus13', 'model': 'USW-48', 'typ': 'unifi', 'mac': '02:00:00:00:13:01',
        'ports': [
          {'idx': 7, 'name': 'Zivilschutz', 'media': 'GE'},
          {'idx': 8, 'name': 'Port 8', 'media': 'GE'},
        ],
      },
      {
        'name': 'sw-haus9', 'model': 'USW-24', 'typ': 'unifi', 'mac': '02:00:00:00:09:01',
        'ports': [
          {'idx': 12, 'name': 'Port 12', 'media': 'GE'},
          {'idx': 21, 'name': 'Veloraum', 'media': 'GE'},
        ],
      },
    ],
    'vlans': [
      {'vlan': 8, 'name': 'Gast', 'purpose': 'guest', 'networkconf_id': 'n8'},
      {'vlan': 99, 'name': 'Haus 9', 'purpose': 'corporate', 'networkconf_id': 'n99'},
      {'vlan': 139, 'name': 'Haus 13', 'purpose': 'corporate', 'networkconf_id': 'n139'},
    ],
    'port_profiles': [
      {'id': 'pp-haus9', 'name': 'Wohnung Haus 9', 'native_networkconf_id': 'n99'},
    ],
  };

  final anschluesse = <Map<String, dynamic>>[
    {
      'id': 6, 'wohnung_id': 44, 'wohnung_bezeichnung': 'Gemeinschaftsraum 13', 'stweg': 'RW13', 'status': 'aktiv', 'anschluss_typ': 'lan',
      'switch_name': 'sw-haus13', 'switch_port': '8', 'vlan': 139, 'port_profile_id': null, 'bandbreite_down_mbps': null, 'bandbreite_up_mbps': null,
      'eigenleistung_chf': null, 'eigenleistung_datum': null, 'mac_dot1x': '02:aa:00:00:00:06', 'fixed_ip': '100.64.139.200', 'gastnetz': false, 'notizen': 'Beamer',
      'live': {'checked': true, 'state': 'wrong_mac', 'port_up': true, 'connected_mac': '02:bb:00:00:00:01', 'mac_ok': false, 'ip_actual': null, 'ip_ok': null, 'mac_filter': true, 'dot1x_ctrl': 'force_authorized'},
    },
    {
      'id': 9, 'wohnung_id': 41, 'wohnung_bezeichnung': 'Hobbyraum 9-U2', 'stweg': 'RW9', 'status': 'geplant', 'anschluss_typ': 'lan',
      'switch_name': null, 'switch_port': null, 'vlan': null, 'port_profile_id': null, 'bandbreite_down_mbps': null, 'bandbreite_up_mbps': null,
      'eigenleistung_chf': null, 'eigenleistung_datum': null, 'mac_dot1x': null, 'fixed_ip': null, 'gastnetz': false, 'notizen': null,
    },
    {
      'id': 1, 'wohnung_id': 43, 'wohnung_bezeichnung': 'RW9-3.OG', 'stweg': 'RW9', 'status': 'aktiv', 'anschluss_typ': 'glasfaser',
      'switch_name': 'sw-haus9', 'switch_port': '12', 'vlan': 99, 'port_profile_id': null, 'bandbreite_down_mbps': 1000, 'bandbreite_up_mbps': 1000,
      'eigenleistung_chf': '450.00', 'eigenleistung_datum': '2026-03-01T00:00:00.000Z', 'mac_dot1x': null, 'fixed_ip': null, 'gastnetz': false, 'notizen': null,
      'live': {'checked': true, 'state': 'ok', 'port_up': true, 'connected_mac': '94:2a:6f:1c:3b:af', 'mac_ok': true, 'ip_actual': '100.64.99.50', 'ip_ok': true, 'mac_filter': true, 'dot1x_ctrl': 'force_authorized'},
    },
  ];

  /// Adressblock von Anschluss 1 (die anderen haben keinen).
  final block = <Map<String, dynamic>>[
    {'ip': '100.64.99.49', 'technik': true, 'zweck': 'Router der Technik', 'belegt': true, 'quelle': 'technik'},
    {'ip': '100.64.99.50', 'belegt': true, 'quelle': 'client', 'mac': '94:2a:6f:1c:3b:af', 'name': 'Router am Anschluss', 'reserviert': false},
    {'ip': '100.64.99.51', 'belegt': true, 'quelle': 'reservierung', 'mac': 'd8:3a:dd:10:20:31', 'name': 'Drucker Büro', 'reserviert': true, 'eigene_reservierung_id': 21},
    {'ip': '100.64.99.52', 'belegt': false},
  ];

  final fixIps = <Map<String, dynamic>>[
    {'id': 5, 'ip_address': '100.64.2.50', 'ip_typ': 'lan', 'wohnung_id': null, 'wohnung_bezeichnung': null, 'stweg': null, 'service_name': 'pmg', 'hostname': 'pmg.beispiel.example', 'zweck': 'Mailfilter'},
    {'id': 6, 'ip_address': '203.0.113.9', 'ip_typ': 'public_v4', 'wohnung_id': 43, 'wohnung_bezeichnung': 'RW9-3.OG', 'stweg': 'RW9', 'service_name': null, 'hostname': null, 'zweck': 'Server im Büro'},
  ];

  /// Wo «UniFi» das Geraet eines Antrags sieht: Port-ID, 'fremd' (Dose einer anderen Wohnung) oder null (nicht gesehen).
  final gesehenAn = <int, Object?>{81: 2};

  /// Naechste Antwort auf heikle Aktionen: 202 «Bestätigung per E-Mail» (Anmeldung mit der Karte).
  bool perEmail = false;

  final erschl = <Map<String, dynamic>>[
    {
      'id': 71, 'wohnung_id': 40, 'wohnung_bezeichnung': '13.2.1', 'stweg': 'RW13', 'antragsteller_email': 'hans.beispiel@example.org',
      'rolle_text': 'Eigentümer', 'created_at': '2026-12-20T09:15:00Z', 'ausgeblendet_am': null, 'status': 'beantragt', 'art': 'glasfaser',
      'art_text': 'Glasfaser', 'bemerkung': 'Dose im Wohnzimmer gewünscht', 'ablehnung_grund': null,
      'kontakt_ungueltig': false, 'anschluss': null, 'anschluss_aktiv': false,
    },
    {
      'id': 72, 'wohnung_id': 41, 'wohnung_bezeichnung': 'Hobbyraum 9-U2', 'stweg': 'RW9', 'antragsteller_email': 'vera.vorlage@example.org',
      'rolle_text': 'Mieterin', 'created_at': '2026-12-21T17:40:00Z', 'ausgeblendet_am': null, 'status': 'beantragt', 'art': 'lan',
      'art_text': 'LAN (Netzwerkkabel)', 'bemerkung': null, 'ablehnung_grund': null,
      'kontakt_ungueltig': true, 'anschluss': {'id': 9, 'status': 'geplant'}, 'anschluss_aktiv': false,
    },
    {
      'id': 70, 'wohnung_id': 42, 'wohnung_bezeichnung': '11.1.2', 'stweg': 'RW11', 'antragsteller_email': 'karl.kopie@example.org',
      'rolle_text': 'Eigentümer', 'created_at': '2026-12-01T08:00:00Z', 'ausgeblendet_am': '2026-12-05T08:00:00Z', 'status': 'abgelehnt', 'art': 'glasfaser',
      'art_text': 'Glasfaser', 'bemerkung': null, 'ablehnung_grund': 'Leerrohr fehlt',
      'kontakt_ungueltig': false, 'anschluss': null, 'anschluss_aktiv': false,
    },
  ];

  final ports = <Map<String, dynamic>>[
    {'id': 2, 'bezeichnung': 'Zivilschutz Nord, Dose 3', 'haus': 13, 'switch_name': 'sw-haus13', 'switch_port': '7', 'aktiv': true, 'notiz': 'Schlüssel beim Hauswart'},
    {'id': 3, 'bezeichnung': 'Veloraum, Dose links', 'haus': 9, 'switch_name': 'sw-haus9', 'switch_port': '21', 'aktiv': false, 'notiz': null},
  ];

  final antraege = <Map<String, dynamic>>[
    {
      'id': 81, 'subscriber_id': 5, 'wohnung_bezeichnung': '13.EG.2', 'erstellt_von': 'nora.neu@example.org', 'port_id': 2,
      'port_bezeichnung': 'Zivilschutz Nord, Dose 3', 'ort': null, 'mac': '02:aa:00:00:00:81', 'bezeichnung': 'Kühltruhe Keller', 'ip': '100.64.139.21',
      'status': 'beantragt', 'ablehnung_grund': null, 'created_at': '2026-12-18T16:05:00Z',
    },
    {
      'id': 82, 'subscriber_id': 1, 'wohnung_bezeichnung': 'RW9-3.OG', 'erstellt_von': 'erika.muster@example.org', 'port_id': null,
      'port_bezeichnung': null, 'ort': 'Waschküche Haus 9, neben dem Fenster', 'mac': '02:aa:00:00:00:82', 'bezeichnung': 'Sensor Waschküche', 'ip': '100.64.99.62',
      'status': 'beantragt', 'ablehnung_grund': null, 'created_at': '2026-12-24T10:30:00Z',
    },
    {
      'id': 80, 'subscriber_id': 6, 'wohnung_bezeichnung': '13.1.1', 'erstellt_von': 'otto.ordner@example.org', 'port_id': 2,
      'port_bezeichnung': 'Zivilschutz Nord, Dose 3', 'ort': null, 'mac': '02:aa:00:00:00:80', 'bezeichnung': 'Wetterstation', 'ip': '100.64.139.11',
      'status': 'aktiv', 'ablehnung_grund': null,
    },
  ];

  List<Map<String, dynamic>> _portsMitGeraeten() => [
        for (final p in ports)
          {
            ...p,
            'geraete': [
              for (final a in antraege)
                if (a['status'] == 'aktiv' && a['port_id'] == p['id'])
                  {'mac': a['mac'], 'ip': a['ip'], 'bezeichnung': a['bezeichnung'], 'wohnung': a['wohnung_bezeichnung']},
            ],
          },
      ];

  Map<String, dynamic>? _antrag(int id) => antraege.where((a) => a['id'] == id).firstOrNull;

  /// Abweichung zwischen gewaehltem Port und dem, was UniFi sieht (wie allgemeinePorts.abweichung).
  ({bool fremd, bool abweichung, bool passt, String text}) _vergleich(int antrag, int? port) {
    if (!gesehenAn.containsKey(antrag)) return (fremd: false, abweichung: true, passt: false, text: 'UniFi sieht das Gerät gerade nirgends.');
    final wo = gesehenAn[antrag];
    if (wo == 'fremd') return (fremd: true, abweichung: false, passt: false, text: 'Das Gerät hängt an der Dose einer anderen Wohnung.');
    if (wo == port) return (fremd: false, abweichung: false, passt: true, text: 'UniFi sieht das Gerät an diesem Port.');
    return (fremd: false, abweichung: true, passt: false, text: 'UniFi sieht das Gerät an einem anderen Port.');
  }

  /// Wie der Server: zu einem offenen Antrag den Anschluss des Objekts nennen (noch nicht aktiv) oder «ist aktiv».
  void _erschlAbgleichen() {
    for (final e in erschl) {
      final s = anschluesse.where((x) => x['wohnung_id'] == e['wohnung_id']).firstOrNull;
      if (s == null) continue;
      e['anschluss_aktiv'] = s['status'] == 'aktiv';
      e['anschluss'] = s['status'] == 'aktiv' ? null : {'id': s['id'], 'status': s['status']};
    }
  }

  /// Abgleich mit UniFi nach dem Speichern; bei Fehler faellt «aktiv» auf «geplant».
  Map<String, dynamic> _sync(Map<String, dynamic> zeile) {
    if (!syncFehler) return {'ok': true, 'steps': ['port_config'], 'errors': <Object>[]};
    syncFehler = false;
    if (zeile['status'] == 'aktiv') zeile['status'] = 'geplant';
    return {
      'ok': false,
      'steps': <Object>[],
      'errors': [
        {'step': 'port_config', 'error': 'Switch nicht erreichbar'},
      ],
    };
  }

  static const _anschlussFelder = [
    'status', 'anschluss_typ', 'switch_name', 'switch_port', 'vlan', 'bandbreite_down_mbps', 'bandbreite_up_mbps', 'mac_dot1x', //
    'eigenleistung_chf', 'eigenleistung_datum', 'notizen', 'port_profile_id', 'fixed_ip', 'gastnetz', 'dose_fest',
  ];

  ApiAntwort _anschluss(String methode, String p, Map<dynamic, dynamic> k) {
    if (p == '/api/isp/subscribers' && methode == 'GET') return (status: 200, json: {'subscribers': anschluesse});
    if (p == '/api/isp/subscribers' && methode == 'POST') {
      final w = wohnungen.where((x) => x['id'] == k['wohnung_id']).firstOrNull;
      if (w == null) return _nein(400, 'wohnung_id Pflicht');
      if (anschluesse.any((x) => x['wohnung_id'] == w['id'])) return _nein(409, 'Für dieses Objekt gibt es schon einen Anschluss — den bestehenden bearbeiten');
      final zeile = <String, dynamic>{
        'id': _naechsterAnschluss++, 'wohnung_id': w['id'], 'wohnung_bezeichnung': w['bezeichnung'], 'stweg': w['stweg'],
        // wie der Server: das Gastnetz nimmt erst das Aendern an
        for (final f in _anschlussFelder) f: f == 'gastnetz' || f == 'dose_fest' ? false : (f == 'status' ? (k[f] ?? 'geplant') : k[f]),
      };
      anschluesse.add(zeile);
      final abgleich = _sync(zeile);
      return (status: 200, json: {...zeile, 'unifi_sync': abgleich});
    }
    final m = RegExp(r'^/api/isp/subscribers/(\d+)(/adressblock|/reservierungen(?:/(\d+))?)?$').firstMatch(p);
    if (m == null) return _nein(404, 'Nicht gefunden: $methode $p');
    final id = int.parse(m.group(1)!);
    final zeile = anschluesse.where((x) => x['id'] == id).firstOrNull;
    if (m.group(2) == null) {
      if (methode == 'PUT') {
        if (zeile == null) return _nein(404, 'Nicht gefunden');
        for (final f in _anschlussFelder) {
          if (k.containsKey(f)) zeile[f] = k[f] == '' ? null : k[f];
        }
        final abgleich = _sync(zeile);
        return (status: 200, json: {...zeile, 'unifi_sync': abgleich});
      }
      if (methode == 'DELETE') {
        if (antraege.any((a) => a['subscriber_id'] == id && a['status'] == 'aktiv')) {
          return _nein(409, 'Anschluss hat noch aktive Geräte an allgemeinen Anschlüssen — zuerst dort entziehen');
        }
        anschluesse.removeWhere((x) => x['id'] == id);
        return _ok;
      }
      return _nein(404, 'Nicht gefunden: $methode $p');
    }
    if (zeile == null) return _nein(404, 'Anschluss nicht gefunden');
    if (m.group(2) == '/adressblock') {
      return (
        status: 200,
        json: {
          'anschluss': {
            'id': id, 'label': zeile['wohnung_bezeichnung'], 'stweg': zeile['stweg'], 'status': zeile['status'], 'vlan': zeile['vlan'],
            'adressblock': id == 1 ? {'einheit_nr': 3, 'vlan': 99, 'netz': '100.64.99.48/28', 'adressen': block} : null,
            'adressblock_hinweis': id == 1 ? null : 'Kein Adressblock zugeteilt',
          },
        },
      );
    }
    if (id != 1) return _nein(409, 'Kein Adressblock zugeteilt');
    if (methode == 'POST') {
      final mac = '${k['mac'] ?? ''}';
      if (!RegExp(r'^[0-9a-f]{2}(:[0-9a-f]{2}){5}$').hasMatch(mac)) return _nein(400, 'Keine gültige MAC-Adresse');
      if ('${k['bezeichnung'] ?? ''}'.trim().isEmpty) return _nein(400, 'Bezeichnung fehlt');
      final a = block.where((x) => x['ip'] == k['ip']).firstOrNull;
      if (a == null || a['technik'] == true) return _nein(400, 'Die Adresse liegt nicht im Block des Anschlusses');
      if (a['reserviert'] == true || (a['belegt'] == true && a['mac'] != mac)) return _nein(409, 'Die Adresse ist schon vergeben');
      if (block.any((x) => x['reserviert'] == true && x['mac'] == mac)) return _nein(409, 'Dieses Gerät hat schon eine Reservierung');
      a.addAll({'belegt': true, 'quelle': 'reservierung', 'mac': mac, 'name': '${k['bezeichnung']}'.trim(), 'reserviert': true, 'eigene_reservierung_id': _naechsteReservierung++});
      return _ok;
    }
    if (methode == 'DELETE') {
      final a = block.where((x) => '${x['eigene_reservierung_id']}' == m.group(3)).firstOrNull;
      if (a == null) return _nein(404, 'Reservierung nicht gefunden');
      final ip = a['ip'];
      a
        ..clear()
        ..addAll({'ip': ip, 'belegt': false});
      return _ok;
    }
    return _nein(404, 'Nicht gefunden: $methode $p');
  }

  ApiAntwort _fixIp(String methode, String p, Map<dynamic, dynamic> k) {
    if (p == '/api/isp/fixed-ips' && methode == 'GET') return (status: 200, json: {'fixed_ips': fixIps, 'is_admin': true});
    if (p == '/api/isp/fixed-ips' && methode == 'POST') {
      bool leer(Object? v) => v == null || '$v'.isEmpty;
      if (leer(k['ip_address']) || leer(k['ip_typ'])) return _nein(400, 'ip_address + ip_typ Pflicht');
      if (leer(k['wohnung_id']) && leer(k['service_name'])) return _nein(400, 'wohnung_id ODER service_name Pflicht');
      final w = wohnungen.where((x) => x['id'] == k['wohnung_id']).firstOrNull;
      fixIps.add({
        'id': _naechsteFixIp++, 'ip_address': k['ip_address'], 'ip_typ': k['ip_typ'], 'wohnung_id': w?['id'], 'wohnung_bezeichnung': w?['bezeichnung'], 'stweg': w?['stweg'],
        'service_name': k['service_name'], 'hostname': k['hostname'], 'zweck': k['zweck'],
      });
      return (status: 200, json: fixIps.last);
    }
    final m = RegExp(r'^/api/isp/fixed-ips/(\d+)$').firstMatch(p);
    if (m != null && methode == 'DELETE') {
      fixIps.removeWhere((x) => '${x['id']}' == m.group(1));
      return _ok;
    }
    return _nein(404, 'Nicht gefunden: $methode $p');
  }

  static String _hausText(List<int> h, int alle) =>
      h.length == alle ? 'alle Häuser' : (h.isEmpty ? 'keine Häuser' : '${h.length == 1 ? 'Haus' : 'Häuser'} ${h.map((x) => x == 0 ? 'RK' : '$x').join(', ')}');

  /// Einrichten (Firewall/Router): geht es nicht, bleibt der Eintrag mit Status «fehler» stehen.
  ApiAntwort _pfEinrichten(Map<String, dynamic> z) {
    if (einrichtenFehler) {
      einrichtenFehler = false;
      z
        ..['status'] = 'fehler'
        ..['fehler'] = 'UDM nicht erreichbar';
      return _nein(502, 'Einrichten unvollständig: UDM nicht erreichbar', {'id': z['id']});
    }
    z
      ..['status'] = 'aktiv'
      ..['fehler'] = null
      ..['bewilligt_von'] = 'technik@example.org'
      ..['bewilligt_am'] = '2026-12-23T18:00:00Z';
    return (status: 200, json: {'ok': true, 'id': z['id']});
  }

  ApiAntwort _portfreigabe(String methode, String p, Map<dynamic, dynamic> k) {
    List<int> haeuser() => [for (final h in (k['quell_haeuser'] as List? ?? pfHaeuser)) if (h is int && pfHaeuser.contains(h)) h];
    if (p == '/api/isp/portfreigaben' && methode == 'GET') {
      return (status: 200, json: {'portfreigaben': pf, 'offen': pf.where((x) => x['status'] == 'beantragt').length, 'haeuser': pfHaeuser});
    }
    if (p == '/api/isp/portfreigaben' && methode == 'POST') {
      final s = anschluesse.where((x) => x['id'] == k['subscriber_id']).firstOrNull;
      final v = netzAntraege.where((x) => x['id'] == k['vlan_request_id'] && x['status'] == 'deployed').firstOrNull;
      if (s == null && v == null) return _nein(404, 'Ziel nicht gefunden');
      final port = int.tryParse('${k['ziel_port'] ?? ''}');
      if ('${k['ziel_ip'] ?? ''}'.isEmpty) return _nein(400, 'Die Adresse des Geräts fehlt');
      if (port == null || port < 1 || port > 65535) return _nein(400, 'Port muss zwischen 1 und 65535 liegen');
      if ('${k['bezeichnung'] ?? ''}'.trim().isEmpty) return _nein(400, 'Bezeichnung fehlt');
      final h = haeuser();
      if (k['umfang'] == 'gbt' && h.isEmpty) return _nein(400, 'Mindestens ein Haus wählen, aus dem zugegriffen werden darf');
      final z = <String, dynamic>{
        'id': _naechstePf++, 'art': s != null ? 'geraet' : 'usernetz', 'subscriber_id': s?['id'], 'vlan_request_id': v?['id'],
        'wohnung_bezeichnung': s?['wohnung_bezeichnung'], 'usernetz_name': v?['gewuenschter_name'], 'haus': 9, 'ziel_ip': k['ziel_ip'], 'ziel_ip6': k['ziel_ip6'],
        'ziel_port': port, 'protokoll': k['protokoll'], 'umfang': k['umfang'], 'quell_haeuser': h, 'quell_text': _hausText(h, pfHaeuser.length),
        'oeffentlicher_port': null, 'ausgang': null, 'bezeichnung': '${k['bezeichnung']}'.trim(), 'status': 'beantragt', 'erstellt_von': 'technik@example.org',
        'bewilligt_von': null, 'bewilligt_am': null, 'ablehnung_grund': null, 'fehler': null, 'hinweis': null,
        'erreichbar': [
          {'wo': 'GBT', 'adresse': '${k['ziel_ip']}:$port'},
        ],
      };
      pf.insert(0, z);
      return _pfEinrichten(z);
    }
    if (p == '/api/isp/portfreigaben/abgleich' && methode == 'POST') {
      if (!abgleichFehler) return (status: 200, json: {'ok': true, 'udm': 'ok', 'router': <Object>[], 'fehler': <Object>[]});
      abgleichFehler = false;
      return (status: 502, json: {'ok': false, 'udm': null, 'router': <Object>[], 'fehler': ['UDM: nicht erreichbar']});
    }
    final m = RegExp(r'^/api/isp/portfreigaben/(\d+)(/bewilligen|/ablehnen)?$').firstMatch(p);
    if (m == null) return _nein(404, 'Nicht gefunden: $methode $p');
    final z = pf.where((x) => '${x['id']}' == m.group(1)).firstOrNull;
    if (z == null) return _nein(404, 'Portweiterleitung nicht gefunden');
    final offen = z['status'] == 'beantragt' || z['status'] == 'fehler';
    if (m.group(2) == null && methode == 'DELETE') {
      pf.remove(z);
      return _ok;
    }
    if (m.group(2) == '/bewilligen' && methode == 'POST') {
      if (!offen) return _nein(409, 'Status «${z['status']}» — Häuser nur vor dem Einrichten änderbar');
      final h = haeuser();
      if (z['umfang'] == 'gbt' && h.isEmpty) return _nein(400, 'Mindestens ein Haus wählen, aus dem zugegriffen werden darf');
      z
        ..['quell_haeuser'] = h
        ..['quell_text'] = _hausText(h, pfHaeuser.length);
      return _pfEinrichten(z);
    }
    if (m.group(2) == '/ablehnen' && methode == 'POST') {
      final grund = '${k['grund'] ?? ''}'.trim();
      if (grund.isEmpty || grund.length > 500) return _nein(400, 'Grund fehlt oder ist ungültig (höchstens 500 Zeichen)');
      if (!offen) return _nein(409, 'Status «${z['status']}» — aktive bitte löschen');
      z
        ..['status'] = 'abgelehnt'
        ..['ablehnung_grund'] = grund
        ..['fehler'] = null;
      return _ok;
    }
    return _nein(404, 'Nicht gefunden: $methode $p');
  }

  /// Wie der Server (nextHopPruefen), soweit es die App betrifft; der Wortlaut ist der der Attrappe.
  static String? _nextHop(Object? v) {
    final s = '${v ?? ''}'.trim().toLowerCase();
    if (s.isEmpty) return null;
    return RegExp(r'^2[0-9a-f]{3}:[0-9a-f:]+$').hasMatch(s) ? s : null;
  }

  ApiAntwort _v6Vergeben(Map<String, dynamic> z, String nextHop) {
    if (z['geraet_ip'] == null) return _nein(409, 'Das Gerät hat keine Reservierung mehr am Anschluss');
    if (routeFehler) {
      routeFehler = false;
      return _nein(502, 'UDM-Route nicht angelegt: Zeit abgelaufen — nichts vergeben');
    }
    z
      ..['status'] = 'aktiv'
      ..['praefix'] = v6Frei
      ..['praefix_historie'] = v6Frei
      ..['next_hop'] = nextHop
      ..['bearbeitet_von'] = 'technik@example.org'
      ..['bearbeitet_am'] = '2026-12-23T18:00:00Z';
    return (
      status: 200,
      json: {
        'ok': true, 'praefix': v6Frei, 'next_hop': nextHop,
        'udm_route': {'aktion': 'anlegen', 'name': 'client-router', 'netz': v6Frei, 'nexthop': nextHop},
      },
    );
  }

  ApiAntwort _v6Technik(String methode, String p, Map<dynamic, dynamic> k) {
    Map<String, dynamic> vorschlag(Map<String, dynamic> z) =>
        (v6Geraete[z['subscriber_id']] ?? const []).where((g) => g['mac'] == z['geraet_mac']).firstOrNull?['vorschlag'] as Map<String, dynamic>? ??
        {'nexthop': null, 'quelle': null, 'hinweis': null, 'gesehen': <String>[], 'hausnetz64': null};
    if (p == '/api/isp/ipv6-client' && methode == 'GET') {
      return (
        status: 200,
        json: {
          'offen': v6.where((z) => z['status'] == 'beantragt').length,
          'antraege': [
            for (final z in v6) {...z, if (z['status'] == 'beantragt') ...{'vorschlag': vorschlag(z), 'naechstes_praefix': v6Frei}},
          ],
        },
      );
    }
    if (p == '/api/isp/ipv6-client' && methode == 'POST') {
      final sid = k['subscriber_id'];
      final mac = '${k['mac'] ?? ''}'.trim().toLowerCase();
      if (sid is! int || !RegExp(r'^[0-9a-f]{2}(:[0-9a-f]{2}){5}$').hasMatch(mac)) return _nein(400, 'Anschluss und Gerät (MAC) angeben');
      final nh = _nextHop(k['next_hop']);
      if (nh == null) return _nein(400, 'Next Hop muss eine globale IPv6-Adresse sein');
      final g = (v6Geraete[sid] ?? const []).where((x) => x['mac'] == mac).firstOrNull;
      if (g == null) return _nein(400, 'Das Gerät hat keine Reservierung an diesem Anschluss und ist nicht der Router am Anschluss');
      if (v6.any((z) => z['subscriber_id'] == sid && z['geraet_mac'] == mac && (z['status'] == 'beantragt' || z['status'] == 'aktiv'))) {
        return _nein(409, 'Für dieses Gerät gibt es schon einen offenen oder aktiven Antrag — dort bestätigen');
      }
      final s = anschluesse.where((x) => x['id'] == sid).firstOrNull;
      final z = <String, dynamic>{
        'id': _naechsterV6, 'subscriber_id': sid, 'geraet_mac': mac, 'geraet_bezeichnung': g['bezeichnung'], 'geraet_ip': g['ip'], 'status': 'beantragt',
        'praefix': null, 'praefix_historie': null, 'wohnung_bezeichnung': s?['wohnung_bezeichnung'], 'haus': 9, 'anschluss_status': s?['status'],
        'ablehnung_grund': null, 'created_at': '2026-12-23T18:00:00Z', 'bearbeitet_am': null, 'bearbeitet_von': null, 'next_hop': null,
        'erstellt_von': 'technik@example.org',
      };
      final r = _v6Vergeben(z, nh);
      // nichts vergeben -> kein Antrag bleibt haengen
      if (r.status != 200) return r;
      _naechsterV6++;
      v6.insert(0, z);
      return (status: 200, json: {...r.json as Map<String, dynamic>, 'id': z['id']});
    }
    final gm = RegExp(r'^/api/isp/ipv6-client/geraete/(\d+)$').firstMatch(p);
    if (gm != null && methode == 'GET') {
      final g = v6Geraete[int.parse(gm.group(1)!)];
      if (g == null) return _nein(404, 'Anschluss nicht gefunden');
      return (status: 200, json: {'haus': 9, 'naechstes_praefix': v6Frei, 'geraete': g});
    }
    final m = RegExp(r'^/api/isp/ipv6-client/(\d+)/(bestaetigen|next-hop|ablehnen|entziehen)$').firstMatch(p);
    if (m == null || methode != 'POST') return _nein(404, 'Nicht gefunden: $methode $p');
    final z = v6.where((x) => '${x['id']}' == m.group(1)).firstOrNull;
    switch (m.group(2)) {
      case 'bestaetigen':
        final nh = _nextHop(k['next_hop']);
        if (nh == null) return _nein(400, 'Next Hop muss eine globale IPv6-Adresse sein');
        if (z == null) return _nein(404, 'Antrag nicht gefunden');
        if (z['status'] != 'beantragt') return _nein(409, 'Status «${z['status']}» — nur offene Anträge bestätigen');
        return _v6Vergeben(z, nh);
      case 'next-hop':
        final nh = _nextHop(k['next_hop']);
        if (nh == null) return _nein(400, 'Next Hop muss eine globale IPv6-Adresse sein');
        if (z == null) return _nein(404, 'Antrag nicht gefunden');
        if (z['status'] != 'aktiv') return _nein(409, 'Nur bei aktiven Präfixen');
        if (routeFehler) {
          routeFehler = false;
          return _nein(500, 'UDM nicht erreichbar');
        }
        z
          ..['next_hop'] = nh
          ..['bearbeitet_am'] = '2026-12-23T18:00:00Z';
        return (status: 200, json: {'ok': true, 'next_hop': nh});
      case 'ablehnen':
        final grund = '${k['grund'] ?? ''}'.trim();
        if (grund.isEmpty || grund.length > 500) return _nein(400, 'Grund fehlt oder ist ungültig (höchstens 500 Zeichen)');
        if (z == null || z['status'] != 'beantragt') return _nein(409, 'Nur offene Anträge ablehnen (aktive entziehen)');
        z
          ..['status'] = 'abgelehnt'
          ..['ablehnung_grund'] = grund
          ..['bearbeitet_von'] = 'technik@example.org'
          ..['bearbeitet_am'] = '2026-12-23T18:00:00Z';
        return _ok;
      default:
        if (z == null) return _nein(404, 'Antrag nicht gefunden');
        if (z['status'] != 'aktiv') return _nein(409, 'Nur aktive Präfixe entziehen');
        if (routeFehler) {
          routeFehler = false;
          return _nein(502, 'UDM-Route nicht gelöscht: Zeit abgelaufen — Präfix bleibt vergeben');
        }
        z
          ..['status'] = 'entzogen'
          ..['praefix'] = null
          ..['bearbeitet_von'] = 'technik@example.org'
          ..['bearbeitet_am'] = '2026-12-23T18:00:00Z';
        return (status: 200, json: {'ok': true, 'routen_geloescht': 1});
    }
  }

  /// Zeile der Liste, wie der Server sie der Technik schickt: mit den Angaben des Routers, ohne das Passwort.
  Map<String, dynamic> _netzZeile(Map<String, dynamic> z) {
    final r = router.where((x) => x['id'] == z['assigned_router_id']).firstOrNull;
    return {
      ...z,
      'router_client_vlan_id': r?['client_vlan_id'], 'router_bezeichnung': r?['bezeichnung'], 'router_lxc_id': r?['lxc_id'], 'router_art': r?['art'],
      'router_routeros_switch': r?['routeros_switch'], 'wlan_password': null, 'has_wlan_password': netzPasswort.containsKey(z['id']),
      'is_owner': false, 'is_mitnutzer': false,
    };
  }

  /// UniFi-Netz, WLAN-Passwort und Router einrichten; gelingt es, ist das Netz in Betrieb.
  Map<String, dynamic> _netzEinrichten(Map<String, dynamic> z) {
    final id = z['id'] as int;
    final schritte = <Map<String, dynamic>>[
      if (z['unifi_network_id'] == null) {'step': 'unifi_network', 'ok': true, 'unifi_network_id': '65f0aa11bb22cc33dd44ee$id'} else {'step': 'unifi_network', 'ok': true, 'skipped': 'already_exists', 'unifi_network_id': z['unifi_network_id']},
      if (z['with_wlan'] == true) netzPasswort.containsKey(id) ? {'step': 'ppsk', 'ok': true, 'skipped': 'already_set'} : {'step': 'ppsk', 'ok': true},
    ];
    z['unifi_network_id'] ??= '65f0aa11bb22cc33dd44ee$id';
    if (z['with_wlan'] == true) netzPasswort.putIfAbsent(id, () => 'Beispiel-Netz-$id');
    final r = router.where((x) => x['id'] == z['assigned_router_id']).firstOrNull;
    final ct = r != null && r['art'] != 'routeros';
    if (provFehler) {
      provFehler = false;
      return {
        'ok': false, 'steps': schritte, 'has_wlan_password': netzPasswort.containsKey(id), 'unifi_network_id': z['unifi_network_id'],
        'errors': [
          {'step': ct ? 'router_lxc' : 'router_routeros', 'error': 'Router nicht erreichbar'},
        ],
        'router_lxc_script': ct ? '#!/bin/sh\n# Beispiel: Netz $id auf CT ${r['lxc_id']} einrichten\npct exec ${r['lxc_id']} -- usernetz-einrichten ${z['vlan_id']}' : null,
      };
    }
    if (z['kind'] == 'subnet' && r != null) schritte.add({'step': ct ? 'router_lxc' : 'router_routeros', 'ok': true});
    if (z['status'] == 'approved') z['status'] = 'deployed';
    return {'ok': true, 'steps': schritte, 'errors': <Object>[], 'has_wlan_password': netzPasswort.containsKey(id), 'unifi_network_id': z['unifi_network_id'], 'router_lxc_script': null};
  }

  static const _netzAdminFelder = ['status', 'vlan_id', 'subnet_v4', 'ablehnung_grund', 'notizen_technik', 'dhcp_range_from', 'dhcp_range_to', 'dhcp_gateway', 'assigned_router_id'];

  ApiAntwort _netzTechnik(String methode, Map<String, dynamic> z, String zusatz, Map<dynamic, dynamic> k) {
    final id = z['id'] as int;
    if (zusatz == '/wlan-passwort' && methode == 'GET') {
      final pw = netzPasswort[id];
      return pw == null ? _nein(404, 'Für dieses Netz ist kein WLAN-Passwort hinterlegt') : (status: 200, json: {'wlan_password': pw});
    }
    if (zusatz == '/allocation-preview' && methode == 'GET') {
      final r = z['assigned_router_id'] ?? (z['stweg'] == 'RW13' ? 2 : 1);
      return (
        status: 200,
        json: {
          'request_id': id, 'kind': z['kind'], 'with_wlan': z['with_wlan'], 'suggested_vlan_id': z['stweg'] == 'RW13' ? 1306 : 913, 'assigned_router_id': r,
          if (z['kind'] == 'subnet' && !vorschauFehler) 'allocation': {'cidr': '192.168.113.32/28', 'gateway': '192.168.113.33', 'dhcp_from': '192.168.113.34', 'dhcp_to': '192.168.113.46'},
          if (z['kind'] == 'subnet' && vorschauFehler) 'allocation_error': 'Pool des Routers ist erschöpft',
        },
      );
    }
    final laeuft = z['status'] == 'approved' || z['status'] == 'deployed';
    if (zusatz == '/provision-plan' && methode == 'GET') {
      final r = router.where((x) => x['id'] == z['assigned_router_id']).firstOrNull;
      final sub = z['kind'] == 'subnet';
      return (
        status: 200,
        json: {
          'request': {'id': id, 'with_wlan': z['with_wlan']},
          'router': r == null ? null : {'lxc_id': r['lxc_id'], 'art': r['art'], 'routeros_switch': r['routeros_switch'], 'client_vlan_id': r['client_vlan_id'], 'bezeichnung': r['bezeichnung']},
          'issues': [
            if (z['vlan_id'] == null) 'vlan_id fehlt (Antrag noch nicht approved?)',
            if (sub && z['subnet_v4'] == null) 'subnet_v4 fehlt (CIDR z.B. 100.64.99.16/28)',
            if (sub && r == null) 'assigned_router_id fehlt (Tab "Router zuweisen")',
          ],
          'unifi_network_will_be_created': z['unifi_network_id'] == null,
          'ppsk_will_be_added': z['with_wlan'] == true && !netzPasswort.containsKey(id),
          'router_lxc_script': sub && r != null && r['art'] != 'routeros' ? '#!/bin/sh\n# Beispiel: Netz $id auf CT ${r['lxc_id']} einrichten' : null,
        },
      );
    }
    if (zusatz == '/provision' && methode == 'POST') {
      if (!laeuft) return _nein(500, 'Status "${z['status']}" — Antrag muss zuerst approved sein');
      return (status: 200, json: _netzEinrichten(z));
    }
    if (zusatz.isNotEmpty || methode != 'PUT') return _nein(404, 'Nicht gefunden: $methode $zusatz');
    final vlan = k['vlan_id'];
    if (vlan != null && vlan != z['vlan_id']) {
      final doppelt = netzAntraege.where((x) => x['vlan_id'] == vlan && x['id'] != id && (x['status'] == 'approved' || x['status'] == 'deployed')).firstOrNull;
      if (doppelt != null) return _nein(409, 'VLAN-ID $vlan ist bereits an Antrag #${doppelt['id']} vergeben');
    }
    final geaendert = [for (final f in [..._netzAdminFelder, 'mitnutzer_emails', 'deployed_at']) if (k.containsKey(f)) f];
    if (geaendert.isEmpty) return _nein(400, 'Keine Änderungen');
    if (k.containsKey('mitnutzer_emails')) {
      final liste = [for (final e in (k['mitnutzer_emails'] as List? ?? const [])) '$e'.trim().toLowerCase()];
      if (liste.any((e) => !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e))) return _nein(400, 'Ungültige E-Mail-Adresse bei den Mitnutzern');
      z['mitnutzer_emails'] = liste;
    }
    final vorher = z['status'];
    for (final f in _netzAdminFelder) {
      if (k.containsKey(f)) z[f] = k[f] == '' ? null : k[f];
    }
    final wurdeGenehmigt = k['status'] == 'approved' && vorher != 'approved' && vorher != 'deployed';
    final vollstaendig = z['vlan_id'] != null && z['subnet_v4'] != null && z['dhcp_gateway'] != null && z['dhcp_range_from'] != null && z['dhcp_range_to'] != null && z['assigned_router_id'] != null;
    if (wurdeGenehmigt && z['kind'] == 'subnet' && vollstaendig) {
      final p = _netzEinrichten(z);
      return (status: 200, json: {..._netzZeile(z), 'provisioning': p});
    }
    return (status: 200, json: _netzZeile(z));
  }

  /// Ein Antrag der Technik-Liste samt dem Rest des Pfads; null: gehoert nicht hierher.
  ({Map<String, dynamic> zeile, String zusatz})? _netzEinzel(String methode, String p) {
    final m = RegExp(r'^/api/isp/vlan-requests/(\d+)(/wlan-passwort|/allocation-preview|/provision-plan|/provision)?$').firstMatch(p);
    if (m == null || methode == 'DELETE') return null;
    final zusatz = m.group(2) ?? '';
    // Das WLAN-Passwort setzen (PUT) duerfen Bewohner an ihren eigenen Netzen – nicht hier
    if (zusatz == '/wlan-passwort' && methode != 'GET') return null;
    final zeile = netzAntraege.where((x) => '${x['id']}' == m.group(1)).firstOrNull;
    return zeile == null ? null : (zeile: zeile, zusatz: zusatz);
  }

  // ---- Routing am Edge (Reiter «Routing»): Routen und Umleitungen aller ----

  var _naechsteRoute = 90;

  /// Namen, deren DNS schon auf den Edge zeigt: eine Umleitung dorthin ist sofort aktiv.
  final webDnsStimmt = <String>{'neu.rosenweg4303.example'};

  final routen = <Map<String, dynamic>>[
    {
      'id': 71, 'hostname': 'tool.rosenweg4303.example', 'backend_url': 'http://10.0.9.20:8080', 'owner_email': 'technik@example.org', 'wohnung_bezeichnung': null,
      'protocol': 'http', 'entry_point': 'websecure', 'ssl': true, 'auth_required': true, 'active': true, 'preserve_host': true, 'cert_resolver': 'cf',
      'read_timeout_s': 0, 'strip_prefix': null, 'rate_limit_per_min': 120, 'notizen': 'Werkzeug der Technik', 'approval_status': 'approved', 'approval_reason': 'Admin-erstellt',
    },
    {
      'id': 72, 'hostname': 'nas.haus9.example', 'backend_url': 'http://192.168.99.21:5000', 'owner_email': 'erika.muster@example.org', 'wohnung_bezeichnung': 'RW9-3.OG',
      'protocol': 'http', 'entry_point': null, 'ssl': true, 'auth_required': false, 'active': false, 'preserve_host': true, 'cert_resolver': 'cf',
      'read_timeout_s': 0, 'strip_prefix': null, 'rate_limit_per_min': null, 'notizen': null, 'approval_status': 'pending_admin',
      'approval_reason': 'DNS ok — Backend wartet auf Admin-Freigabe', 'created_at': '2026-12-17T09:00:00Z',
    },
    {
      'id': 73, 'hostname': 'mail.verein.example', 'backend_url': '10.0.9.30:993', 'owner_email': null, 'wohnung_bezeichnung': null,
      'protocol': 'tcp_sni', 'entry_point': 'imaps', 'ssl': false, 'auth_required': false, 'active': true, 'preserve_host': true, 'cert_resolver': null,
      'read_timeout_s': 0, 'strip_prefix': null, 'rate_limit_per_min': null, 'notizen': null, 'approval_status': 'approved', 'approval_reason': 'Admin-erstellt',
    },
  ];

  final umleitungen = <Map<String, dynamic>>[
    {
      'id': 81, 'source_host': 'alt.beispiel.example', 'source_path': '/', 'target_url': 'https://www.beispiel.example/neu', 'http_code': 301, 'preserve_path': false,
      'active': true, 'approval_status': 'approved', 'approval_reason': 'Auto-Approval: DNS zeigt auf uns', 'owner_email': 'erika.muster@example.org', 'wohnung_bezeichnung': 'RW9-3.OG',
    },
    {
      'id': 82, 'source_host': 'kurz.verein.example', 'source_path': '/los', 'target_url': 'https://verein.example/anmeldung', 'http_code': 302, 'preserve_path': true,
      'active': false, 'approval_status': 'pending_dns', 'approval_reason': 'DNS zeigt noch nicht auf uns', 'owner_email': 'max@beispiel.example', 'wohnung_bezeichnung': null,
    },
  ];

  /// Routen und Umleitungen aus Sicht der Technik (der Server gibt ihr alle und erlaubt alles).
  /// null: Unterpfade wie die DNS-Pruefung gehoeren der Bewohner-Attrappe.
  /// VPN-Konten aller (Reiter «VPN-Konten»); die eigenen der angemeldeten Person fuehrt die Haupt-Attrappe.
  final vpnKonten = <Map<String, dynamic>>[
    {
      'id': 21, 'user_email': 'anna@example.org', 'bezeichnung': 'Homeoffice', 'assigned_ip': '100.64.99.221', 'active': true, 'gesperrt': false, 'gesperrt_grund': null,
      'schluessel': 'server', 'backend': 'wireguard', 'username': 'peer-21', 'last_connect_at': '2026-12-22T18:05:00Z', 'notizen': 'vlan=99 name=Laptop Anna',
    },
    {
      'id': 22, 'user_email': 'bruno@example.org', 'bezeichnung': null, 'assigned_ip': '100.64.139.222', 'active': true, 'gesperrt': false, 'gesperrt_grund': null,
      'schluessel': 'geraet', 'backend': 'wireguard', 'username': 'peer-22', 'last_connect_at': null, 'notizen': 'vlan=139 name=bruno@example.org',
    },
    {
      'id': 23, 'user_email': 'carla@example.org', 'bezeichnung': 'Altes Handy', 'assigned_ip': '100.64.99.223', 'active': false, 'gesperrt': true,
      'gesperrt_grund': 'kein Wohnsitz mehr', 'schluessel': 'server', 'backend': 'wireguard', 'username': 'peer-23', 'last_connect_at': null, 'notizen': 'vlan=99 name=Handy',
    },
  ];
  var _naechstesVpn = 30;

  /// Antwort von «Zugänge ohne Wohnsitz prüfen».
  Map<String, dynamic> vpnWohnsitz = {
    'wohnen': 1,
    'automatisch_sperren': true,
    'sperren_faellig': <Object>[],
    'melden': [
      {'id': 22, 'user_email': 'bruno@example.org', 'art': 'kein_wohnsitz', 'art_text': 'wohnt nicht (mehr) hier', 'bezeichnung': null, 'assigned_ip': '100.64.139.222', 'vlan': 139, 'station': false},
    ],
  };

  /// ISP-Protokoll, neueste zuerst.
  final ispProtokoll = <Map<String, dynamic>>[
    {'zeit': '2026-12-21T09:30:00Z', 'name': 'Tina Technik', 'email': 'technik@example.org', 'art': 'technik', 'aktion': 'vpn-konfiguration-angesehen', 'ziel': 'VPN #21 · anna@example.org', 'detail': null},
    {'zeit': '2026-12-20T16:00:00Z', 'name': null, 'email': 'technik@example.org', 'art': 'technik', 'aktion': 'wlan-passwort-angesehen', 'ziel': 'Netz 12', 'detail': 'Werkstatt'},
  ];

  /// Personen, die laut Objektverwaltung in einer Wohnung wohnen (E-Mail › Heim-VLAN).
  static const _vpnHeim = {'technik@example.org': 99, 'anna@example.org': 99, 'bruno@example.org': 139, 'dora@example.org': 20};

  static String vpnKonfig(int id) => '[Interface]\nPrivateKey = TECHNIK-PRIVAT-NUR-ATTRAPPE-$id=\nAddress = 100.64.99.$id/32\nDNS = 100.64.99.1\n\n[Peer]\nPublicKey = SERVER-OEFFENTLICH-NUR-ATTRAPPE=\nEndpoint = vpn.example.org:51820\nAllowedIPs = 0.0.0.0/0, ::/0\n';

  /// [darf] = Technik/Praesident. Null = nicht hier (z. B. die eigenen VPN-Konten der Person).
  ApiAntwort? _vpnTechnik(String methode, Uri uri, Map<dynamic, dynamic> k, {required bool darf}) {
    final p = uri.path;
    const basis = '/api/isp/vpn-accounts';
    final nurTechnik = p == '$basis/wohnsitz' || p == '/api/isp/protokoll' || RegExp('^$basis/\\d+/sperren\$').hasMatch(p);
    if (nurTechnik && !darf) return _nein(403, 'Nur Technik/Präsident');
    if (!darf) return null;
    if (methode == 'GET' && p == '$basis/wohnsitz') return (status: 200, json: vpnWohnsitz);
    if (methode == 'GET' && p == '/api/isp/protokoll') return (status: 200, json: {'eintraege': ispProtokoll});
    if (methode == 'GET' && p == basis && uri.queryParameters['nur'] != 'meine') return (status: 200, json: {'vpn_accounts': vpnKonten, 'is_admin': true, 'nur_meine': false});
    // Anlegen aus der Technik-Sicht: ohne VLAN-Wahl und ohne eigenen Schluessel (wie das Formular im ISP-Admin)
    if (methode == 'POST' && p == basis && !k.containsKey('vlan')) {
      final name = '${k['name'] ?? ''}';
      if (!RegExp(r'^[A-Za-z0-9_ .@-]{1,80}$').hasMatch(name)) return _nein(400, 'Name: nur Buchstaben, Ziffern, Leerzeichen und . _ @ - (max. 80)');
      final email = '${k['user_email'] ?? 'technik@example.org'}'.toLowerCase();
      final vlan = _vpnHeim[email];
      if (vlan == null) {
        return _nein(400, 'VPN ins Hausnetz gibt es nur für Personen, die in einer Wohnung wohnen (ab dem Einzugsdatum). In der Objektverwaltung ist für dich keine solche Wohnung erfasst.');
      }
      final id = _naechstesVpn++;
      final zeile = <String, dynamic>{
        'id': id, 'user_email': email, 'bezeichnung': k['bezeichnung'], 'assigned_ip': '100.64.$vlan.$id', 'active': true, 'gesperrt': false, 'gesperrt_grund': null,
        'schluessel': 'server', 'backend': 'wireguard', 'username': 'peer-$id', 'last_connect_at': null, 'notizen': 'vlan=$vlan name=$name',
      };
      vpnKonten.add(zeile);
      return (status: 200, json: {...zeile, 'config': vpnKonfig(id), 'vlan': vlan});
    }
    final m = RegExp('^$basis/(\\d+)(/sperren)?\$').firstMatch(p);
    if (m == null) return null;
    final v = vpnKonten.where((x) => x['id'] == int.parse(m.group(1)!)).firstOrNull;
    // nicht in der Technik-Liste: ein eigenes Konto der angemeldeten Person (Haupt-Attrappe)
    if (v == null) return m.group(2) != null ? _nein(404, 'Nicht gefunden') : null;
    if (m.group(2) != null) {
      if (methode != 'POST') return null;
      if (v['gesperrt'] == true) return (status: 200, json: {'ok': true, 'schon_gesperrt': true});
      final grund = '${k['grund'] ?? ''}'.isEmpty ? 'von der Technik gesperrt' : '${k['grund']}';
      v
        ..['gesperrt'] = true
        ..['active'] = false
        ..['gesperrt_grund'] = grund;
      ispProtokoll.insert(0, {'zeit': '2026-12-23T20:00:00Z', 'name': 'Tina Technik', 'email': 'technik@example.org', 'art': 'technik', 'aktion': 'vpn-gesperrt', 'ziel': 'VPN #${v['id']} · ${v['user_email']}', 'detail': grund});
      return (status: 200, json: {'ok': true});
    }
    if (methode == 'DELETE') {
      vpnKonten.remove(v);
      return (status: 200, json: {'ok': true});
    }
    if (methode == 'PUT') {
      if (!k.containsKey('bezeichnung')) return _nein(400, 'Keine Änderungen');
      v['bezeichnung'] = '${k['bezeichnung'] ?? ''}'.isEmpty ? null : k['bezeichnung'];
      return (status: 200, json: v);
    }
    return null;
  }

  /// Mail-Relays aller (Reiter «Mailserver/PMG»). 1 und 2 sind die Domains, deren Mailboxen der Rosenweg verwaltet.
  final mailRelays = <Map<String, dynamic>>[
    {
      'id': 1, 'domain': 'beispiel.example', 'target_host': '100.64.2.33', 'target_port': 25, 'target_use_mx': false, 'dkim_selector': 'dkim', 'approval_status': 'approved',
      'approval_reason': null, 'active': true, 'notizen': null, 'owner_email': 'technik@example.org', 'mailcow_managed': true, 'allowed_groups': ['r9-eigentuemer'],
      'outbound_via_smarthost': true, 'outbound_this_month': 42, 'smtp2go_dkim_verified': true, 'smtp2go_rpath_verified': true, 'smtp2go_dns_records': <Object>[],
      'smtp2go_last_verify_at': '2026-12-20T08:00:00Z', 'imap_sni_hostname': 'imap.beispiel.example', 'imap_host': '100.64.2.33', 'imap_port': 993,
      'smtps_sni_hostname': 'smtp.beispiel.example', 'smtps_host': '100.64.2.33', 'smtps_port': 465,
    },
    {
      'id': 2, 'domain': 'haus9.example', 'target_host': '100.64.2.33', 'target_port': 25, 'target_use_mx': false, 'dkim_selector': null, 'approval_status': 'approved',
      'approval_reason': null, 'active': true, 'notizen': null, 'owner_email': 'technik@example.org', 'mailcow_managed': true, 'allowed_groups': null,
      'outbound_via_smarthost': false, 'outbound_this_month': 0, 'smtp2go_dkim_verified': false, 'smtp2go_rpath_verified': false, 'smtp2go_dns_records': null,
      'smtp2go_last_verify_at': null, 'imap_sni_hostname': null, 'imap_host': null, 'imap_port': 993, 'smtps_sni_hostname': null, 'smtps_host': null, 'smtps_port': 465,
    },
    {
      'id': 3, 'domain': 'verein.example', 'target_host': 'mail.verein.example', 'target_port': 2525, 'target_use_mx': false, 'dkim_selector': null, 'approval_status': 'pending_admin',
      'approval_reason': 'DNS ok — Ziel wartet auf Admin-Freigabe', 'created_at': '2026-12-16T14:10:00Z', 'active': false, 'notizen': 'Vereinsserver im Keller', 'owner_email': 'anna@example.org', 'mailcow_managed': false,
      'allowed_groups': null, 'outbound_via_smarthost': false, 'outbound_this_month': 0, 'smtp2go_dkim_verified': false, 'smtp2go_rpath_verified': false, 'smtp2go_dns_records': null,
      'smtp2go_last_verify_at': null, 'imap_sni_hostname': 'imap.verein.example', 'imap_host': '100.64.99.40', 'imap_port': 993, 'smtps_sni_hostname': null, 'smtps_host': null, 'smtps_port': 465,
    },
    {
      'id': 4, 'domain': 'neu.example', 'target_host': 'neu.example', 'target_port': 25, 'target_use_mx': true, 'dkim_selector': null, 'approval_status': 'pending_dns',
      'approval_reason': null, 'active': false, 'notizen': null, 'owner_email': 'bruno@example.org', 'mailcow_managed': false, 'allowed_groups': null,
      'outbound_via_smarthost': true, 'outbound_this_month': 0, 'smtp2go_dkim_verified': false, 'smtp2go_rpath_verified': false,
      'smtp2go_dns_records': [
        {'purpose': 'DKIM', 'type': 'CNAME', 'name': 's1._domainkey.neu.example', 'value': 'dkim.smtp2go.example'},
        {'purpose': 'Return-Path', 'type': 'CNAME', 'name': 'em1.neu.example', 'value': 'return.smtp2go.example'},
      ],
      'smtp2go_last_verify_at': null, 'imap_sni_hostname': null, 'imap_host': null, 'imap_port': 993, 'smtps_sni_hostname': null, 'smtps_host': null, 'smtps_port': 465,
    },
  ];
  var _naechstesRelay = 10;

  /// Tests: zeigt der MX der Domain auf den Mailfilter? Scheitert der Versanddienst bzw. der Mailserver?
  bool mailMxStimmt = false;
  String? smarthostFehler;
  String? mailcowFehler;

  /// Mailbox-Antraege und Mailboxen aller. 62 ist geteilt (die Technik sieht das Anfangspasswort), 63 persoenlich.
  final mailboxen = <Map<String, dynamic>>[
    {
      'id': 61, 'relay_id': 1, 'local_part': 'anna', 'domain': 'beispiel.example', 'status': 'pending', 'auto_approved': false, 'antragsteller_email': 'anna@example.org',
      'assigned_user_email': 'anna@example.org', 'full_name': 'Anna Beispiel', 'quota_mb': 2048, 'approved_by': null, 'notizen': 'für die Arbeit', 'approval_reason': null,
      'initial_password': null, 'has_initial_password': false, 'created_at': '2026-12-22T19:00:00Z',
    },
    {
      'id': 62, 'relay_id': 2, 'local_part': 'waschkueche', 'domain': 'haus9.example', 'status': 'approved', 'auto_approved': false, 'antragsteller_email': 'technik@example.org',
      'assigned_user_email': null, 'full_name': 'Waschküche', 'quota_mb': 1024, 'approved_by': 'technik@example.org', 'notizen': null, 'approval_reason': null,
      'initial_password': 'Beispiel-Shared-1234', 'has_initial_password': true,
    },
    {
      'id': 63, 'relay_id': 1, 'local_part': 'carla', 'domain': 'beispiel.example', 'status': 'approved', 'auto_approved': true, 'antragsteller_email': 'carla@example.org',
      'assigned_user_email': 'carla@example.org', 'full_name': null, 'quota_mb': 1024, 'approved_by': null, 'notizen': null, 'approval_reason': null,
      'initial_password': null, 'has_initial_password': true,
    },
    {
      'id': 64, 'relay_id': 1, 'local_part': 'info', 'domain': 'beispiel.example', 'status': 'rejected', 'auto_approved': false, 'antragsteller_email': 'bruno@example.org',
      'assigned_user_email': 'bruno@example.org', 'full_name': null, 'quota_mb': 1024, 'approved_by': 'technik@example.org', 'notizen': null, 'approval_reason': 'Funktionsadresse',
      'initial_password': null, 'has_initial_password': false,
    },
  ];
  var _naechsteMailbox = 70;

  static const _personen = <Map<String, dynamic>>[
    {'email': 'anna@example.org', 'name': 'Anna Beispiel'},
    {'email': 'bruno@example.org', 'name': 'Bruno Muster'},
    {'email': 'carla@example.org', 'name': null},
  ];

  /// [darf] = Technik/Praesident. Null = nicht hier (Bewohner-Sicht der Haupt-Attrappe).
  ApiAntwort? _mailTechnik(String methode, Uri uri, Map<dynamic, dynamic> k, {required bool darf}) {
    final p = uri.path;
    final nurTechnik = p == '/api/isp/user-search' ||
        p == '/api/isp/admin-create-mailbox' ||
        RegExp(r'^/api/isp/mailbox-requests/\d+/(approve|reject)$').hasMatch(p) ||
        RegExp(r'^/api/isp/mail-relays/\d+/smarthost$').hasMatch(p);
    if (nurTechnik && !darf) return _nein(403, 'Nur für Technik oder Präsident');
    if (!darf) return null;
    if (methode == 'GET' && p == '/api/isp/mail-relays') return (status: 200, json: {'mail_relays': mailRelays, 'is_admin': true, 'current_month': '2026-12'});
    if (methode == 'GET' && p == '/api/isp/mailbox-requests' && uri.queryParameters['nur'] != 'meine') {
      return (status: 200, json: {'requests': mailboxen, 'is_admin': true, 'nur_meine': false});
    }
    if (methode == 'GET' && p == '/api/isp/user-search') {
      final q = (uri.queryParameters['q'] ?? '').trim().toLowerCase();
      return (status: 200, json: {'users': q.length < 2 ? <Object>[] : [for (final u in _personen) if ('${u['email']} ${u['name'] ?? ''}'.toLowerCase().contains(q)) u]});
    }
    if (methode == 'POST' && p == '/api/isp/admin-create-mailbox') {
      final lokal = '${k['local_part'] ?? ''}'.toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '');
      if (k['relay_id'] == null || lokal.isEmpty) return _nein(400, 'relay_id + local_part Pflicht');
      final r = mailRelays.where((r) => r['id'] == k['relay_id']).firstOrNull;
      if (r == null) return _nein(404, 'Mail-Relay nicht gefunden');
      if (r['mailcow_managed'] != true) return _nein(400, 'Domain nicht von Rosenweg verwaltet');
      if (mailboxen.any((m) => m['local_part'] == lokal && m['domain'] == r['domain'])) return _nein(409, 'Diese Mailbox existiert bereits');
      if (mailcowFehler != null) return _nein(502, mailcowFehler!);
      final person = '${k['assigned_user_email'] ?? ''}'.trim().toLowerCase();
      final zeile = <String, dynamic>{
        'id': _naechsteMailbox++, 'relay_id': r['id'], 'local_part': lokal, 'domain': r['domain'], 'status': 'approved', 'auto_approved': false,
        'antragsteller_email': 'technik@example.org', 'assigned_user_email': person.isEmpty ? null : person, 'full_name': k['full_name'], 'quota_mb': k['quota_mb'] ?? 1024,
        'approved_by': 'technik@example.org', 'notizen': k['notizen'], 'approval_reason': null,
        'initial_password': person.isEmpty ? 'Beispiel-Direkt-2468' : null, 'has_initial_password': true,
      };
      mailboxen.insert(0, zeile);
      return (status: 200, json: {...zeile, 'username': '$lokal@${r['domain']}'});
    }
    final box = RegExp(r'^/api/isp/mailbox-requests/(\d+)(/[a-z-]+)?$').firstMatch(p);
    if (box != null) {
      final m = mailboxen.where((m) => m['id'] == int.parse(box.group(1)!)).firstOrNull;
      // nicht in der Technik-Liste: eine eigene Mailbox der angemeldeten Person (Haupt-Attrappe)
      if (m == null) return null;
      final adresse = '${m['local_part']}@${m['domain']}';
      final geteilt = m['assigned_user_email'] == null;
      switch ('$methode ${box.group(2) ?? ''}') {
        case 'DELETE ':
          mailboxen.remove(m);
          return (status: 200, json: {'ok': true});
        case 'POST /approve':
          if (m['status'] == 'approved') return _nein(400, 'Bereits approved');
          if (mailcowFehler != null) return _nein(502, mailcowFehler!);
          m
            ..['status'] = 'approved'
            ..['approved_by'] = 'technik@example.org'
            ..['approval_reason'] = '${k['reason'] ?? ''}'.isEmpty ? null : k['reason']
            ..['initial_password'] = geteilt ? 'Beispiel-Neu-1357' : null
            ..['has_initial_password'] = true;
          return (status: 200, json: {'ok': true, 'username': adresse, 'assigned': !geteilt, if (geteilt) 'initial_password': 'Beispiel-Neu-1357' else 'msg': 'Initial-PW liegt für den User unter "Meine Mailboxen" bereit'});
        case 'POST /reject':
          m
            ..['status'] = 'rejected'
            ..['approved_by'] = 'technik@example.org'
            ..['approval_reason'] = '${k['reason'] ?? ''}'.isEmpty ? null : k['reason'];
          return (status: 200, json: {'ok': true});
        case 'POST /reset-password':
          if (m['status'] != 'approved') return _nein(400, 'Mailbox ist nicht aktiv');
          m
            ..['initial_password'] = geteilt ? 'Beispiel-Zurueck-9753' : null
            ..['has_initial_password'] = true;
          return (status: 200, json: {'ok': true, if (geteilt) 'new_password': 'Beispiel-Zurueck-9753' else 'msg': 'Neues PW liegt für den User unter "Meine Mailboxen" bereit'});
        case 'POST /clear-password':
          m
            ..['initial_password'] = null
            ..['has_initial_password'] = false;
          return (status: 200, json: {'ok': true});
      }
      return _nein(404, 'Nicht gefunden: $methode $p');
    }
    if (methode == 'POST' && p == '/api/isp/mail-relays') {
      if ('${k['domain'] ?? ''}'.isEmpty || '${k['target_host'] ?? ''}'.isEmpty) return _nein(400, 'domain + target_host Pflicht');
      if (mailRelays.any((r) => r['domain'] == k['domain'])) return _nein(409, 'Domain bereits registriert');
      final zeile = <String, dynamic>{
        ...mailRelays[1],
        for (final e in k.entries) '${e.key}': e.value,
        'id': _naechstesRelay++,
        'owner_email': k['owner_email'] ?? 'technik@example.org',
        // auch fuer die Technik entscheidet die DNS-Pruefung (ohne skip_approval)
        'approval_status': mailMxStimmt ? 'approved' : 'pending_dns',
        'approval_reason': null,
        'active': mailMxStimmt,
        'outbound_via_smarthost': false,
      };
      mailRelays.add(zeile);
      return (status: 200, json: zeile);
    }
    final rel = RegExp(r'^/api/isp/mail-relays/(\d+)(/[a-z/-]+)?$').firstMatch(p);
    if (rel == null) return null;
    final r = mailRelays.where((r) => r['id'] == int.parse(rel.group(1)!)).firstOrNull;
    if (r == null) return _nein(404, 'Nicht gefunden');
    switch ('$methode ${rel.group(2) ?? ''}') {
      case 'PUT ':
        if (k.isEmpty) return _nein(400, 'Keine Änderungen');
        for (final e in k.entries) {
          r['${e.key}'] = e.value;
        }
        return (status: 200, json: r);
      case 'DELETE ':
        mailRelays.remove(r);
        return (status: 200, json: {'ok': true});
      case 'POST /smarthost':
        if (k['enable'] != true) {
          r['outbound_via_smarthost'] = false;
          return (status: 200, json: {'ok': true, 'outbound_via_smarthost': false});
        }
        if (smarthostFehler != null) return _nein(502, smarthostFehler!);
        r
          ..['outbound_via_smarthost'] = true
          ..['smtp2go_dkim_verified'] = false
          ..['smtp2go_rpath_verified'] = false
          ..['smtp2go_dns_records'] = [
            {'purpose': 'DKIM', 'type': 'CNAME', 'name': 's1._domainkey.${r['domain']}', 'value': 'dkim.smtp2go.example'},
          ]
          ..['smtp2go_last_verify_at'] = '2026-12-23T20:00:00Z';
        return (status: 200, json: {'ok': true, 'outbound_via_smarthost': true});
      case 'POST /smarthost/recheck':
        if (r['outbound_via_smarthost'] != true) return _nein(400, 'Smarthost ist für diese Domain nicht aktiviert');
        if (smarthostFehler != null) return _nein(502, smarthostFehler!);
        r
          ..['smtp2go_dkim_verified'] = true
          ..['smtp2go_rpath_verified'] = true
          ..['smtp2go_last_verify_at'] = '2026-12-23T20:00:00Z';
        return (status: 200, json: {'status': <String, dynamic>{}});
      case 'POST /recheck-dns':
        if (!mailMxStimmt) {
          return (status: 200, json: {'matches': false, 'erwartet': 'pmg.rosenweg4303.ch', 'mx': [{'exchange': 'mx.fremd.example', 'priority': 10}]});
        }
        r
          ..['approval_status'] = 'pending_admin'
          ..['approval_reason'] = 'DNS ok — Ziel wartet auf Admin-Freigabe';
        return (status: 200, json: {'matches': true, 'erwartet': 'pmg.rosenweg4303.ch', 'mx': [{'exchange': 'pmg.rosenweg4303.ch', 'priority': 10}], 'updated': {'approval_status': 'pending_admin', 'active': false}});
    }
    return _nein(404, 'Nicht gefunden: $methode $p');
  }

  /// Wartungen und Stoerungen (Reiter «Wartungen»), in der Reihenfolge des Servers: laufend, geplant, abgeschlossen.
  final wartungen = <Map<String, dynamic>>[
    {
      'id': 11, 'title': 'Glasfaser-Störung Haus 9', 'description': 'Der Anbieter sucht den Fehler.', 'severity': 'critical', 'status': 'active', 'scope': {'houses': [9]},
      'start_at': '2026-12-23T08:00:00Z', 'end_at': null, 'notify_email': true, 'notify_whatsapp': true, 'notify_lead_time_minutes': 0, 'auto_source': 'manual',
      'notify_email_pre_at': null, 'notify_start_at': '2026-12-23T08:01:00Z', 'notify_end_at': null,
    },
    {
      'id': 12, 'title': 'Switch-Tausch RW13', 'description': null, 'severity': 'info', 'status': 'planned', 'scope': {'houses': [13], 'vlans': [139]},
      'start_at': '2026-12-28T05:00:00Z', 'end_at': '2026-12-28T06:00:00Z', 'notify_email': true, 'notify_whatsapp': false, 'notify_lead_time_minutes': 60, 'auto_source': 'manual',
      'notify_email_pre_at': null, 'notify_start_at': null, 'notify_end_at': null,
    },
    {
      'id': 13, 'title': 'UniFi-Update AP RW9-3.OG', 'description': null, 'severity': 'warning', 'status': 'completed', 'scope': {'all': true},
      'start_at': '2026-12-20T02:00:00Z', 'end_at': '2026-12-20T02:10:00Z', 'notify_email': false, 'notify_whatsapp': false, 'notify_lead_time_minutes': 60,
      'auto_source': 'unifi_device_update', 'notify_email_pre_at': '2026-12-20T01:00:00Z', 'notify_start_at': '2026-12-20T02:00:00Z', 'notify_end_at': '2026-12-20T02:10:00Z',
    },
  ];
  var _naechsteWartung = 20;

  /// Meldungen der Proxmox-Hosts (Reiter «Host-Meldungen»), neueste zuerst.
  final hostMeldungen = <Map<String, dynamic>>[
    {'id': 33, 'host': 'pve3', 'severity': 'warning', 'subject': 'Backup dauerte lange', 'body': null, 'received_at': '2026-12-23T03:10:00Z', 'read_at': null},
    {'id': 32, 'host': 'pve1', 'severity': 'info', 'subject': 'cron: apt-daily', 'body': 'Nichts zu tun.', 'received_at': '2026-12-22T06:00:00Z', 'read_at': '2026-12-22T07:00:00Z'},
    {'id': 31, 'host': 'pve2', 'severity': 'error', 'subject': 'ZFS pool degraded', 'body': 'pool: tank\nstate: DEGRADED', 'received_at': '2026-12-21T22:00:00Z', 'read_at': null},
  ];

  /// Tests: der Server lehnt Wartungen und Host-Meldungen ab (Rolle entzogen).
  bool meldungenVerboten = false;

  /// [darf] = Technik/Praesident. Die oeffentliche Liste (/public) fuehrt die Haupt-Attrappe.
  ApiAntwort? _meldungenTechnik(String methode, Uri uri, Map<dynamic, dynamic> k, {required bool darf}) {
    final p = uri.path;
    final w = RegExp(r'^/api/isp/maintenance(?:/(\d+)(/notify)?)?$').firstMatch(p);
    final h = RegExp(r'^/api/pve-messages(?:/(read|\d+))?$').firstMatch(p);
    if (w == null && h == null) return null;
    final erlaubt = darf && !meldungenVerboten;
    if (h != null) {
      if (!erlaubt) return _nein(403, 'Nur Admin');
      if (methode == 'GET' && h.group(1) == null) {
        return (status: 200, json: {'messages': hostMeldungen, 'unread': hostMeldungen.where((m) => m['read_at'] == null).length});
      }
      if (methode == 'POST' && h.group(1) == 'read') {
        final ids = k['ids'] is List ? (k['ids'] as List) : null;
        for (final m in hostMeldungen) {
          if (m['read_at'] == null && (ids == null || ids.isEmpty || ids.contains(m['id']))) m['read_at'] = '2026-12-23T20:00:00Z';
        }
        return (status: 200, json: {'ok': true});
      }
      if (methode == 'DELETE' && int.tryParse(h.group(1) ?? '') != null) {
        hostMeldungen.removeWhere((m) => m['id'] == int.parse(h.group(1)!));
        return (status: 200, json: {'ok': true});
      }
      return _nein(404, 'Nicht gefunden: $methode $p');
    }
    if (methode == 'GET' && w!.group(1) == null) {
      // ohne Schreibrecht: nur Laufendes und Geplantes in Kurzform, kein 403
      if (!erlaubt) {
        return (status: 200, json: {'maintenance': [for (final m in wartungen) if (m['status'] == 'active' || m['status'] == 'planned') {'id': m['id'], 'title': m['title'], 'status': m['status']}], 'can_write': false});
      }
      return (status: 200, json: {'maintenance': wartungen, 'can_write': true});
    }
    if (!erlaubt) return _nein(403, 'Nur Technik oder Präsident');
    if (w!.group(1) == null) {
      if (methode != 'POST') return _nein(404, 'Nicht gefunden: $methode $p');
      if ('${k['title'] ?? ''}'.isEmpty) return _nein(400, 'title Pflicht');
      final zeile = <String, dynamic>{
        'auto_source': 'manual', 'notify_email_pre_at': null, 'notify_start_at': null, 'notify_end_at': null,
        for (final e in k.entries) '${e.key}': e.value,
        'id': _naechsteWartung++,
      };
      wartungen.insert(0, zeile);
      return (status: 200, json: zeile);
    }
    final m = wartungen.where((m) => m['id'] == int.parse(w.group(1)!)).firstOrNull;
    if (m == null) return _nein(404, 'Nicht gefunden');
    if (w.group(2) != null) {
      if (methode != 'POST') return _nein(404, 'Nicht gefunden: $methode $p');
      final art = uri.queryParameters['kind'] ?? 'pre';
      if (!const ['pre', 'start', 'end'].contains(art)) return _nein(400, 'kind muss pre|start|end sein');
      m[art == 'pre' ? 'notify_email_pre_at' : (art == 'start' ? 'notify_start_at' : 'notify_end_at')] = '2026-12-23T20:00:00Z';
      return (status: 200, json: {'ok': true, 'kind': art, 'email': {'sent': m['notify_email'] == true ? 12 : 0}, 'whatsapp': {'sent': m['notify_whatsapp'] == true ? 5 : 0}});
    }
    if (methode == 'DELETE') {
      wartungen.remove(m);
      return (status: 200, json: {'ok': true});
    }
    if (methode == 'PUT') {
      final vorher = m['status'];
      for (final e in k.entries) {
        m['${e.key}'] = e.value;
      }
      // wie der Server: der Wechsel des Status verschickt die Start- bzw. Ende-Meldung
      if (vorher != 'active' && m['status'] == 'active') m['notify_start_at'] = '2026-12-23T20:00:00Z';
      if (vorher != 'completed' && m['status'] == 'completed') m['notify_end_at'] = '2026-12-23T20:00:00Z';
      return (status: 200, json: m);
    }
    return _nein(404, 'Nicht gefunden: $methode $p');
  }

  /// Access Points (Reiter «Access Points»), wie GET /api/accesspoints/ sie listet.
  final accesspoints = <Map<String, dynamic>>[
    {
      'id': 1, 'name': 'Keller Haus 9', 'dns_name': 'ap-keller-haus-9.rosenweg.example', 'adresse': '10.9.0.41', 'reserviert': true, 'erstellt_am': '2026-11-02T09:00:00Z',
      'erstellt_von': 'technik@beispiel.example', 'modus': 'siedlung', 'anschluss': 'eth0', 'status': 'aktiv', 'code_offen_bis': null, 'netze': <int>[],
      'letzter_abgleich_am': '2026-12-23T19:00:00Z', 'letzte_ip': '10.9.0.41', 'abbild': 'testrouter-20261220-abc1234-x86', 'update_jetzt': false, 'update_modus': 'auto', 'vorkoster': true,
    },
    {
      'id': 2, 'name': 'Ferienhaus', 'dns_name': null, 'adresse': null, 'reserviert': false, 'erstellt_am': '2026-12-01T09:00:00Z', 'erstellt_von': null, 'modus': 'tunnel', 'anschluss': null,
      'status': 'aktiv', 'code_offen_bis': null, 'netze': [139, 140, 141], 'letzter_abgleich_am': '2026-12-23T18:30:00Z', 'letzte_ip': '203.0.113.7', 'abbild': null, 'update_jetzt': true,
      'update_modus': 'halten', 'vorkoster': false,
    },
    {
      'id': 3, 'name': 'Werkstatt', 'dns_name': null, 'adresse': null, 'reserviert': false, 'erstellt_am': '2026-12-23T08:00:00Z', 'erstellt_von': 'technik@beispiel.example', 'modus': 'tunnel',
      'anschluss': null, 'status': 'wartet', 'code_offen_bis': '2026-12-24T08:00:00Z', 'netze': <int>[], 'letzter_abgleich_am': null, 'letzte_ip': null, 'abbild': null, 'update_jetzt': false,
      'update_modus': 'auto', 'vorkoster': false,
    },
    {
      'id': 4, 'name': 'Alt', 'dns_name': null, 'adresse': null, 'reserviert': false, 'erstellt_am': '2026-06-01T08:00:00Z', 'erstellt_von': null, 'modus': 'tunnel', 'anschluss': null,
      'status': 'gesperrt', 'code_offen_bis': null, 'netze': <int>[], 'letzter_abgleich_am': '2026-10-01T08:00:00Z', 'letzte_ip': null, 'abbild': null, 'update_jetzt': false, 'update_modus': 'auto',
      'vorkoster': false,
    },
  ];
  var _naechsterAp = 10;

  /// Stand der Abbilder: das neueste liegt beim Vorkoster, das vorige ist freigegeben.
  Map<String, dynamic>? apAbbilder = {
    'neuestes': 'testrouter-20261222-def5678-x86',
    'laeufe': [
      {'kennung': 'testrouter-20261222-def5678-x86', 'freigegeben_am': null, 'erste_meldung': '2026-12-23T03:10:00Z', 'letzte_meldung': '2026-12-23T19:00:00Z'},
      {'kennung': 'testrouter-20261220-abc1234-x86', 'freigegeben_am': '2026-12-21T04:00:00Z', 'erste_meldung': '2026-12-20T03:10:00Z', 'letzte_meldung': '2026-12-22T03:00:00Z'},
    ],
    'stabil_h': 24,
  };

  /// Tests: der Tunnel laesst sich beim Sperren nicht entfernen (wg-control nicht erreichbar).
  bool apTunnelBleibt = false;

  /// Tests: der Server lehnt die Access Points ab (Rolle entzogen).
  bool apVerboten = false;

  /// Alle WLAN-Passwoerter (GET /api/wifi?alle=1), in der Reihenfolge von UniFi.
  final wlanAlle = <Map<String, dynamic>>[
    {'network': 'RW9-Clients', 'vlan': 99, 'password': 'Beispiel-Haus9-Passwort'},
    {'network': 'RW13-Clients', 'vlan': 139, 'password': 'Beispiel-Haus13-Passwort'},
    {'network': 'muster-privat', 'vlan': 1203, 'password': 'Beispiel-Privat-Passwort'},
    {'network': null, 'vlan': null, 'password': 'Beispiel-Ohne-Netz'},
  ];

  /// Zahl der Abrufe aller WLAN-Passwoerter (der Server haelt jeden im Protokoll fest).
  int wlanAlleAbrufe = 0;

  /// Tests: die Person hat keine Admin-Rechte – Verbindungsnachweis, DMARC und Netzwerk geben 403.
  bool netzOhneAdmin = false;

  /// Verbindungsprotokoll (GET /api/connections), neueste zuerst.
  final verbindungen = <Map<String, dynamic>>[
    {'timestamp': '2026-12-23T08:15:30Z', 'event_type': 'connect', 'mac': 'aa:bb:cc:00:00:01', 'ip': '10.9.1.23', 'hostname': 'laptop-muster', 'network_name': 'RW9-Clients', 'vlan': 99, 'ap_name': 'AP-RW9-EG', 'is_wired': false},
    {'timestamp': '2026-12-22T19:02:11Z', 'event_type': 'disconnect', 'mac': 'aa:bb:cc:00:00:01', 'ip': '10.9.1.23', 'hostname': 'laptop-muster', 'network_name': 'RW9-Clients', 'vlan': 99, 'ap_name': 'AP-RW9-EG', 'is_wired': false},
    {'timestamp': '2026-12-22T07:40:00Z', 'event_type': 'dhcp', 'mac': 'aa:bb:cc:00:00:02', 'ip': '10.13.1.40', 'hostname': null, 'network_name': 'RW13-Clients', 'vlan': 139, 'ap_name': null, 'is_wired': true},
    {'timestamp': '2026-12-20T12:00:00Z', 'event_type': 'snapshot', 'mac': 'aa:bb:cc:00:00:03', 'ip': null, 'hostname': '=SUMME(A1)', 'network_name': 'muster-privat', 'vlan': 1203, 'ap_name': null, 'is_wired': false},
  ];

  /// DMARC-Berichte (GET /api/dmarc/reports).
  final dmarc = <Map<String, dynamic>>[
    {
      'org': 'google.com',
      'reportId': '1001',
      'dateRange': {'begin': '2026-12-21T00:00:00.000Z', 'end': '2026-12-21T23:59:59.000Z'},
      'domain': 'rosenweg4303.ch',
      'policy': {'p': 'quarantine', 'dkim': 's', 'spf': 's'},
      'records': [
        {
          'sourceIp': '203.0.113.10',
          'count': 12,
          'disposition': 'none',
          'dkim': 'pass',
          'spf': 'pass',
          'headerFrom': 'rosenweg4303.ch',
          'authDkim': [
            {'domain': 'rosenweg4303.ch', 'result': 'pass', 'selector': 's1'}
          ],
          'authSpf': [
            {'domain': 'rosenweg4303.ch', 'result': 'pass'}
          ],
        },
      ],
    },
    {
      'org': 'Beispiel Mail AG',
      'reportId': '1002',
      'dateRange': {'begin': '2026-12-20T00:00:00.000Z', 'end': '2026-12-20T23:59:59.000Z'},
      'domain': 'rosenweg4303.ch',
      'policy': {'p': 'quarantine', 'dkim': 's', 'spf': 's'},
      'records': [
        {
          'sourceIp': '198.51.100.7',
          'count': 3,
          'disposition': 'quarantine',
          'dkim': 'fail',
          'spf': 'fail',
          'headerFrom': 'rosenweg4303.ch',
          'authDkim': <Object>[],
          'authSpf': [
            {'domain': 'fremd.example', 'result': 'fail'}
          ],
        },
      ],
    },
  ];

  /// Tests: der Server lehnt das NOC-Lagebild ab (Rolle entzogen).
  bool nocVerboten = false;

  /// NOC-Lagebild: GET /api/isp/noc/dashboard. Die Befunde der Dienstwacht sind 30 Minuten, 2 Stunden
  /// und 3 Tage alt (von jetzt gerechnet).
  late final nocDashboard = <String, dynamic>{
    'year_month': '2026-12',
    'outbound': {
      'monthly_total': 812,
      'quota_limit': 1000,
      'quota_pct': 81.2,
      'quelle': 'smtp2go',
      'zyklus': {'von': '2026-12-01T00:00:00Z', 'bis': '2026-12-31T23:59:59Z'},
      'top_senders': [
        {'sender_domain': 'rosenweg9.ch', 'count': 600},
        {'sender_domain': 'beispiel.example', 'count': 212},
      ],
    },
    'relays': {'active_count': 3, 'managed_count': 2, 'smarthost_count': 1},
    'counts': {'subscribers_active': 14, 'vpn_active': 9, 'vpn_connected': 4, 'vpn_pending': 1, 'dienst_befunde': 3},
    'pending': {'mailbox_requests': 2, 'vlan_requests': 1},
    'dienst_wacht': [
      {'host': 'pbx', 'knoten': 'pve1', 'unit': 'asterisk.service', 'zustand': 'failed', 'seit': _vor(const Duration(days: 3))},
      {'host': 'fe-www', 'knoten': 'pve2', 'unit': 'nginx.service', 'zustand': 'failed', 'seit': _vor(const Duration(hours: 2))},
      {'host': 'fe-www', 'knoten': 'pve2', 'unit': 'certbot.timer', 'zustand': 'inactive', 'seit': _vor(const Duration(minutes: 30))},
    ],
    'nextcloud': {'ok': true, 'version': '31.0.2'},
    'relay_status': [
      {'host': 'smtp-relay', 'alter_s': 60, 'queue_total': 0, 'deferred': 0, 'oldest_s': 0},
      {'host': 'pmg', 'alter_s': 120, 'queue_total': 5, 'deferred': 2, 'oldest_s': 7200},
    ],
  };

  static String _vor(Duration d) => DateTime.now().toUtc().subtract(d).toIso8601String();

  /// NOC-Lagebild: GET /api/isp/noc/unifi.
  final nocUnifi = <String, dynamic>{
    'reachable': true,
    'devices': {
      'online': 13,
      'total': 14,
      'by_type': {
        'ap': {'online': 6, 'total': 6},
        'switch': {'online': 6, 'total': 7},
        'gateway': {'online': 1, 'total': 1},
      },
    },
    'clients': {'total': 87, 'wireless': 61, 'wired': 26, 'guest': 4},
    'wan': {'up': true, 'gw_name': 'UDM Pro', 'ip': '203.0.113.5', 'uptime_s': 277920},
    'health': [
      {'subsystem': 'wan', 'status': 'ok', 'rx_bytes-r': 1537500, 'tx_bytes-r': 250000},
      {'subsystem': 'wlan', 'status': 'warning'},
      {'subsystem': 'lan', 'status': 'ok'},
    ],
    'wlans': {'enabled': 5, 'total': 7},
    'top_aps': [
      {'name': 'AP-RW9-EG', 'model': 'U6-Pro', 'num_sta': 21},
      {'name': 'AP-RW13-OG', 'model': 'U6-LR', 'num_sta': 7},
    ],
    'anschluesse': [
      {'label': 'RW9-1.OG links', 'zustand': 'aktiv', 'typ': 'glasfaser', 'vlan': 99, 'reserviert_ip': '10.9.1.20', 'switch': 'sw-rw9', 'port': 3, 'mac_hinterlegt': true},
      {'label': 'RW13-Hobbyraum', 'zustand': 'fehler', 'typ': 'kupfer', 'vlan': 139, 'grund': 'Port down', 'mac_hinterlegt': false},
      {'label': 'RW9-Werkstatt', 'zustand': 'wartet', 'mac_hinterlegt': true},
    ],
    'routers': [
      {'label': 'rtr-muster', 'ok': true, 'lxc_id': 301, 'client_vlan': 1203},
    ],
    'frontends': [
      {'label': 'fe-isp', 'ok': false, 'svc': 'isp'},
    ],
    'lxcs': [
      {'label': 'mailcow', 'ok': true, 'vmid': 121, 'status': 'running'},
    ],
  };

  /// NOC-Lagebild: GET /api/isp/noc/wetter.
  final nocWetter = <String, dynamic>{'ampel': 'gelb', 'text': 'Windmesser seit 40 min still'};

  /// NOC-Lagebild: GET /api/isp/noc/stationen (rot und gelb zuerst).
  final nocStationen = <String, dynamic>{
    'zusammenfassung': {'ampel': 'rot', 'online': 5, 'gesamt': 8, 'ohne_agent': 1, 'offline': 2, 'aus_erlaubt': 1, 'stoerungen': 1, 'warnungen': 1, 'arbeiten': 1},
    'stationen': [
      {
        'id': 'kiosk-rw9', 'rolle_text': 'Kiosk', 'haus': 9, 'standort': 'Eingang', 'os': 'os-stationen 2.4', 'agent': 'v2.1', 'zustand': 'still', 'alter_min': 190, 'ampel': 'rot',
        'hinweise': [
          {'text': 'seit Tagen still', 'stufe': 'rot'},
          {'text': 'Platte 91 %', 'stufe': 'rot'},
        ],
      },
      {
        'id': 'waschkueche-13', 'rolle_text': 'Anzeige', 'haus': 13, 'standort': 'Waschküche', 'os': 'os-stationen 2.4', 'agent': 'v2.1', 'zustand': 'online', 'alter_min': 1, 'ampel': 'gelb',
        'hinweise': [
          {'text': 'Update läuft', 'stufe': 'info'},
        ],
      },
      {'id': 'buero', 'rolle_text': 'Arbeitsplatz', 'haus': null, 'standort': 'Büro', 'os': 'Ubuntu 24.04', 'agent': '', 'zustand': 'ohne-agent', 'alter_min': null, 'ampel': 'grau', 'hinweise': <Object>[]},
    ],
  };

  /// NOC-Lagebild: GET /api/isp/noc/fernwartung (adb-Tunnel der geteilten Telefone).
  final nocFernwartung = <String, dynamic>{
    'eingerichtet': true,
    'zentrale': true,
    'zusammenfassung': {'ampel': 'gelb', 'gruen': 2, 'blau': 1, 'rot': 0, 'gelb': 1},
    'telefone': [
      {'ext': '2103', 'name': 'Test-Telefon', 'kontakt': 'vor 2 min', 'ampel': 'blau', 'hinweise': ['Sitzung läuft']},
      {'ext': '2101', 'name': 'Waschküche 9', 'kontakt': 'vor 3 h', 'ampel': 'gelb', 'hinweise': ['Tunnel still']},
      {'ext': '2102', 'name': 'Werkstatt', 'kontakt': 'vor 1 min', 'ampel': 'gruen', 'hinweise': <Object>[]},
    ],
  };

  /// NOC-Lagebild: GET /api/isp/noc/android-dauertest (rot zuerst).
  final nocApps = <String, dynamic>{
    'ampel': 'rot',
    'gruen': 2,
    'rot': 1,
    'letzter_lauf': '2026-12-23T02:12:00Z',
    'apps': [
      {'kennung': 'salz', 'name': 'Rosenweg Salz', 'paket': 'ch.rosenweg4303.salz', 'version': '1.0.4', 'ok': false, 'grund': 'Anmeldung nicht erreicht', 'dauer_s': 41, 'alter_min': 300, 'veraltet': false, 'schirmbild': true},
      {'kennung': 'internet', 'name': 'Rosenweg ISP', 'paket': 'ch.rosenweg4303.internet', 'version': '0.17.0', 'ok': true, 'grund': null, 'dauer_s': 20, 'alter_min': 300, 'veraltet': false, 'schirmbild': true},
      {'kennung': 'uhr', 'name': 'Rosenweg Uhr', 'paket': 'ch.rosenweg4303.uhr', 'version': '2.1.0', 'ok': true, 'grund': null, 'dauer_s': 18, 'alter_min': 2000, 'veraltet': true, 'schirmbild': false},
    ],
  };

  /// NOC-Lagebild: GET /api/isp/noc/server (Proxmox-Cluster und PBS).
  final nocServer = <String, dynamic>{
    'schwellen': {'sicherungStunden': 30},
    'pve': {
      'eingerichtet': true,
      'ampel': 'gelb',
      'quorum': {'quorate': true, 'online': 2, 'knoten': 3},
      'knoten': [
        {'name': 'pve1', 'ampel': 'gruen', 'gruende': <Object>[], 'online': true, 'cpu': 12, 'ram': 64, 'ram_gesamt': 128000000000, 'last': 1.4, 'kerne': 16, 'uptime_s': 277920, 'ha_lrm': 'active', 'gaeste_laufend': 21, 'gaeste_gesamt': 24},
        {'name': 'pve2', 'ampel': 'gelb', 'gruende': ['RAM 93 %'], 'online': true, 'cpu': 41, 'ram': 93, 'ram_gesamt': 64000000000, 'last': 6.2, 'kerne': 8, 'uptime_s': 420, 'ha_lrm': 'active', 'gaeste_laufend': 9, 'gaeste_gesamt': 9},
        {'name': 'pve3', 'ampel': 'rot', 'gruende': ['offline'], 'online': false},
      ],
      'ceph': {
        'ampel': 'gelb',
        'status': 'HEALTH_WARN',
        'osd': {'up': 5, 'gesamt': 6},
        'belegt_prozent': 41,
        'belegt_bytes': 4100000000000,
        'gesamt_bytes': 10000000000000,
        'pruefungen': [
          {'name': 'OSD_DOWN', 'text': '1 osds down', 'stufe': 'gelb', 'stumm': false},
          {'name': 'POOL_NO_REDUNDANCY', 'text': null, 'stufe': 'gelb', 'stumm': true},
        ],
      },
      'ssd_ampel': 'gelb',
      'ssd': [
        {'knoten': 'pve1', 'geraet': 'nvme0n1', 'osd': true, 'osd_id': 0, 'verbraucht': 12, 'gesund': true, 'ampel': 'gruen', 'modell': 'Beispiel NVMe 1TB', 'gruende': <Object>[]},
        {'knoten': 'pve2', 'geraet': 'sda', 'osd': false, 'osd_id': null, 'verbraucht': 83, 'gesund': true, 'ampel': 'gelb', 'modell': 'Beispiel SSD 500GB', 'gruende': ['über 80 % verbraucht']},
        {'knoten': 'pve2', 'geraet': 'sdb', 'osd': false, 'osd_id': null, 'verbraucht': null, 'gesund': false, 'ampel': 'rot', 'modell': '', 'gruende': ['SMART meldet Fehler']},
      ],
      'ha': {
        'ampel': 'rot', 'gruende': ['1 Dienst im Fehler'], 'master': 'pve1', 'started': 11, 'dienste': 12, 'wandernd': 1, 'stopped': 0,
        'fehler': [
          {'sid': 'ct:128', 'zustand': 'error'},
        ],
      },
      'gaeste': {
        'ampel': 'gelb', 'laufend': 30, 'gesamt': 33, 'gestoppt': 3,
        'soll_laufen': [
          {'vmid': 142, 'name': 'win-runner', 'knoten': 'pve2'},
        ],
      },
    },
    'pbs': {
      'eingerichtet': true,
      'ampel': 'gelb',
      'datastores': [
        {'name': 'haupt', 'ampel': 'gelb', 'gruende': ['über 80 % belegt'], 'belegt_prozent': 82, 'belegt_bytes': 3280000000000, 'gesamt_bytes': 4000000000000, 'tage_bis_voll': 120},
      ],
      'sicherungen': {
        'ampel': 'gelb', 'gaeste': 31, 'juengste_stunden': 3,
        'zu_alt': [
          {'gast': 'ct/140', 'name': 'runner', 'grund': '52 h'},
        ],
        'ohne': [
          {'gast': 'vm/142', 'name': 'win-runner'},
        ],
      },
      'jobs': [
        {'ampel': 'gruen', 'art': 'GC', 'ns': '(Wurzel)', 'zustand': 'ok', 'zuletzt': '2026-12-23T01:00:00Z'},
        {'ampel': 'gelb', 'art': 'Prüfung', 'ns': 'archiv', 'zustand': 'überfällig', 'zuletzt': null},
      ],
      'fehlgeschlagen': [
        {'art': 'backup', 'ziel': 'ct/140', 'zeit': '2026-12-23T01:30:00Z', 'text': 'connection timed out while reading the chunk index from the datastore'},
      ],
    },
  };

  /// NOC: Bericht des Runner-Wächters (eigene Runner, GitHub-Runner, Warteschlange, offene Läufe).
  final nocRunner = <String, dynamic>{
    'ampel': 'gelb',
    'wartend': 2,
    'warnungen': ['win-runner offline'],
    'runner': [
      {
        'name': 'rosenweg-linux-1', 'art': 'linux', 'knoten': 'pve2', 'ct': '140', 'online': true, 'zustand': 'busy', 'ampel': 'gruen',
        'job': {
          'repo': 'rosenweg-isp', 'workflow': 'app', 'job': 'linux', 'branch': 'main', 'pr': 45, 'prozent': 40, 'rest_s': 360, 'laufzeit_s': 240,
          'schritt': 'Tests', 'schritte_fertig': 3, 'schritte_gesamt': 9, 'url': 'https://github.com/Rosenweg/rosenweg-isp/actions/runs/101',
        },
        'dienst_cpu_pct': 35, 'dienst_ram_b': 536870912,
      },
      {
        'name': 'rosenweg-win-1', 'art': 'windows', 'knoten': 'pve3', 'ct': '142', 'online': false, 'zustand': 'aus', 'ampel': 'rot',
        'vm': {'cpu': 0.5, 'ram': 4294967296, 'ram_gesamt': 8589934592},
      },
    ],
    'github': {
      'max': 20, 'wartend': 1, 'aeltester_wartend_s': 240,
      'laufend': [
        {'os': 'macos', 'repo': 'rosenweg-phone', 'workflow': 'app', 'job': 'ios', 'branch': 'main', 'laufzeit_s': 600, 'runner': 'GitHub Actions 7', 'url': 'https://github.com/Rosenweg/rosenweg-phone/actions/runs/202'},
      ],
    },
    'waechter': {'zustand': 'ok', 'alter_min': 1},
    'letzter_schaltvorgang': {'text': 'win-runner gestartet'},
    'stau': {'aktiv': true, 'lange': 2, 'grenze_min': 15, 'wartend': 3, 'aeltester_s': 1200},
    'release': {
      'aktiv': true,
      'laeuft': [
        {'repo': 'rosenweg-isp', 'tag': 'v0.20.0', 'versuche': 0},
      ],
      'wartend': <Object>[],
      'letzte': {'repo': 'rosenweg-phone', 'tag': 'v1.2.0', 'ergebnis': 'ok'},
      'uebersprungen': <Object>[],
    },
    'cts': [
      {'ct': '140', 'knoten': 'pve2', 'last': 1.5, 'kerne': 8, 'ram_gesamt_b': 8589934592, 'ram_frei_b': 4294967296},
    ],
    'warteschlange': [
      {'repo': 'rosenweg-basis', 'workflow': 'paket', 'job': 'test', 'pr': 12, 'wartezeit_s': 120, 'url': 'https://github.com/Rosenweg/rosenweg-basis/actions/runs/303'},
    ],
    'letzte_jobs': [
      {'runner': 'rosenweg-linux-1', 'repo': 'rosenweg-isp', 'workflow': 'app', 'job': 'linux', 'branch': 'main', 'ergebnis': 'success', 'dauer_s': 480},
    ],
    'offen': [
      {'repo': 'rosenweg-isp', 'workflow': 'app', 'pr': 45, 'status': 'in_progress', 'eigen': 1, 'github': 0, 'mac': 0, 'wartend': 1, 'fertig': 1, 'gesamt': 4, 'alter_s': 300, 'url': 'https://github.com/Rosenweg/rosenweg-isp/actions/runs/101'},
      for (var i = 1; i <= 8; i++) {'repo': 'rosenweg-basis', 'workflow': 'paket', 'branch': 'zweig-$i', 'status': 'queued', 'eigen': 0, 'github': 0, 'mac': 0, 'wartend': 1, 'fertig': 0, 'gesamt': 1, 'alter_s': 60},
    ],
  };

  /// NOC: alle laufenden und wartenden Actions-Läufe samt Release-Warteschlange.
  final nocActions = <String, dynamic>{
    'zeit': DateTime.now().toUtc().toIso8601String(),
    'ampel': 'gruen',
    'waechter': {'zustand': 'ok'},
    'warnungen': ['2 Repos nicht lesbar'],
    'stau': {'aktiv': true, 'lange': 2, 'grenze_min': 15},
    'summen': {
      'laufend': 1, 'wartend': 2, 'laeufe': 3, 'jobs_eigen': 1, 'jobs_github': 1, 'jobs_mac': 0, 'jobs_wartend': 2,
      'status': {'queued': 1, 'waiting': 1},
    },
    'laufend': [
      {
        'repo': 'rosenweg-isp', 'workflow': 'app', 'pr': 45, 'branch': 'claude/isp-welle8d-mail', 'event': 'pull_request', 'status': 'in_progress', 'versuch': 2,
        'eigen': 1, 'github': 1, 'mac': 0, 'wartend': 0, 'fertig': 1, 'gesamt': 4, 'arten': ['eigen', 'github'], 'alter_s': 300, 'run_id': 101,
        'url': 'https://github.com/Rosenweg/rosenweg-isp/actions/runs/101',
      },
    ],
    'wartend': [
      {'repo': 'rosenweg-phone', 'workflow': 'release', 'branch': 'main', 'event': 'push', 'status': 'queued', 'gesamt': 0, 'arten': <Object>[], 'alter_s': 60},
      {'repo': 'rosenweg-basis', 'workflow': 'paket', 'branch': 'main', 'event': 'workflow_dispatch', 'status': 'waiting', 'wartend': 1, 'fertig': 0, 'gesamt': 2, 'arten': ['macos'], 'alter_s': 7200},
    ],
    'release': {
      'aktiv': true,
      'parallel_max': 1,
      'laeuft': [
        {'repo': 'rosenweg-isp', 'tag': 'v0.20.0', 'versuche': 1, 'url': 'https://github.com/Rosenweg/rosenweg-isp/actions/runs/404'},
      ],
      'wartend': [
        {'repo': 'rosenweg-phone', 'tag': 'v1.2.0'},
      ],
      'letzte': {'repo': 'rosenweg-basis', 'tag': 'v0.21.0', 'ergebnis': 'ok'},
      'uebersprungen': [
        {'repo': 'rosenweg-tv', 'tag': 'v0.3.0'},
      ],
      'hinweis': 'tv v0.3.0 von Hand neu starten',
    },
  };

  /// Tests: zu einer App liegt kein Schirmbild (mehr) vor.
  bool nocSchirmbildFehlt = false;

  /// Ein gültiges PNG (1 × 1 Punkt) als Schirmbild.
  static const nocSchirmbildPng = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

  /// NOC-Lagebild: Technik oder Präsident (requireTechnikOrPraesident).
  ApiAntwort? _nocTechnik(String methode, Uri uri, {required bool darf}) {
    final p = uri.path;
    final bild = RegExp(r'^/api/isp/noc/android-dauertest/([^/]+)/schirmbild$').firstMatch(p);
    final daten = switch (p) {
      '/api/isp/noc/dashboard' => nocDashboard,
      '/api/isp/noc/unifi' => nocUnifi,
      '/api/isp/noc/wetter' => nocWetter,
      '/api/isp/noc/stationen' => nocStationen,
      '/api/isp/noc/fernwartung' => nocFernwartung,
      '/api/isp/noc/android-dauertest' => nocApps,
      '/api/isp/noc/server' => nocServer,
      '/api/isp/noc/runner' => nocRunner,
      '/api/isp/noc/actions' => nocActions,
      _ => null,
    };
    if ((daten == null && bild == null) || methode != 'GET') return null;
    if (!darf || nocVerboten) return _nein(403, 'Nur für Technik oder Präsident');
    if (bild != null) {
      if (nocSchirmbildFehlt) return _nein(404, 'kein Schirmbild');
      // ohne ?als=json schickt der Server das Bild selbst (image/png) – das kann die App nicht lesen
      if (uri.queryParameters['als'] != 'json') return (status: 200, json: 'PNG');
      return (status: 200, json: {'kennung': Uri.decodeComponent(bild.group(1)!), 'typ': 'image/png', 'daten': nocSchirmbildPng});
    }
    return (status: 200, json: daten);
  }

  /// Verbindungsnachweis, DMARC, Netzwerk: adminOnly auf dem Server (403 «Admin-Rechte erforderlich»).
  ApiAntwort? _verbindungTechnik(String methode, Uri uri, {required bool darf}) {
    final p = uri.path;
    if (methode != 'GET' || (p != '/api/connections' && p != '/api/connections/stats' && p != '/api/dmarc/reports')) return null;
    if (!darf || netzOhneAdmin) return _nein(403, 'Admin-Rechte erforderlich');
    if (p == '/api/dmarc/reports') {
      var gut = 0, schlecht = 0;
      for (final r in dmarc) {
        for (final z in (r['records'] as List).cast<Map<String, dynamic>>()) {
          final n = z['count'] as int;
          if (z['dkim'] == 'pass' || z['spf'] == 'pass') {
            gut += n;
          } else {
            schlecht += n;
          }
        }
      }
      return (status: 200, json: {
        'summary': {'totalMessages': gut + schlecht, 'totalPass': gut, 'totalFail': schlecht, 'reportCount': dmarc.length},
        'reports': dmarc,
      });
    }
    if (p == '/api/connections/stats') {
      final netze = <String, Set<String>>{};
      final events = <String, int>{};
      for (final v in verbindungen) {
        final n = '${v['network_name']}';
        netze.putIfAbsent(n, () => {}).add('${v['mac']}');
        events[n] = (events[n] ?? 0) + 1;
      }
      // Wie der Server (PostgreSQL COUNT): Zahlen als Text
      return (status: 200, json: {
        'total': verbindungen.length,
        'activeClients': verbindungen.map((v) => v['mac']).toSet().length,
        'last24h': [
          for (final n in netze.keys) {'network_name': n, 'clients': '${netze[n]!.length}', 'events': '${events[n]}'}
        ],
      });
    }
    final q = uri.queryParameters;
    final von = DateTime.tryParse('${q['from'] ?? ''}Z');
    final bis = DateTime.tryParse('${q['to'] ?? ''}Z');
    final mac = (q['mac'] ?? '').toLowerCase();
    final l = [
      for (final v in verbindungen)
        if ((von == null || !DateTime.parse('${v['timestamp']}').isBefore(von)) &&
            (bis == null || !DateTime.parse('${v['timestamp']}').isAfter(bis)) &&
            (mac.isEmpty || '${v['mac']}'.contains(mac)) &&
            (q['network'] == null || v['network_name'] == q['network']))
          v
    ];
    return (status: 200, json: {'total': l.length, 'entries': l});
  }

  /// Access Points: nur Gruppe Technik. Alle WLAN-Passwoerter: Technik oder Praesident ([darf]).
  ApiAntwort? _apTechnik(String methode, Uri uri, Map<dynamic, dynamic> k, {required bool darf, required bool nurTechnik}) {
    final p = uri.path;
    if (p == '/api/wifi' && uri.queryParameters['alle'] == '1' && methode == 'GET') {
      if (darf) wlanAlleAbrufe++;
      return (status: 200, json: {
        'ssid': 'Rosenweg',
        'wlans': <Object>[],
        'guest': {'ssid': 'Rosenweg-Guest', 'password': null, 'security': 'open'},
        'allPpsks': darf ? wlanAlle : null,
        'kann_alle_sehen': darf,
      });
    }
    final m = RegExp(r'^/api/accesspoints(?:/(?:(\d+)(?:/(code|aktualisieren|sperren))?)?)?$').firstMatch(p);
    if (m == null) return null;
    if (!nurTechnik || apVerboten) return _nein(403, 'Nur für die Technik');
    if (m.group(1) == null) {
      if (methode == 'GET') return (status: 200, json: {'accesspoints': accesspoints, 'abbilder': apAbbilder});
      if (methode != 'POST') return _nein(404, 'Nicht gefunden: $methode $p');
      final name = '${k['name'] ?? ''}'.trim();
      if (!RegExp(r'^[\wäöüÄÖÜ .()\-]{3,60}$').hasMatch(name)) return _nein(400, 'Name: 3 bis 60 Zeichen (Buchstaben, Ziffern, Leerzeichen, . _ - Klammern)');
      if (k['modus'] != 'tunnel' && k['modus'] != 'siedlung') return _nein(400, 'Betriebsart muss «tunnel» oder «siedlung» sein');
      if (k['modus'] == 'siedlung' && !RegExp(r'^[a-zA-Z0-9]{2,15}$').hasMatch('${k['anschluss'] ?? ''}')) return _nein(400, 'Für die Siedlung braucht es den Anschluss, z. B. «eth0»');
      final zeile = <String, dynamic>{
        'id': _naechsterAp++, 'name': name, 'dns_name': null, 'adresse': null, 'reserviert': false, 'erstellt_am': '2026-12-23T20:00:00Z', 'erstellt_von': 'technik@beispiel.example',
        'modus': k['modus'], 'anschluss': k['modus'] == 'siedlung' ? k['anschluss'] : null, 'status': 'wartet', 'code_offen_bis': '2026-12-24T20:00:00Z', 'netze': <int>[],
        'letzter_abgleich_am': null, 'letzte_ip': null, 'abbild': null, 'update_jetzt': false, 'update_modus': 'auto', 'vorkoster': false,
      };
      accesspoints.add(zeile);
      return (status: 201, json: {'accesspoint': zeile, 'code': 'NEU1-CODE-2345', 'gueltig_bis': '2026-12-24T20:00:00Z'});
    }
    final a = accesspoints.where((a) => a['id'] == int.parse(m.group(1)!)).firstOrNull;
    if (a == null) return _nein(404, 'Access Point nicht gefunden');
    switch ('$methode ${m.group(2) ?? ''}') {
      case 'POST code':
        if (a['status'] == 'gesperrt') return _nein(409, 'Dieser Access Point ist gesperrt. Bitte einen neuen anlegen.');
        a['code_offen_bis'] = '2026-12-24T20:00:00Z';
        return (status: 200, json: {'accesspoint': a, 'code': 'WXYZ-CODE-6789', 'gueltig_bis': '2026-12-24T20:00:00Z'});
      case 'PATCH ':
        if (k['update_modus'] != null && k['update_modus'] != 'auto' && k['update_modus'] != 'halten') return _nein(400, 'update_modus: «auto» oder «halten»');
        if (k['update_modus'] == null && k['vorkoster'] == null) return _nein(400, 'Nichts zu ändern');
        if (k['update_modus'] != null) a['update_modus'] = k['update_modus'];
        if (k['vorkoster'] != null) a['vorkoster'] = k['vorkoster'] == true;
        return (status: 200, json: {'accesspoint': a});
      case 'POST aktualisieren':
        a['update_jetzt'] = true;
        return (status: 200, json: {'accesspoint': a, 'hinweis': 'Das Gerät holt das Abbild beim nächsten Abgleich.'});
      case 'POST sperren':
        a['status'] = 'gesperrt';
        a['code_offen_bis'] = null;
        return (status: 200, json: {'accesspoint': a, 'tunnel_entfernt': !apTunnelBleibt, 'hinweis': 'Die WLAN-Passwörter, die das Gerät kannte, bleiben gültig, bis sie in UniFi geändert werden.'});
      case 'DELETE ':
        a['status'] = 'gesperrt';
        if (apTunnelBleibt) return _nein(502, 'Gesperrt, aber der Tunnel konnte nicht entfernt werden. Bitte später erneut löschen.');
        accesspoints.remove(a);
        return (status: 200, json: {'ok': true});
    }
    return _nein(404, 'Nicht gefunden: $methode $p');
  }

  /// Stand der App-Versionen (Reiter «App-Versionen»), wie GET /api/isp/apps-stand ihn weiterreicht.
  final appsStand = <String, dynamic>{
    'apps': [
      {
        'paket': 'ch.rosenweg4303.vm', 'plattform': 'windows', 'name': 'Rosenweg VM', 'aktuell': '1.3.0', 'aktuell_code': null, 'geraete': 2, 'veraltet': 2, 'anteil_veraltet': 1.0,
        'liste': [
          {'geraet': 'cccccccccccc', 'art': 'eigen', 'version': '1.2.0', 'version_code': null, 'veraltet': true, 'system': 'Windows 11', 'zuletzt': 1798020000},
          {'geraet': 'dddddddddddd', 'art': 'station', 'version': '1.1.0', 'version_code': null, 'veraltet': true, 'system': 'Windows 10', 'zuletzt': 1797900000},
        ],
      },
      {
        'paket': 'ch.rosenweg4303.notes', 'plattform': 'android', 'name': 'Rosenweg Notizen', 'aktuell': '1.2.0', 'aktuell_code': 20, 'geraete': 3, 'veraltet': 1, 'anteil_veraltet': 0.333,
        'liste': [
          {'geraet': 'aaaaaaaaaaaa', 'art': 'eigen', 'version': '1.1.0', 'version_code': 19, 'veraltet': true, 'system': 'Android SDK 36', 'zuletzt': 1798000000},
          {'geraet': 'Telefon 2098', 'art': 'telefon', 'version': '', 'version_code': 20, 'veraltet': false, 'system': '', 'zuletzt': 1798000100},
          {'geraet': 'bbbbbbbbbbbb', 'art': 'eigen', 'version': '1.2.0', 'version_code': 20, 'veraltet': false, 'system': 'Android SDK 35', 'zuletzt': 1798000200},
        ],
      },
      {
        'paket': 'ch.rosenweg4303.salz', 'plattform': 'linux-deb', 'name': 'Rosenweg Salz', 'aktuell': '', 'aktuell_code': null, 'geraete': 1, 'veraltet': 0, 'anteil_veraltet': 0,
        'liste': [
          {'geraet': 'eeeeeeeeeeee', 'art': 'eigen', 'version': '1.0.0', 'version_code': null, 'veraltet': null, 'system': 'Debian 13', 'zuletzt': null},
        ],
      },
    ],
    'geraete': 6,
    'alter_tage': 30,
  };

  /// Tests: Antwort statt der Liste (z. B. 502 der Telefonanlage, 404 eines Servers ohne die Abfrage).
  ApiAntwort? appsStandStoerung;

  ApiAntwort? _appsStandTechnik(String methode, String p, {required bool darf}) {
    if (p != '/api/isp/apps-stand') return null;
    if (!darf) return _nein(403, 'Nur für Technik oder Präsident');
    if (methode != 'GET') return _nein(404, 'Nicht gefunden: $methode $p');
    return appsStandStoerung ?? (status: 200, json: appsStand);
  }

  /// Berichte aus «Problem melden» (Reiter «Problemmeldungen»), neueste zuerst; ganz, wie der Server sie haelt.
  final problemmeldungen = <Map<String, dynamic>>[
    {
      'id': 5, 'paket': 'ch.rosenweg4303.telefon', 'version': '2.3.1', 'plattform': 'android', 'geraet': 'Pixel 7', 'beschreibung': 'Anruf bricht nach 10 Sekunden ab.',
      'created_at': '2026-12-23T09:00:00Z', 'erledigt_at': null, 'erledigt_von': null, 'person_name': 'Erika Muster', 'person_email': 'erika@beispiel.example',
      'ip': '10.9.3.20', 'kopf_json': {'app': '2.3.1', 'android': 15}, 'log_text': 'I/sip: REGISTER 200\nE/sip: BYE timeout',
    },
    {
      'id': 4, 'paket': 'ch.rosenweg4303.internet', 'version': '0.21.0', 'plattform': 'linux-deb', 'geraet': 'desktop', 'beschreibung': null,
      'created_at': '2026-12-22T18:30:00Z', 'erledigt_at': null, 'erledigt_von': null, 'person_name': null, 'person_email': null,
      'ip': '10.9.1.7', 'kopf_json': <String, dynamic>{}, 'log_text': '',
    },
    {
      'id': 3, 'paket': 'ch.rosenweg4303.telefon', 'version': '2.3.0', 'plattform': 'android', 'geraet': 'Galaxy A54', 'beschreibung': 'Klingelton fehlt.',
      'created_at': '2026-12-20T07:15:00Z', 'erledigt_at': '2026-12-21T10:00:00Z', 'erledigt_von': 'technik@beispiel.example', 'person_name': 'Max Muster', 'person_email': 'max@beispiel.example',
      'ip': '10.9.3.21', 'kopf_json': {'app': '2.3.0'}, 'log_text': 'W/audio: kein Ton',
    },
  ];

  /// Zeilen des Zugriffsprotokolls, neueste zuerst.
  final zugriffe = <Map<String, dynamic>>[
    {'zeit': '2026-12-23T10:15:30Z', 'quelle': 'samba', 'server': 'fs-106', 'person_name': 'Erika Muster', 'konto': 'erika', 'person_email': 'erika@beispiel.example', 'user_id': 7, 'aktion': 'geaendert', 'ergebnis': 'ok', 'freigabe': 'verwaltung', 'pfad': 'Protokoll.odt', 'pfad_neu': null, 'anzahl': 3},
    {'zeit': '2026-12-23T09:50:00Z', 'quelle': 'samba', 'server': 'fs-106', 'person_name': 'Erika Muster', 'konto': 'erika', 'person_email': 'erika@beispiel.example', 'user_id': 7, 'aktion': 'umbenannt', 'ergebnis': 'ok', 'freigabe': 'verwaltung', 'pfad': 'Entwurf.odt', 'pfad_neu': 'Protokoll.odt', 'anzahl': 1},
    {'zeit': '2026-12-22T20:00:00Z', 'quelle': 'nextcloud', 'server': 'cloud', 'person_name': 'Max Muster', 'konto': 'max', 'person_email': 'max@beispiel.example', 'user_id': 8, 'aktion': 'geloescht', 'ergebnis': 'ok', 'freigabe': null, 'pfad': 'Fotos/alt.jpg', 'pfad_neu': null, 'anzahl': 1},
    {'zeit': '2026-12-22T08:00:00Z', 'quelle': 'nextcloud', 'server': 'cloud', 'person_name': null, 'konto': 'muster', 'person_email': null, 'user_id': null, 'aktion': 'anmeldung_fehlgeschlagen', 'ergebnis': 'fehler', 'freigabe': null, 'pfad': null, 'pfad_neu': null, 'anzahl': 4},
    {'zeit': '2026-12-21T12:00:00Z', 'quelle': 'samba', 'server': 'fs-107', 'person_name': null, 'konto': null, 'person_email': null, 'user_id': null, 'aktion': 'ordner_angelegt', 'ergebnis': 'ok', 'freigabe': 'haus9', 'pfad': 'Neu', 'pfad_neu': null, 'anzahl': 1},
  ];

  /// Tests: Seitengroesse des Zugriffsprotokolls (der Server blaettert mit `weiter`).
  int zugriffSeite = 200;

  /// Tests: der Server lehnt Problemmeldungen und Zugriffsprotokoll ab (Rolle entzogen).
  bool berichteVerboten = false;

  /// Nur Gruppe Technik (der Praesident bekommt 403 «Nur für Technik»).
  ApiAntwort? _berichteTechnik(String methode, Uri uri, Map<dynamic, dynamic> k, {required bool nurTechnik}) {
    final p = uri.path;
    final q = uri.queryParameters;
    final pm = RegExp(r'^/api/isp/noc/problemmeldungen(?:/(\d+)(/erledigt)?)?$').firstMatch(p);
    if (pm == null && !p.startsWith('/api/isp/noc/zugriffe')) return null;
    if (!nurTechnik || berichteVerboten) return _nein(403, 'Nur für Technik');
    if (pm != null) {
      if (pm.group(1) == null) {
        if (methode != 'GET') return _nein(404, 'Nicht gefunden: $methode $p');
        final status = q['status'] ?? 'offen';
        final pakete = <String, ({int anzahl, int offen})>{};
        for (final m in problemmeldungen) {
          final a = pakete['${m['paket']}'] ?? (anzahl: 0, offen: 0);
          pakete['${m['paket']}'] = (anzahl: a.anzahl + 1, offen: a.offen + (m['erledigt_at'] == null ? 1 : 0));
        }
        return (status: 200, json: {
          'meldungen': [
            for (final m in problemmeldungen)
              if ((q['paket'] == null || q['paket'] == m['paket']) && (status == 'alle' || (status == 'offen') == (m['erledigt_at'] == null)))
                {for (final f in const ['id', 'paket', 'version', 'plattform', 'geraet', 'beschreibung', 'created_at', 'erledigt_at', 'erledigt_von', 'person_name', 'person_email']) f: m[f]},
          ],
          'pakete': [for (final e in (pakete.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))) {'paket': e.key, 'anzahl': e.value.anzahl, 'offen': e.value.offen}],
          'aufbewahrung_tage': 90,
        });
      }
      final m = problemmeldungen.where((m) => m['id'] == int.parse(pm.group(1)!)).firstOrNull;
      if (m == null) return _nein(404, 'Meldung nicht gefunden');
      if (pm.group(2) == null) return methode == 'GET' ? (status: 200, json: {'meldung': m}) : _nein(404, 'Nicht gefunden: $methode $p');
      if (methode != 'POST') return _nein(404, 'Nicht gefunden: $methode $p');
      final erledigt = k['erledigt'] ?? true;
      if (erledigt is! bool) return _nein(400, 'erledigt: true oder false erwartet');
      m['erledigt_at'] = erledigt ? '2026-12-23T20:00:00Z' : null;
      m['erledigt_von'] = erledigt ? 'technik@beispiel.example' : null;
      return (status: 200, json: {'id': m['id'], 'erledigt_at': m['erledigt_at'], 'erledigt_von': m['erledigt_von']});
    }
    if (methode != 'GET') return _nein(404, 'Nicht gefunden: $methode $p');
    final von = DateTime.tryParse(q['von'] ?? '');
    final bis = DateTime.tryParse(q['bis'] ?? '');
    if (von != null && bis != null && von.isAfter(bis)) return _nein(400, 'von liegt nach bis');
    final zeitraum = {'von': q['von'] ?? '2026-12-16T00:00:00Z', 'bis': q['bis'] ?? '2026-12-23T22:59:59Z'};
    if (p == '/api/isp/noc/zugriffe') {
      bool hat(Object? w, String? teil) => teil == null || '${w ?? ''}'.toLowerCase().contains(teil.toLowerCase());
      final treffer = [
        for (final z in zugriffe)
          if ((q['quelle'] == null || z['quelle'] == q['quelle']) &&
              (q['aktion'] == null || z['aktion'] == q['aktion']) &&
              (q['server'] == null || z['server'] == q['server']) &&
              hat(z['pfad'], q['pfad']) &&
              (hat(z['person_name'], q['person']) || hat(z['konto'], q['person']) || hat(z['person_email'], q['person'])))
            z,
      ];
      final ab = int.tryParse(q['weiter'] ?? '') ?? 0;
      final ende = ab + zugriffSeite;
      return (status: 200, json: {
        'eintraege': treffer.skip(ab).take(zugriffSeite).toList(),
        'weiter': ende < treffer.length ? '$ende' : null,
        'zeitraum': zeitraum,
        'aufbewahrung_tage': 90,
      });
    }
    if (p == '/api/isp/noc/zugriffe/zeitleiste') {
      const personen = [
        {'id': 7, 'name': 'Erika Muster', 'username': 'erika', 'email': 'erika@beispiel.example'},
        {'id': 8, 'name': 'Max Muster', 'username': 'max', 'email': 'max@beispiel.example'},
      ];
      Map<String, Object?>? person;
      if (q['user_id'] != null) {
        person = personen.where((x) => '${x['id']}' == q['user_id']).firstOrNull;
        if (person == null) return _nein(404, 'Person nicht gefunden');
      } else {
        final t = (q['person'] ?? '').trim().toLowerCase();
        if (t.length < 2) return _nein(400, 'person fehlt (mindestens 2 Zeichen)');
        final passend = personen.where((x) => '${x['name']} ${x['username']} ${x['email']}'.toLowerCase().contains(t)).toList();
        if (passend.length > 1) return (status: 200, json: {'mehrdeutig': true, 'personen': passend, 'zeitraum': zeitraum, 'aufbewahrung_tage': 90});
        person = passend.firstOrNull ?? {'konto': q['person']};
      }
      final eigene = person['id'] == 7;
      return (status: 200, json: {
        'person': person,
        'zeitraum': zeitraum,
        'anzahl': eigene ? {'samba': 1, 'audit': 1, 'ssh': 1} : <String, int>{},
        'gekuerzt': false,
        'hinweise': eigene ? ['E-Mail-Archiv nicht erreichbar'] : <String>[],
        'eintraege': eigene
            ? [
                {'zeit': '2026-12-23T10:15:30Z', 'quelle': 'samba', 'aktion': 'geaendert', 'ziel': 'verwaltung/Protokoll.odt', 'detail': 'fs-106'},
                {'zeit': '2026-12-22T14:00:00Z', 'quelle': 'audit', 'aktion': 'update', 'ziel': 'isp_subscribers #4', 'detail': null},
                {'zeit': '2026-12-21T06:00:00Z', 'quelle': 'ssh', 'aktion': 'sitzung_offen', 'ziel': 'pve1', 'detail': null},
              ]
            : <Object>[],
        'aufbewahrung_tage': 90,
      });
    }
    return _nein(404, 'Nicht gefunden: $methode $p');
  }

  ApiAntwort? _webTechnik(String methode, String p, Map<dynamic, dynamic> k) {
    final m = RegExp(r'^/api/isp/(reverse-proxy|redirects)(?:/(\d+))?$').firstMatch(p);
    if (m == null) return null;
    final route = m.group(1) == 'reverse-proxy';
    final liste = route ? routen : umleitungen;
    final id = m.group(2);
    if (id == null) {
      if (methode == 'GET') return (status: 200, json: {route ? 'routes' : 'redirects': liste, 'is_admin': true});
      if (methode != 'POST') return null;
      if (route) {
        final host = '${k['hostname'] ?? ''}'.toLowerCase();
        if (host.isEmpty || '${k['backend_url'] ?? ''}'.isEmpty) return _nein(400, 'hostname + backend_url Pflicht');
        if (!RegExp(r'^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$').hasMatch(host) || !host.contains('.')) return _nein(400, 'Ungültiger Hostname');
        if (routen.any((r) => r['hostname'] == host)) return _nein(409, 'Hostname bereits vergeben');
        final neu = <String, dynamic>{
          'id': _naechsteRoute++, 'hostname': host, 'backend_url': k['backend_url'], 'owner_email': k['owner_email'] ?? 'technik@example.org', 'wohnung_bezeichnung': null,
          'protocol': k['protocol'] ?? 'http', 'entry_point': k['entry_point'], 'ssl': k['ssl'] ?? true, 'auth_required': k['auth_required'] ?? false, 'active': true,
          'preserve_host': k['preserve_host'] ?? true, 'cert_resolver': k['cert_resolver'] ?? 'cf', 'read_timeout_s': k['read_timeout_s'] ?? 0, 'strip_prefix': k['strip_prefix'],
          'rate_limit_per_min': k['rate_limit_per_min'], 'notizen': k['notizen'], 'approval_status': 'approved', 'approval_reason': 'Admin-erstellt',
        };
        routen.add(neu);
        return (status: 200, json: neu);
      }
      final host = '${k['source_host'] ?? ''}'.toLowerCase();
      if (host.isEmpty || '${k['target_url'] ?? ''}'.isEmpty) return _nein(400, 'source_host + target_url Pflicht');
      if (!RegExp(r'^https?://').hasMatch('${k['target_url']}')) return _nein(400, 'Ziel muss eine http(s)-URL sein');
      if (umleitungen.any((u) => u['source_host'] == host && u['source_path'] == (k['source_path'] ?? '/'))) return _nein(409, 'source_host+path bereits vergeben');
      final stimmt = webDnsStimmt.contains(host);
      final neu = <String, dynamic>{
        'id': _naechsteRoute++, 'source_host': host, 'source_path': k['source_path'] ?? '/', 'target_url': k['target_url'], 'http_code': k['http_code'] ?? 301,
        'preserve_path': k['preserve_path'] ?? false, 'active': stimmt, 'approval_status': stimmt ? 'approved' : 'pending_dns',
        'approval_reason': stimmt ? 'Auto-Approval: DNS zeigt auf uns' : 'DNS zeigt noch nicht auf uns', 'owner_email': k['owner_email'] ?? 'technik@example.org', 'wohnung_bezeichnung': null,
      };
      umleitungen.add(neu);
      return (status: 200, json: neu);
    }
    final z = liste.where((x) => '${x['id']}' == id).firstOrNull;
    if (z == null) return _nein(404, 'Nicht gefunden');
    if (methode == 'DELETE') {
      liste.remove(z);
      return _ok;
    }
    if (methode != 'PUT') return null;
    if (k['approval_status'] != null && !const ['approved', 'pending_admin', 'pending_dns', 'rejected'].contains(k['approval_status'])) return _nein(400, 'Ungültiger Freigabe-Status');
    final erlaubt = route
        ? const ['backend_url', 'ssl', 'auth_required', 'rate_limit_per_min', 'active', 'notizen', 'protocol', 'entry_point', 'cert_resolver', 'strip_prefix', 'preserve_host',
            'read_timeout_s', 'hostname', 'owner_email', 'approval_status', 'approval_reason']
        : const ['source_host', 'source_path', 'target_url', 'http_code', 'preserve_path', 'active', 'notizen', 'owner_email', 'approval_status', 'approval_reason'];
    var geaendert = false;
    for (final feld in erlaubt) {
      if (k.containsKey(feld)) {
        z[feld] = k[feld] == '' ? null : k[feld];
        geaendert = true;
      }
    }
    if (!geaendert) return _nein(400, 'Keine Änderungen');
    return (status: 200, json: z);
  }

  /// null: geht mich nichts an. [darf]: die Person ist Technik oder Praesident.
  ApiAntwort? anfrage(String methode, String pfad, Map<dynamic, dynamic> k, {required bool darf, bool? nurTechnik}) {
    final uri = Uri.parse(pfad);
    final p = uri.path;
    final vpn = _vpnTechnik(methode, uri, k, darf: darf);
    if (vpn != null) return vpn;
    final mail = _mailTechnik(methode, uri, k, darf: darf);
    if (mail != null) return mail;
    final meldung = _meldungenTechnik(methode, uri, k, darf: darf);
    if (meldung != null) return meldung;
    final stand = _appsStandTechnik(methode, uri.path, darf: darf);
    if (stand != null) return stand;
    final ap = _apTechnik(methode, uri, k, darf: darf, nurTechnik: nurTechnik ?? darf);
    if (ap != null) return ap;
    final verbindung = _verbindungTechnik(methode, uri, darf: darf);
    if (verbindung != null) return verbindung;
    final noc = _nocTechnik(methode, uri, darf: darf);
    if (noc != null) return noc;
    final bericht = _berichteTechnik(methode, uri, k, nurTechnik: nurTechnik ?? darf);
    if (bericht != null) return bericht;
    // Routing: Bewohner bekommen auf denselben Pfaden ihre eigenen Eintraege (Bewohner-Attrappe)
    if (darf) {
      if (methode != 'GET' && perEmail && RegExp(r'^/api/isp/(reverse-proxy|redirects)(/\d+)?$').hasMatch(p)) {
        perEmail = false;
        return (status: 202, json: {'bestaetigung': 'email', 'id': 'kb_beispiel', 'email': 'e…@example.org', 'hinweis': 'Bitte den Link in der E-Mail bestätigen.', 'ablauf': '2026-12-24T12:00:00Z'});
      }
      final w = _webTechnik(methode, p, k);
      if (w != null) return w;
    }
    final anschluss = p == '/api/isp/subscribers' || RegExp(r'^/api/isp/subscribers/\d+').hasMatch(p);
    final fixIp = p == '/api/isp/fixed-ips' || RegExp(r'^/api/isp/fixed-ips/\d+$').hasMatch(p);
    final listen = p == '/api/isp/wohnungen-options' || p == '/api/isp/unifi-options';
    final portfreigabe = p == '/api/isp/portfreigaben' || RegExp(r'^/api/isp/portfreigaben/(\d+|abgleich)(/|$)').hasMatch(p);
    // Die Liste aller Netzwerk-Antraege gibt es nur fuer die Technik und nur ohne «nur=meine»; alle andern
    // bekommen vom Server ihre eigenen (kein 403) – das und das Anlegen (POST) gehoert nicht hierher
    final netzListe = darf && p == '/api/isp/vlan-requests' && methode == 'GET' && uri.queryParameters['nur'] != 'meine';
    // Antraege aller; die eigenen der Bewohner (/me) gehoeren nicht hierher
    final v6Technik = p == '/api/isp/ipv6-client' || RegExp(r'^/api/isp/ipv6-client/(\d+/|geraete/)').hasMatch(p);
    // Einzelne Antraege der Technik-Liste; die eigenen Netze der Bewohner fuehrt die Haupt-Attrappe
    final netzEinzel = _netzEinzel(methode, p);
    final routerListe = p == '/api/isp/ipv6-praefixe' || p == '/api/isp/client-vlan-routers' || p.startsWith('/api/isp/client-vlan-routers/');
    final meins = anschluss ||
        netzEinzel != null ||
        routerListe ||
        portfreigabe ||
        v6Technik ||
        netzListe ||
        fixIp ||
        listen ||
        p == '/api/isp/erschliessung' ||
        RegExp(r'^/api/isp/erschliessung/\d+/').hasMatch(p) ||
        p == '/api/isp/allgemeine-ports' ||
        RegExp(r'^/api/isp/allgemeine-ports/(\d+$|antraege/)').hasMatch(p);
    if (!meins) return null;
    // Fix-IPs lesen duerfen alle: Bewohner sehen (hier: keine) eigenen
    if (!darf && fixIp && methode == 'GET') return (status: 200, json: {'fixed_ips': <Object>[], 'is_admin': false});
    if (!darf) return _nein(403, 'Nur Technik/Präsident');
    if (methode != 'GET' && perEmail) {
      perEmail = false;
      return (status: 202, json: {'bestaetigung': 'email', 'id': 'kb_beispiel', 'email': 'e…@example.org', 'hinweis': 'Bitte den Link in der E-Mail bestätigen.', 'ablauf': '2026-12-24T12:00:00Z'});
    }
    if (p == '/api/isp/wohnungen-options') return (status: 200, json: {'wohnungen': wohnungen});
    if (p == '/api/isp/unifi-options') return (status: 200, json: unifi);
    if (anschluss) return _anschluss(methode, p, k);
    if (portfreigabe) return _portfreigabe(methode, p, k);
    if (v6Technik) return _v6Technik(methode, p, k);
    if (netzListe) return (status: 200, json: {'vlan_requests': [for (final z in netzAntraege) _netzZeile(z)], 'is_admin': true, 'nur_meine': false});
    if (routerListe) return _routerTechnik(methode, p, k) ?? _nein(404, 'Nicht gefunden');
    if (netzEinzel != null) return _netzTechnik(methode, netzEinzel.zeile, netzEinzel.zusatz, k);
    if (fixIp) return _fixIp(methode, p, k);
    if (p == '/api/isp/erschliessung') {
      _erschlAbgleichen();
      return (status: 200, json: {'antraege': erschl});
    }
    final e = RegExp(r'^/api/isp/erschliessung/(\d+)/(erledigen|ablehnen)$').firstMatch(p);
    if (e != null && methode == 'POST') {
      final z = erschl.where((a) => '${a['id']}' == e.group(1)).firstOrNull;
      if (z == null) return _nein(404, 'Antrag nicht gefunden');
      if (z['status'] != 'beantragt') return _nein(409, e.group(2) == 'ablehnen' ? 'Nur offene Anträge ablehnen' : 'Nur offene Anträge abschliessen');
      if (e.group(2) == 'ablehnen') {
        final grund = '${k['grund'] ?? ''}'.trim();
        if (grund.isEmpty || grund.length > 500) return _nein(400, 'Grund fehlt oder ist ungültig (höchstens 500 Zeichen)');
        z['status'] = 'abgelehnt';
        z['ablehnung_grund'] = grund;
        return _ok;
      }
      if (z['anschluss_aktiv'] != true) return _nein(409, 'Für dieses Objekt gibt es noch keinen aktiven Anschluss');
      z['status'] = 'erledigt';
      return _ok;
    }
    if (p == '/api/isp/allgemeine-ports' && methode == 'GET') return (status: 200, json: {'ports': _portsMitGeraeten(), 'antraege': antraege});
    final neu = p == '/api/isp/allgemeine-ports' && methode == 'POST';
    final port = RegExp(r'^/api/isp/allgemeine-ports/(\d+)$').firstMatch(p);
    if (neu || (port != null && methode == 'PUT')) {
      final bez = '${k['bezeichnung'] ?? ''}'.trim();
      if (bez.isEmpty || bez.length > 80) return _nein(400, 'Bezeichnung fehlt oder ist zu lang (höchstens 80 Zeichen)');
      final id = neu ? null : int.parse(port!.group(1)!);
      if (ports.any((x) => x['id'] != id && x['bezeichnung'] == bez)) return _nein(409, 'Diese Bezeichnung oder dieser Switch-Port ist schon erfasst');
      final felder = {
        'bezeichnung': bez,
        'haus': int.tryParse('${k['haus'] ?? ''}'),
        'switch_name': '${k['switch_name'] ?? ''}'.trim().isEmpty ? null : '${k['switch_name']}'.trim(),
        'switch_port': '${k['switch_port'] ?? ''}'.trim().isEmpty ? null : '${k['switch_port']}'.trim(),
        'notiz': '${k['notiz'] ?? ''}'.trim().isEmpty ? null : '${k['notiz']}'.trim(),
        'aktiv': k['aktiv'] != false,
      };
      if (neu) {
        ports.add({'id': _naechsterPort++, ...felder});
        return (status: 200, json: ports.last);
      }
      final z = ports.where((x) => x['id'] == id).firstOrNull;
      if (z == null) return _nein(404, 'Port nicht gefunden');
      z.addAll(felder);
      return (status: 200, json: z);
    }
    if (port != null && methode == 'DELETE') {
      final id = int.parse(port.group(1)!);
      if (antraege.any((a) => a['port_id'] == id)) return _nein(409, 'Zu diesem Port gibt es Anträge — bitte stilllegen statt löschen');
      final vorher = ports.length;
      ports.removeWhere((x) => x['id'] == id);
      return ports.length == vorher ? _nein(404, 'Port nicht gefunden') : _ok;
    }
    final a = RegExp(r'^/api/isp/allgemeine-ports/antraege/(\d+)/(gesehen|freigeben|ablehnen|entziehen)$').firstMatch(p);
    if (a == null) return _nein(404, 'Nicht gefunden: $methode $pfad');
    final id = int.parse(a.group(1)!);
    final z = _antrag(id);
    if (z == null) return _nein(404, 'Antrag nicht gefunden');
    switch (a.group(2)) {
      case 'gesehen':
        final pid = int.tryParse(uri.queryParameters['port_id'] ?? '') ?? z['port_id'] as int?;
        final v = _vergleich(id, pid);
        return (status: 200, json: {'text': v.text, 'fremd': v.fremd, 'abweichung': v.abweichung, 'passt': v.passt, 'block_vlan': 139});
      case 'freigeben':
        if (z['status'] != 'beantragt') return _nein(409, 'Nur offene Anträge freigeben');
        final pid = int.tryParse('${k['port_id'] ?? ''}');
        final ziel = ports.where((x) => x['id'] == pid && x['aktiv'] == true).firstOrNull;
        if (ziel == null) return _nein(400, 'Bitte einen aktiven allgemeinen Port wählen');
        final v = _vergleich(id, pid);
        if (v.fremd) return _nein(409, '${v.text} Freigeben ist so nicht möglich.');
        if (v.abweichung && k['abweichung_ok'] != true) return _nein(409, '${v.text} Bitte prüfen und die Abweichung bestätigen.', {'abweichung': true});
        z
          ..['status'] = 'aktiv'
          ..['port_id'] = pid
          ..['port_bezeichnung'] = ziel['bezeichnung']
          ..['ip'] = '${k['ip']}';
        return _ok;
      case 'ablehnen' || 'entziehen':
        final grund = '${k['grund'] ?? ''}'.trim();
        if (grund.isEmpty) return _nein(400, 'Grund fehlt');
        final soll = a.group(2) == 'ablehnen' ? 'beantragt' : 'aktiv';
        if (z['status'] != soll) return _nein(409, 'Der Antrag wurde inzwischen bearbeitet');
        z
          ..['status'] = a.group(2) == 'ablehnen' ? 'abgelehnt' : 'entzogen'
          ..['ablehnung_grund'] = grund;
        return _ok;
    }
    return _nein(404, 'Nicht gefunden: $methode $pfad');
  }
}
