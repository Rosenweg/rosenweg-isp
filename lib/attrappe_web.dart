// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Web-Routing und Mail-Relays der Haupt-API, nachgebaut fuer Tests und die Entwicklung ohne
/// Server: dieselben Regeln wie der Server aus Sicht eines Bewohners (nie Technik), mit
/// erfundenen Daten im Speicher. [anfrage] liefert null, wenn der Pfad nicht hierher gehoert.
///
/// Einhaengen in `Attrappe.senden`, vor dem `switch`:
/// `final w = _web.anfrage(methode, pfad, k); if (w != null) return w;`
class WebAttrappe {
  /// Namen, deren DNS «auf uns zeigt» (A/AAAA/CNAME). Tests fuellen das nach.
  final dnsStimmt = <String>{'alt.beispiel.example'};

  /// Domains, deren MX auf den Mailfilter zeigt.
  final mxStimmt = <String>{'haus9.example'};

  /// Zonen, die Rosenweg selbst verwaltet: dort kann «DNS jetzt einrichten» den CNAME setzen.
  final eigeneZonen = <String>['haus9.example'];

  static const cnameZiel = 'public.beispiel.example';
  static const mailfilter = 'pmg.rosenweg4303.ch';
  static const _v4 = '192.0.2.10';
  static const _v6 = '2001:db8::10';

  var _naechste = 70;

  final _routen = <Map<String, dynamic>>[
    {
      'id': 61, 'hostname': 'cloud.beispiel.example', 'backend_url': 'http://192.168.99.20:8080', 'public': false, 'auth_required': true,
      'ssl': true, 'active': false, 'notizen': null, 'approval_status': 'pending_dns', 'approval_reason': 'DNS zeigt noch nicht auf uns',
      'dns_verified_at': null,
    },
    {
      'id': 62, 'hostname': 'nas.haus9.example', 'backend_url': 'http://192.168.99.21:5000', 'public': true, 'auth_required': false,
      'ssl': true, 'active': false, 'notizen': null, 'approval_status': 'pending_dns', 'approval_reason': 'DNS zeigt noch nicht auf uns',
      'dns_verified_at': null,
    },
    // oeffentliche Route von jemand anderem: so gekuerzt liefert sie der Server mit
    {'id': 63, 'hostname': 'fremd.beispiel.example', 'public': true, 'active': true, 'ssl': true, 'approval_status': 'approved', 'backend_url': '', 'fremd': true},
  ];

  final _umleitungen = <Map<String, dynamic>>[
    {
      'id': 64, 'source_host': 'alt.beispiel.example', 'source_path': '/', 'target_url': 'https://www.beispiel.example/neu', 'http_code': 301,
      'preserve_path': false, 'active': true, 'approval_status': 'approved', 'approval_reason': 'Auto-Approval: DNS zeigt auf uns', 'notizen': null,
    },
  ];

  final _relays = <Map<String, dynamic>>[
    {
      'id': 65, 'domain': 'muster-verein.example', 'target_host': 'mail.muster-verein.example', 'target_port': 25, 'target_use_mx': false,
      'dkim_selector': null, 'approval_status': 'pending_dns', 'approval_reason': 'DNS zeigt noch nicht auf uns', 'active': false, 'notizen': null,
      'outbound_via_smarthost': false, 'outbound_this_month': 0, 'smtp2go_dkim_verified': false, 'smtp2go_rpath_verified': false,
      'smtp2go_dns_records': null,
    },
    {
      'id': 66, 'domain': 'haus9.example', 'target_host': '192.168.99.25', 'target_port': 587, 'target_use_mx': false,
      'dkim_selector': 'default', 'approval_status': 'approved', 'approval_reason': 'Freigegeben', 'active': true, 'notizen': null,
      'outbound_via_smarthost': true, 'outbound_this_month': 42, 'smtp2go_dkim_verified': true, 'smtp2go_rpath_verified': false,
      'smtp2go_dns_records': [
        {'purpose': 'DKIM', 'type': 'CNAME', 'name': 's1234._domainkey.haus9.example', 'value': 'dkim.versand.example'},
        {'purpose': 'Return-Path', 'type': 'CNAME', 'name': 'em1234.haus9.example', 'value': 'return.versand.example'},
      ],
      // Der Server liefert die ganze Zeile, also auch dieses Feld. Die App darf es nie lesen oder zeigen.
      'dkim_private_key': 'NUR-ATTRAPPE-GEHEIM-NIE-ZEIGEN',
    },
  ];

  // --- Regeln des Servers ---

  static final _host = RegExp(r'^(\*\.)?(?=.{1,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$');
  static final _pfad = RegExp(r'^\/[A-Za-z0-9._~\-\/]*$');
  static final _ip4 = RegExp(r'^(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(\.(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)){3}$');

  static bool _hostGueltig(Object? h) => _host.hasMatch('${h ?? ''}');
  static bool _nameGueltig(Object? h) => !'${h ?? ''}'.startsWith('*.') && _hostGueltig(h);
  static bool _ip(String s) {
    if (_ip4.hasMatch(s)) return true;
    if (!s.contains(':')) return false;
    try {
      Uri.parseIPv6Address(s);
      return true;
    } on FormatException {
      return false;
    }
  }

  static bool _zielGueltig(Object? h) => _nameGueltig('${h ?? ''}'.toLowerCase()) || _ip('${h ?? ''}');
  static bool _portGueltig(Object? p) => p is int ? p > 0 && p < 65536 : (p is String && _portGueltig(int.tryParse(p)));
  static bool _leer(Object? v) => v == null || v == '' || v == false || v == 0;
  static bool _urlGueltig(Object? u) {
    final x = Uri.tryParse('${u ?? ''}');
    return x != null && (x.scheme == 'http' || x.scheme == 'https') && (x.host.isNotEmpty || x.path.replaceAll('/', '').isNotEmpty);
  }

  /// hostNeedsAdminApproval
  static String? _brauchtTechnik(String h) {
    if (h.contains('rosenweg')) return 'enthaelt "rosenweg"';
    if (RegExp(r'^r\d+\.').hasMatch(h)) return 'r<Nummer>. Pattern reserviert (Hausnummern)';
    return null;
  }

  /// ispDecideApproval (ohne die Pruefung auf Ueberschneidung mit fremden Eintraegen)
  Map<String, dynamic> _entscheid(String host) {
    final technik = _brauchtTechnik(host);
    if (technik != null) return {'approval_status': 'pending_admin', 'approval_reason': technik, 'active': false};
    if (host.startsWith('*.')) return {'approval_status': 'pending_admin', 'approval_reason': 'Wildcard-Name', 'active': false};
    if (dnsStimmt.contains(host)) {
      return {'approval_status': 'approved', 'approval_reason': 'Auto-Approval: DNS zeigt auf uns', 'active': true, 'dns_verified_at': '2026-12-23T10:00:00Z'};
    }
    return {'approval_status': 'pending_dns', 'approval_reason': 'DNS zeigt noch nicht auf uns', 'active': false};
  }

  String? _zone(String host) => eigeneZonen.where((z) => host == z || host.endsWith('.$z')).firstOrNull;

  /// ispCheckDns
  Map<String, dynamic> _pruefung(String host) {
    final trifft = dnsStimmt.contains(host);
    final apex = host.split('.').where((t) => t.isNotEmpty).length <= 2;
    final zone = _zone(host);
    return {
      'hostname': host,
      'target': {'public_ipv4': null, 'public_ipv6': null, 'cname_target': cnameZiel, 'aufgeloest_ipv4': [_v4], 'aufgeloest_ipv6': [_v6]},
      'a': trifft ? [_v4] : null,
      'aaaa': trifft ? [_v6] : null,
      'cname': trifft ? [cnameZiel] : null,
      'matches': trifft,
      'error': null,
      'trifft_ueber': trifft ? 'cname' : null,
      'apex': apex,
      'empfehlung': trifft
          ? null
          : apex
              ? 'An der Zonenwurzel ist kein CNAME erlaubt — tragen Sie dort A $_v4 und AAAA $_v6 ein. Für Unterdomänen ist ein CNAME auf $cnameZiel besser, der folgt einem Adresswechsel von selbst.'
              : zone != null
                  ? 'Der Name liegt in unserer Zone $zone — wir können den CNAME auf $cnameZiel für Sie setzen.'
                  : 'Empfohlen: ein CNAME auf $cnameZiel. Der folgt einem Adresswechsel von selbst; feste A-/AAAA-Einträge müssen Sie bei jedem Wechsel einzeln nachziehen.',
      'resolver': 'oeffentlich',
      'cname_ziel': trifft ? cnameZiel : null,
      'eigene_zone': ?zone,
      if (zone != null) 'cf_records': trifft ? [{'type': 'CNAME', 'content': cnameZiel, 'proxied': false}] : <Object>[],
    };
  }

  static const _nichtGefunden = (status: 404, json: {'error': 'Nicht gefunden'});

  ApiAntwort _routeAnlegen(Map k) {
    if (_leer(k['hostname']) || _leer(k['backend_url'])) return (status: 400, json: {'error': 'hostname + backend_url Pflicht'});
    final host = '${k['hostname']}'.toLowerCase();
    if (!_hostGueltig(host)) return (status: 400, json: {'error': 'Ungültiger Hostname'});
    if (_routen.any((r) => r['hostname'] == host)) return (status: 409, json: {'error': 'Hostname bereits vergeben'});
    // Bewohner: nie direkt aktiv. Stimmt das DNS, sieht die Technik noch das Ziel an.
    var e = _entscheid(host);
    if (e['approval_status'] == 'approved') {
      e = {...e, 'approval_status': 'pending_admin', 'active': false, 'approval_reason': 'DNS ok — Backend wartet auf Admin-Freigabe'};
    }
    final zeile = <String, dynamic>{
      'id': _naechste++, 'hostname': host, 'backend_url': k['backend_url'], 'public': k['public'] == true, 'auth_required': k['auth_required'] == true,
      'ssl': true, 'notizen': _leer(k['notizen']) ? null : k['notizen'], 'dns_verified_at': null, ...e,
    };
    _routen.add(zeile);
    return (status: 200, json: zeile);
  }

  ApiAntwort _routePruefen(Map<String, dynamic> v) {
    final p = _pruefung('${v['hostname']}');
    final upd = <String, dynamic>{'last_dns_check_at': '2026-12-23T10:00:00Z'};
    if (p['matches'] == true) {
      upd['dns_verified_at'] = '2026-12-23T10:00:00Z';
      if (v['approval_status'] == 'pending_dns') {
        upd['approval_status'] = 'pending_admin';
        upd['approval_reason'] = 'DNS ok — Backend wartet auf Admin-Freigabe';
      }
    }
    v.addAll({for (final e in upd.entries) if (e.key != 'last_dns_check_at') e.key: e.value});
    return (status: 200, json: {...p, 'updated': upd});
  }

  /// ispDnsEinrichten + ispCfCnameSetzen
  ApiAntwort _dnsEinrichten(Map<String, dynamic> v) {
    final host = '${v['hostname']}';
    if (host.startsWith('*.')) return (status: 400, json: {'ok': false, 'grund': 'Für Wildcard-Namen setzen wir keinen DNS-Eintrag'});
    if (v['approval_status'] == 'pending_admin' || v['approval_status'] == 'rejected') {
      return (status: 403, json: {'ok': false, 'grund': 'Der Eintrag wartet auf die Freigabe durch einen Admin'});
    }
    final zone = _zone(host);
    final Map<String, dynamic> gesetzt;
    if (zone == null) {
      gesetzt = {'ok': false, 'grund': 'Nicht in einer Zone, die wir verwalten'};
    } else if (host == zone) {
      gesetzt = {'ok': false, 'grund': 'An der Zonenwurzel ist kein CNAME erlaubt'};
    } else if (dnsStimmt.contains(host)) {
      gesetzt = {'ok': true, 'unveraendert': true, 'grund': 'Zeigt bereits auf $cnameZiel'};
    } else {
      dnsStimmt.add(host);
      gesetzt = {'ok': true, 'grund': 'CNAME $host › $cnameZiel angelegt'};
    }
    final p = _pruefung(host);
    if (p['matches'] == true) {
      if (v['approval_status'] == 'pending_dns') v['approval_status'] = 'pending_admin';
      v['dns_verified_at'] = '2026-12-23T10:00:00Z';
    }
    return (status: 200, json: {...gesetzt, 'check': p});
  }

  ApiAntwort _umleitungAnlegen(Map k) {
    if (_leer(k['source_host']) || _leer(k['target_url'])) return (status: 400, json: {'error': 'source_host + target_url Pflicht'});
    final host = '${k['source_host']}'.toLowerCase();
    if (!_hostGueltig(host)) return (status: 400, json: {'error': 'Ungültiger Hostname'});
    final pfad = _leer(k['source_path']) ? '/' : '${k['source_path']}';
    if (!_pfad.hasMatch(pfad)) return (status: 400, json: {'error': 'Ungültiger Pfad'});
    if (!_urlGueltig(k['target_url'])) return (status: 400, json: {'error': 'Ziel muss eine http(s)-URL sein'});
    if (_umleitungen.any((r) => r['source_host'] == host && r['source_path'] == pfad)) {
      return (status: 409, json: {'error': 'source_host+path bereits vergeben'});
    }
    final zeile = <String, dynamic>{
      'id': _naechste++, 'source_host': host, 'source_path': pfad, 'target_url': k['target_url'], 'http_code': k['http_code'] ?? 301,
      'preserve_path': k['preserve_path'] == true, 'notizen': _leer(k['notizen']) ? null : k['notizen'], 'dns_verified_at': null, ..._entscheid(host),
    };
    _umleitungen.add(zeile);
    return (status: 200, json: zeile);
  }

  ApiAntwort _umleitungPruefen(Map<String, dynamic> v) {
    final p = _pruefung('${v['source_host']}');
    final upd = <String, dynamic>{'last_dns_check_at': '2026-12-23T10:00:00Z'};
    if (p['matches'] == true) {
      upd['dns_verified_at'] = '2026-12-23T10:00:00Z';
      if (v['approval_status'] == 'pending_dns') {
        upd['approval_status'] = 'approved';
        upd['active'] = true;
        upd['approval_reason'] = 'DNS verifiziert';
      }
    }
    v.addAll({for (final e in upd.entries) if (e.key != 'last_dns_check_at') e.key: e.value});
    return (status: 200, json: {...p, 'updated': upd});
  }

  /// mailRelayEingabeFehler
  static String? _relayFehler(Map k) {
    if (k['domain'] != null && !_nameGueltig('${k['domain']}'.toLowerCase())) return 'Ungültige Domain';
    if (k['target_host'] != null && k['target_host'] != '' && !_zielGueltig(k['target_host'])) return 'Ungültiger Ziel-Host';
    for (final f in const ['imap_sni_hostname', 'smtps_sni_hostname']) {
      if (!_leer(k[f]) && !_nameGueltig('${k[f]}'.toLowerCase())) return 'Ungültiger Hostname ($f)';
    }
    for (final f in const ['imap_host', 'smtps_host']) {
      if (!_leer(k[f]) && !_zielGueltig(k[f])) return 'Ungültiger Host ($f)';
    }
    for (final f in const ['target_port', 'imap_port', 'smtps_port']) {
      if (k[f] != null && k[f] != '' && !_portGueltig(k[f])) return 'Ungültiger Port ($f)';
    }
    return null;
  }

  ApiAntwort _relayAnlegen(Map k) {
    if (_leer(k['domain']) || _leer(k['target_host'])) return (status: 400, json: {'error': 'domain + target_host Pflicht'});
    if (k['domain'] is! String || k['target_host'] is! String) return (status: 400, json: {'error': 'Ungültige Eingabe'});
    final f = _relayFehler(k);
    if (f != null) return (status: 400, json: {'error': f});
    final domain = '${k['domain']}'.toLowerCase();
    if (_relays.any((r) => r['domain'] == domain)) return (status: 409, json: {'error': 'Domain bereits registriert'});
    var e = _entscheid(domain);
    if (e['approval_status'] == 'approved') {
      e = {...e, 'approval_status': 'pending_admin', 'active': false, 'approval_reason': 'DNS ok — Ziel wartet auf Admin-Freigabe'};
    }
    final zeile = <String, dynamic>{
      'id': _naechste++, 'domain': domain, 'target_host': k['target_host'], 'target_port': k['target_port'] ?? 25, 'target_use_mx': k['target_use_mx'] == true,
      'dkim_selector': _leer(k['dkim_selector']) ? null : k['dkim_selector'], 'notizen': _leer(k['notizen']) ? null : k['notizen'],
      'imap_sni_hostname': _leer(k['imap_sni_hostname']) ? null : '${k['imap_sni_hostname']}'.toLowerCase(), 'imap_host': _leer(k['imap_host']) ? null : k['imap_host'],
      'imap_port': k['imap_port'] ?? 993,
      'smtps_sni_hostname': _leer(k['smtps_sni_hostname']) ? null : '${k['smtps_sni_hostname']}'.toLowerCase(), 'smtps_host': _leer(k['smtps_host']) ? null : k['smtps_host'],
      'smtps_port': k['smtps_port'] ?? 465,
      'outbound_via_smarthost': false, 'smtp2go_dkim_verified': false, 'smtp2go_rpath_verified': false, 'smtp2go_dns_records': null, 'dkim_private_key': null,
      ...e,
    };
    _relays.add(zeile);
    return (status: 200, json: zeile);
  }

  /// mailRelayMxPruefen: Bewohner heben mit passender MX nur von pending_dns auf pending_admin.
  ApiAntwort _mxPruefen(Map<String, dynamic> v) {
    final trifft = mxStimmt.contains(v['domain']);
    final upd = <String, dynamic>{'last_dns_check_at': '2026-12-23T10:00:00Z'};
    if (trifft && v['approval_status'] == 'pending_dns') {
      upd['approval_status'] = 'pending_admin';
      upd['dns_verified_at'] = '2026-12-23T10:00:00Z';
      upd['approval_reason'] = 'MX ok — Ziel wartet auf Admin-Freigabe';
      v['approval_status'] = upd['approval_status'];
      v['approval_reason'] = upd['approval_reason'];
    }
    return (
      status: 200,
      json: {
        'mx': trifft ? [{'exchange': mailfilter, 'priority': 10}] : [{'exchange': 'mx.anderswo.example', 'priority': 10}],
        'target': {'public_ipv4': null, 'public_ipv6': null, 'cname_target': cnameZiel},
        'erwartet': mailfilter,
        'matches': trifft,
        'updated': upd,
      }
    );
  }

  ApiAntwort _smarthostPruefen(Map<String, dynamic> v) {
    if (v['outbound_via_smarthost'] != true) return (status: 400, json: {'error': 'Smarthost ist für diese Domain nicht aktiviert'});
    // In der Attrappe sind die Eintraege nach dem Nachpruefen gesetzt.
    v['smtp2go_dkim_verified'] = true;
    v['smtp2go_rpath_verified'] = true;
    return (status: 200, json: {'status': {'dkim_verified': true, 'rpath_verified': true, 'records': v['smtp2go_dns_records']}});
  }

  /// Antwort fuer [methode] und [pfad] mit dem JSON-Koerper [k]; null = nicht meins.
  ApiAntwort? anfrage(String methode, String pfad, Map k) {
    switch ('$methode $pfad') {
      case 'GET /api/isp/dns-info':
        return (
          status: 200,
          json: {
            'public_ipv4': null,
            'public_ipv6': null,
            'cname_target': cnameZiel,
            'pmg_hostname': mailfilter,
            'aufgeloest': {
              cnameZiel: {'ipv4': [_v4], 'ipv6': [_v6]},
              mailfilter: {'ipv4': ['192.0.2.25'], 'ipv6': ['2001:db8::25']},
            },
            'ohne_aaaa': <String>[],
          }
        );
      case 'GET /api/isp/reverse-proxy':
        return (status: 200, json: {'routes': _routen, 'is_admin': false});
      case 'POST /api/isp/reverse-proxy':
        return _routeAnlegen(k);
      case 'GET /api/isp/redirects':
        return (status: 200, json: {'redirects': _umleitungen, 'is_admin': false});
      case 'POST /api/isp/redirects':
        return _umleitungAnlegen(k);
      case 'GET /api/isp/mail-relays':
        return (status: 200, json: {'mail_relays': _relays, 'is_admin': false, 'current_month': '2026-12'});
      case 'POST /api/isp/mail-relays':
        return _relayAnlegen(k);
    }
    final m = RegExp(r'^(POST|DELETE) /api/isp/(reverse-proxy|redirects|mail-relays)/(\d+)(/[a-z/-]+)?$').firstMatch('$methode $pfad');
    if (m == null) return null;
    final id = int.parse(m.group(3)!);
    final zusatz = m.group(4);
    final liste = switch (m.group(2)) { 'reverse-proxy' => _routen, 'redirects' => _umleitungen, _ => _relays };
    final v = liste.where((x) => x['id'] == id).firstOrNull;
    if (v == null) return _nichtGefunden;
    if (v['fremd'] == true) return (status: 403, json: {'error': 'Nur Owner oder Admin'});
    if (methode == 'DELETE') {
      if (zusatz != null) return _nichtGefunden;
      liste.remove(v);
      return (status: 200, json: {'ok': true});
    }
    return switch ((m.group(2), zusatz)) {
      ('reverse-proxy', '/recheck-dns') => _routePruefen(v),
      ('reverse-proxy', '/dns-einrichten') => _dnsEinrichten(v),
      ('redirects', '/recheck-dns') => _umleitungPruefen(v),
      ('mail-relays', '/recheck-dns') => _mxPruefen(v),
      ('mail-relays', '/smarthost/recheck') => _smarthostPruefen(v),
      _ => _nichtGefunden,
    };
  }
}
