// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/foundation.dart' show ValueNotifier, kIsWeb;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'attrappe_allgemein.dart';
import 'attrappe_dose.dart';
import 'attrappe_erschliessung.dart';
import 'attrappe_technik.dart';
import 'attrappe_vxlan.dart';
import 'attrappe_web.dart';
import 'dienste.dart';
import 'internet_messung.dart';
import 'speedtest.dart';
import 'wireguard.dart';

/// Als wen man die Vorfuehrung sieht (Web-Version und RW_ATTRAPPE): damit sich alles ohne echte
/// Daten durchklicken laesst, auch der Bereich «Technik».
enum VorfuehrPerson {
  bewohner('Bewohnerin', 'Wohnung mit Anschluss, eigene Netze, VPN und Mail'),
  technik('Technik', 'zusätzlich der ganze Bereich «Technik»'),
  praesident('Präsident', 'Bereich «Technik» ohne Problemmeldungen und Zugriffsprotokoll'),
  ohneWohnung('Ohne Wohnung', 'Konto ohne Anschluss: was jemand vor dem Einzug sieht');

  const VorfuehrPerson(this.titel, this.text);
  final String titel;
  final String text;
}

/// Die gewaehlte Person der Vorfuehrung. Neue Attrappen uebernehmen sie; [vorfuehrPersonSetzen]
/// stellt auch die laufende um.
final vorfuehrPerson = ValueNotifier<VorfuehrPerson>(VorfuehrPerson.bewohner);

/// Attrappe der laufenden Vorfuehrung (main.dart legt sie mit [Attrappe.vorfuehrung] an).
Attrappe? _vorfuehrAttrappe;

/// Person der Vorfuehrung wechseln: die laufende Attrappe antwortet ab sofort als [p].
void vorfuehrPersonSetzen(VorfuehrPerson p) {
  _vorfuehrAttrappe?.person = p;
  vorfuehrPerson.value = p;
}

/// Antwortet wie die Haupt-API, mit erfundenen Daten (keine echten Personen, Passwoerter
/// oder Schluessel). Fuer Tests, Bildschirmfotos und Entwicklung ohne Server
/// (--dart-define=RW_ATTRAPPE=1).
class Attrappe implements Transport {
  Attrappe();

  /// Fuer die Vorfuehrung (main.dart): antwortet als die gewaehlte [vorfuehrPerson] und laesst sich
  /// mit [vorfuehrPersonSetzen] umstellen. Tests nehmen `Attrappe()` und stellen selbst.
  factory Attrappe.vorfuehrung() => _vorfuehrAttrappe = Attrappe()..person = vorfuehrPerson.value;

  /// Stellt [technik], [praesident] und [ohneWohnung] passend zur Person.
  set person(VorfuehrPerson p) {
    technik = p == VorfuehrPerson.technik;
    praesident = p == VorfuehrPerson.praesident;
    ohneWohnung = p == VorfuehrPerson.ohneWohnung;
  }

  /// Alle Anfragen in der Reihenfolge (fuer Tests).
  final anfragen = <({String methode, String pfad, Object? koerper})>[];

  /// Naechste Antwort fuer einen Pfad erzwingen (Tests), z. B. einen Fehler:
  /// `erzwungen['GET /api/wifi'] = (status: 503, json: null);`
  final erzwungen = <String, ApiAntwort>{};

  /// Wie [erzwungen], gilt aber fuer jede Anfrage auf dem Pfad, bis der Eintrag entfernt wird
  /// (z. B. eine entzogene Rolle: der Pfad antwortet jedem Abruf mit 403).
  final erzwungenImmer = <String, ApiAntwort>{};

  /// Ohne Wohnung: kein Anschluss, kein Haus-WLAN, kein VPN (Test fuer "nicht bewohnt").
  bool ohneWohnung = false;

  final _ich = <String, dynamic>{
    'id': 7,
    'username': 'erika.muster',
    'name': 'Erika Muster',
    'email': 'erika.muster@example.org',
    'role': 'user',
    'groups': ['r9-bewohner', 'bewohner'],
    'permissions': {'dashboard': 'read'},
  };

  var _mac = '94:2a:6f:1c:3b:af';
  var _gastnetz = false;
  var _naechsteReservierung = 22;

  /// Eigene Reservierungen im Block 100.64.99.30–39 (Einheit 3): letzte Stelle -> Angaben.
  final _reserviert = <int, Map<String, dynamic>>{
    31: {'id': 21, 'mac': 'd8:3a:dd:10:20:31', 'bezeichnung': 'Drucker Büro'},
  };

  var _naechstePf = 42;
  final _pf = <Map<String, dynamic>>[
    {
      'id': 41, 'art': 'geraet', 'subscriber_id': 1, 'wohnung_bezeichnung': 'RW9-3.OG', 'haus': 9, 'ziel_ip': '100.64.99.31', 'ziel_ip6': null,
      'ziel_port': 631, 'protokoll': 'tcp', 'umfang': 'gbt', 'quell_haeuser': [9, 13], 'quell_text': 'Häuser 9, 13', 'oeffentlicher_port': null,
      'bezeichnung': 'Drucker für Haus 13', 'status': 'aktiv',
      'erreichbar': [{'wo': 'GBT', 'adresse': '100.64.99.31:631'}],
    },
  ];

  /// Technik-Endpunkte (attrappe_technik.dart). Ohne [technik] antworten sie mit 403.
  final tk = TechnikAttrappe();

  /// Netze und Geräte an der Dose: Bewohner und Technik sehen dasselbe.
  final dose = DoseAttrappe();

  /// Die Person gehoert zur Gruppe Technik (sieht den Bereich «Technik»).
  bool get technik => (_ich['groups'] as List).contains('Technik');
  set technik(bool an) => _ich['groups'] = [
        for (final g in _ich['groups'] as List)
          if (g != 'Technik') g,
        if (an) 'Technik',
      ];

  /// Die Person ist Praesident: sieht den Bereich «Technik», bekommt aber nicht, was der Server nur
  /// der Gruppe Technik gibt (Problemmeldungen, Zugriffsprotokoll).
  bool get praesident => (_ich['groups'] as List).contains('Präsident');
  set praesident(bool an) => _ich['groups'] = [
        for (final g in _ich['groups'] as List)
          if (g != 'Präsident') g,
        if (an) 'Präsident',
      ];

  final _web = WebAttrappe();
  /// Geraete an allgemeinen Anschluessen (attrappe_allgemein.dart); Tests stellen daran.
  final allg = AllgAttrappe();

  /// Antraege auf Erschliessung (attrappe_erschliessung.dart); ein Objekt ohne Anschluss gibt es nur mit [ohneWohnung].
  final erschl = ErschlAttrappe();
  /// VXLAN und VRF (Tests stellen hier z. B. einen Fehler des Routers ein).
  final vx = VxAttrappe();

  var _naechsterV6 = 52;

  /// IPv6-Angaben des Hausnetzes, wie sie der Server aus der UDM liest (Link-Local erfunden).
  static const _hausV6 = <String, dynamic>{'praefix': '2a02:16a:1400:15::/64', 'praefixlaenge': 64, 'gateway': '2a02:16a:1400:15::1', 'gateway_link_local': 'fe80::1:2ff:fe03:405', 'dns': ['2a02:16a:1400:15::1'], 'automatisch': true};

  /// IPv6-/60 fuer eigene Router (ipv6-client): ein aktives fuer den Router am Anschluss.
  final _v6 = <Map<String, dynamic>>[
    {
      'id': 51, 'subscriber_id': 1, 'geraet_mac': '94:2a:6f:1c:3b:af', 'geraet_bezeichnung': 'Router am Anschluss', 'geraet_ip': '100.64.99.50',
      'status': 'aktiv', 'praefix': '2a02:16a:1400:f930::/60', 'wohnung_bezeichnung': 'RW9-3.OG', 'haus': 9, 'ablehnung_grund': null,
      'einrichtung': {
        'praefix': '2a02:16a:1400:f930::/60',
        'praefixlaenge': 60,
        'wan': {'adresse': '2a02:16a:1400:15:962a:6fff:fe1c:3baf', ..._hausV6},
        'praefixe64': [for (var i = 0; i < 16; i++) '2a02:16a:1400:f93${i.toRadixString(16)}::/64'],
        'hinweise': [
          'Im Router als statische IPv6-Präfixe eintragen (je Netz ein /64 aus der Liste), kein NAT/NPTv6.',
          'Die WAN-Adresse muss fest bleiben (EUI-64 oder fest eingestellt, keine Privacy-Adresse): an sie ist das /60 geroutet.',
        ],
      },
    },
  ];

  List<Map<String, dynamic>> get _v6Geraete => [
        {'ip': '100.64.99.50', 'mac': _mac, 'bezeichnung': 'Router am Anschluss', 'anschluss_router': true},
        for (final e in _reserviert.entries) {'ip': '100.64.99.${e.key}', 'mac': e.value['mac'], 'bezeichnung': e.value['bezeichnung']},
      ];

  var _naechstesNetz = 10;

  /// Netzwerk-Antraege (vlan-requests): ein laufendes eigenes Netz mit WLAN, eines als Mitnutzer,
  /// ein offener Antrag.
  final _netze = <Map<String, dynamic>>[
    {
      'id': 7, 'status': 'deployed', 'gewuenschter_name': 'Werkstatt', 'zweck': 'Maschinen und Messgeräte in der Werkstatt', 'kind': 'subnet', 'art': 'vlan',
      'vlan_id': 907, 'subnet_v4': '192.168.99.48/28', 'is_owner': true, 'is_mitnutzer': false, 'mitnutzer_emails': ['max@beispiel.example'],
      'with_wlan': true, 'wlan_password': 'Beispiel-Werkstatt-77', 'unifi_network_id': 'netz-7', 'wohnung_id': 3, 'wohnung_bezeichnung': 'RW9-3.OG',
      'gewuenschte_groesse': '/28', 'geraete_anzahl': 8, 'internet_zugriff': true, 'vrf_name': null, 'vrf_id': null, 'router_art': 'routeros',
      'einstellungen': {
        'dhcp_von': '192.168.99.50', 'dhcp_bis': '192.168.99.62', 'subnet': '192.168.99.48/28', 'maske': '255.255.255.240',
        'gateway': '192.168.99.49', 'dns': ['192.168.99.49'], 'vlan': 907, 'ipv6_praefix': '2a02:16a:1400:f090::/64', 'ipv6_gateway': '2a02:16a:1400:f090::1',
        'ipv6_dns': ['2a02:16a:1400:15::1'],
      },
    },
    {
      'id': 8, 'status': 'deployed', 'gewuenschter_name': 'Atelier', 'zweck': 'Gemeinsames Atelier im Hobbyraum', 'kind': 'vlan', 'art': 'vlan',
      'vlan_id': 911, 'subnet_v4': null, 'is_owner': false, 'is_mitnutzer': true, 'mitnutzer_emails': <String>[],
      'with_wlan': false, 'wlan_password': null, 'unifi_network_id': null, 'wohnung_bezeichnung': 'RW9-HR2', 'internet_zugriff': true,
    },
    {
      'id': 9, 'status': 'pending', 'gewuenschter_name': 'Smart-Home', 'zweck': 'Lampen und Sensoren getrennt vom Hausnetz', 'kind': 'subnet', 'art': 'vlan',
      'vlan_id': null, 'subnet_v4': null, 'is_owner': true, 'is_mitnutzer': false, 'mitnutzer_emails': <String>[],
      'with_wlan': true, 'wlan_password': null, 'unifi_network_id': null, 'wohnung_id': 3, 'wohnung_bezeichnung': 'RW9-3.OG',
      'gewuenschte_groesse': '/29', 'geraete_anzahl': 5, 'internet_zugriff': true, 'vrf_name': null,
    },
  ];

  /// Wie der Server (vlanAntragFehler), soweit es die App betrifft.
  String? _netzFehler(Map k, {required bool neu}) {
    if (neu && '${k['zweck'] ?? ''}'.trim().isEmpty) return 'zweck erforderlich';
    final name = k['gewuenschter_name'];
    if (name != null && !RegExp(r'^[A-Za-z0-9 ._-]{1,32}$').hasMatch('$name')) return 'Name: höchstens 32 Zeichen, ohne Umlaute';
    if (k['kind'] != null && k['kind'] != 'vlan' && k['kind'] != 'subnet') return 'kind muss vlan oder subnet sein';
    final g = k['gewuenschte_groesse'];
    if (g != null && !RegExp(r'^/\d{1,2}$').hasMatch('$g')) return 'Grösse als /NN angeben';
    return null;
  }

  static const _netzFelder = ['zweck', 'gewuenschter_name', 'gewuenschte_groesse', 'geraete_anzahl', 'internet_zugriff', 'andere_vlans_zugriff', 'kind', 'with_wlan', 'mitnutzer_emails'];

  ApiAntwort _netzAnfrage(String methode, int id, String? zusatz, Map k) {
    final v = _netze.where((x) => x['id'] == id).firstOrNull;
    if (v == null) return (status: 404, json: {'error': 'Nicht gefunden'});
    final eigen = v['is_owner'] == true;
    if (zusatz == '/wlan-passwort' && methode == 'PUT') {
      if (v['with_wlan'] != true || v['unifi_network_id'] == null) return (status: 409, json: {'error': 'Dieses Netz hat (noch) kein eigenes WLAN'});
      final pw = k['passwort'];
      if (pw == 'Schon-Vergeben-1') return (status: 409, json: {'error': 'Dieses Passwort ist schon vergeben – bitte ein anderes wählen'});
      v['wlan_password'] = pw ?? 'Beispiel-Gewuerfelt-42';
      return (status: 200, json: {'ok': true, 'wlan_password': v['wlan_password']});
    }
    if (zusatz != null) return (status: 404, json: {'error': 'Nicht gefunden'});
    if (methode == 'DELETE') {
      if (!eigen && v['is_mitnutzer'] != true) return (status: 403, json: {'error': 'Nur Antragsteller oder Mitnutzer'});
      _netze.remove(v);
      return (status: 200, json: eigen ? {'ok': true} : {'ok': true, 'ausgetragen': true});
    }
    if (methode == 'PUT' && k.length == 1 && k.containsKey('vrf_id')) {
      // Sonderfall des Servers: allein das VRF waehlt der Antragsteller auch nach der Genehmigung.
      if (!eigen) return (status: 403, json: {'error': 'VRF wählt nur der Antragsteller'});
      if (k['vrf_id'] != null && vx.vrfName(k['vrf_id']) == null) return (status: 400, json: {'error': 'VRF nicht gefunden'});
      v['vrf_id'] = k['vrf_id'];
      v['vrf_name'] = vx.vrfName(k['vrf_id']);
      return (status: 200, json: {...v, if (v['status'] == 'deployed') 'provisioning': {'ok': true}});
    }
    if (methode == 'PUT') {
      if (!eigen) return (status: 403, json: {'error': 'Nur der Antragsteller kann ändern'});
      if (v['status'] != 'pending') return (status: 409, json: {'error': 'Antrag ist schon entschieden'});
      final f = _netzFehler(k, neu: false);
      if (f != null) return (status: 400, json: {'error': f});
      for (final n in _netzFelder) {
        if (k.containsKey(n)) v[n] = k[n];
      }
      return (status: 200, json: v);
    }
    return (status: 404, json: {'error': 'Nicht gefunden'});
  }

  /// Wie der Server (eingabePruefen, pfAnlegen), soweit es die App betrifft.
  ApiAntwort _pfAnlegen(Map k) {
    final port = int.tryParse('${k['ziel_port'] ?? ''}');
    if (port == null || port < 1 || port > 65535) return (status: 400, json: {'error': 'Port des Geräts muss eine Zahl von 1 bis 65535 sein'});
    if (!const ['tcp', 'udp', 'beide'].contains(k['protokoll'])) return (status: 400, json: {'error': 'Protokoll muss tcp, udp oder beide sein'});
    if (!const ['gbt', 'internet'].contains(k['umfang'])) return (status: 400, json: {'error': 'Umfang muss «gbt» (nur im GBT) oder «internet» sein'});
    final haeuser = [for (final h in (k['quell_haeuser'] as List? ?? const [9, 11, 13, 0])) h as int];
    if (k['umfang'] == 'gbt' && haeuser.isEmpty) return (status: 400, json: {'error': 'Mindestens ein Haus wählen, aus dem zugegriffen werden darf'});
    final bez = '${k['bezeichnung'] ?? ''}'.trim();
    if (bez.isEmpty || bez.length > 80) return (status: 400, json: {'error': 'Bezeichnung fehlt oder ist ungültig (höchstens 80 Zeichen, keine < > oder Steuerzeichen)'});
    final ip = '${k['ziel_ip'] ?? ''}';
    if (k['subscriber_id'] != 1 || !_reserviert.keys.any((n) => '100.64.99.$n' == ip)) {
      return (status: 409, json: {'error': 'Für diese Adresse gibt es keine Reservierung an Ihrem Anschluss'});
    }
    if (_pf.any((f) => f['ziel_ip'] == ip && f['ziel_port'] == port && f['status'] != 'abgelehnt')) {
      return (status: 409, json: {'error': 'Für dieses Gerät und diesen Port gibt es schon die Freigabe #${_pf.first['id']}'});
    }
    final id = _naechstePf++;
    final internet = k['umfang'] == 'internet';
    final oeff = internet ? 9000 + (id - 40) : null;
    _pf.insert(0, {
      'id': id, 'art': 'geraet', 'subscriber_id': 1, 'wohnung_bezeichnung': 'RW9-3.OG', 'haus': 9, 'ziel_ip': ip, 'ziel_ip6': k['ziel_ip6'],
      'ziel_port': port, 'protokoll': k['protokoll'], 'umfang': k['umfang'], 'quell_haeuser': haeuser,
      'quell_text': haeuser.length == 4 ? 'alle Häuser' : (haeuser.isEmpty ? 'keine Häuser' : 'Häuser ${haeuser.map((h) => h == 0 ? 'RK' : '$h').join(', ')}'),
      'oeffentlicher_port': oeff, 'bezeichnung': bez, 'status': 'beantragt',
      'erreichbar': [
        {'wo': 'GBT', 'adresse': '$ip:$port'},
        if (internet) {'wo': 'Internet', 'adresse': 'public.rosenweg4303.ch:$oeff'},
      ],
    });
    return (status: 200, json: _pf.first);
  }

  /// Geraete, die gerade ohne Reservierung eine Adresse des Blocks benutzen.
  final _clients = <int, Map<String, dynamic>>{
    32: {'mac': '3c:22:fb:10:20:32', 'name': 'laptop-erika'},
  };

  Map<String, dynamic> _adressblock() => {
        'haus': 9,
        'einheit_nr': 3,
        'vlan': 99,
        'netz': '100.64.99.0/24',
        'angaben': {'ip': null, 'praefix': 24, 'maske': '255.255.255.0', 'gateway': '100.64.99.1', 'dns': ['100.64.99.1'], 'ipv6': _hausV6},
        'adressen': [
          for (var n = 30; n < 40; n++)
            {
              'ip': '100.64.99.$n',
              'letzte': n,
              'zweck': n == 30 ? 'Usernetz-Router (Einheit) – von der Technik vorgegeben' : null,
              'technik': n == 30,
              'belegt': n == 30 || _reserviert.containsKey(n) || _clients.containsKey(n),
              'quelle': _clients.containsKey(n) ? 'client' : (_reserviert.containsKey(n) ? 'reservierung' : (n == 30 ? 'technik' : null)),
              'mac': _clients[n]?['mac'] ?? _reserviert[n]?['mac'],
              'name': _reserviert[n]?['bezeichnung'] ?? _clients[n]?['name'],
              'reserviert': _reserviert.containsKey(n),
              'eigene_reservierung_id': _reserviert[n]?['id'],
            },
        ],
      };

  /// Wie der Server (reservierungAnlegen): Block, Technik-Adresse, MAC, Bezeichnung, frei.
  ApiAntwort _reservieren(Map k) {
    final m = RegExp(r'^100\.64\.99\.(\d{1,3})$').firstMatch('${k['ip'] ?? ''}'.trim());
    final n = m == null ? null : int.parse(m.group(1)!);
    if (n == null || n < 30 || n > 39) return (status: 400, json: {'error': 'Die Adresse liegt nicht in deinem Adressblock'});
    if (n == 30) return (status: 400, json: {'error': 'Diese Adresse (Usernetz-Router (Einheit) – von der Technik vorgegeben) verwaltet die Technik'});
    final mac = '${k['mac'] ?? ''}'.toLowerCase();
    if (!RegExp(r'^[0-9a-f]{2}(:[0-9a-f]{2}){5}$').hasMatch(mac)) return (status: 400, json: {'error': 'Keine gültige MAC-Adresse'});
    final bez = '${k['bezeichnung'] ?? ''}'.trim();
    if (bez.isEmpty || bez.length > 80) return (status: 400, json: {'error': 'Bezeichnung fehlt oder ist ungültig (höchstens 80 Zeichen)'});
    if (_clients.containsKey(n) && _clients[n]!['mac'] != mac) return (status: 409, json: {'error': 'Die Adresse wird gerade von einem anderen Gerät benutzt'});
    if (_reserviert.containsKey(n)) return (status: 409, json: {'error': 'Die Adresse ist schon reserviert'});
    if (mac == _mac || _reserviert.values.any((r) => r['mac'] == mac)) {
      return (status: 409, json: {'error': 'Diese MAC ist schon einem Anschluss oder einer Reservierung zugeordnet'});
    }
    final id = _naechsteReservierung++;
    _reserviert[n] = {'id': id, 'mac': mac, 'bezeichnung': bez};
    return (status: 200, json: {'ok': true, 'id': id, 'ip': '100.64.99.$n', 'mac': mac, 'bezeichnung': bez});
  }
  var _naechsteVpn = 3;
  var _naechsteMail = 12;
  final _vpn = <Map<String, dynamic>>[
    {
      'id': 1,
      'bezeichnung': 'Handy von Erika',
      'assigned_ip': '100.64.99.201',
      'active': true,
      'gesperrt': false,
      'schluessel': 'geraet',
      'backend': 'wireguard',
      'username': 'peer-1',
      'public_key': 'HANDY-OEFFENTLICH-NUR-ATTRAPPE-0000000000000=',
      'last_connect_at': null,
      'notizen': 'vlan=99 name=Handy von Erika',
    },
    {
      'id': 2,
      'bezeichnung': 'Laptop',
      'assigned_ip': '100.64.99.202',
      'active': true,
      'gesperrt': false,
      'schluessel': 'server',
      'backend': 'wireguard',
      'username': 'peer-2',
      'notizen': 'vlan=99 name=Laptop',
    },
  ];
  final _mail = <Map<String, dynamic>>[
    {'id': 11, 'local_part': 'erika', 'domain': 'beispiel.example', 'status': 'approved', 'has_initial_password': true, 'initial_password': 'Beispiel-Anfang-1234',
      'auto_approved': true, 'full_name': 'Erika Muster', 'quota_mb': 1024, 'approval_reason': null,
      'imap_sni_hostname': 'imap.beispiel.example', 'imap_port': 993, 'smtps_sni_hostname': 'smtp.beispiel.example', 'smtps_port': 465},
  ];

  @override
  Future<ApiAntwort> senden(String methode, String pfad, {Object? koerper}) async {
    anfragen.add((methode: methode, pfad: pfad, koerper: koerper));
    final z = erzwungen.remove('$methode $pfad') ?? erzwungenImmer['$methode $pfad'];
    if (z != null) return z;
    final k = koerper is Map ? koerper : const {};
    final d = ohneWohnung ? null : dose.anfrage(methode, pfad, k, darf: technik || praesident, antraege: _netze, sonstEingetragen: _reserviert.length + 1);
    if (d != null) return d;
    final t = tk.anfrage(methode, pfad, k, darf: technik || praesident, nurTechnik: technik);
    if (t != null) return t;
    final fach = ohneWohnung ? null : (_web.anfrage(methode, pfad, k) ?? allg.anfrage(methode, pfad, k) ?? vx.fremdEntscheid(methode, pfad, k) ?? vx.anfrage(methode, pfad, k, netze: _netze, technik: technik));
    if (fach != null) return fach;
    final e = erschl.anfrage(methode, pfad, k, ohneAnschluss: ohneWohnung);
    if (e != null) return e;
    switch ('$methode $pfad') {
      case 'GET /api/auth/me':
        return (status: 200, json: {'user': _ich});
      case 'GET /api/isp/subscribers/me':
        return (
          status: 200,
          json: {
            'subscribers': ohneWohnung
                ? []
                : [
                    {
                      'id': 1,
                      'label': 'RW9-3.OG',
                      'status': 'aktiv',
                      'vlan': 99,
                      'typ': 'FTTH',
                      'stweg': 'RW9',
                      'switch': 'sw-haus9',
                      'port': '12',
                      'down_mbps': 1000,
                      'up_mbps': 1000,
                      'reserviert_ip': '100.64.99.50',
                      'mac': _mac,
                      'mac_hinterlegt': true,
                      'netz_name': 'RW9-Clients',
                      'zustand': 'aktiv',
                      'grund': 'Gerät da unter 100.64.99.50 (router)',
                      'statisch': {'ip': '100.64.99.50', 'praefix': 24, 'maske': '255.255.255.0', 'gateway': '100.64.99.1', 'dns': ['100.64.99.1'], 'ipv6': _hausV6},
                      'gastnetz': _gastnetz,
                      'adressblock': _adressblock(),
                    }
                  ],
          }
        );
      case 'GET /api/isp/subscribers/me/1/gesehen':
        final schon = {_mac, for (final r in _reserviert.values) r['mac']};
        return (
          status: 200,
          json: {
            'geraete': [
              {'mac': '3c:52:82:10:20:30', 'name': 'Drucker-Buero', 'hersteller': 'HP', 'zuletzt': '2026-12-26T09:12:00.000Z', 'eingetragen': schon.contains('3c:52:82:10:20:30')},
              {'mac': '00:11:32:aa:bb:cc', 'name': null, 'hersteller': 'Synology', 'zuletzt': '2026-12-26T08:40:00.000Z', 'eingetragen': schon.contains('00:11:32:aa:bb:cc')},
              {'mac': _mac, 'name': 'router', 'hersteller': null, 'zuletzt': '2026-12-26T09:14:00.000Z', 'eingetragen': true},
            ],
            'text': null,
          }
        );
      case 'PUT /api/isp/subscribers/me/1/mac':
        _mac = '${k['mac']}';
        return (status: 200, json: {'ok': true, 'mac': _mac});
      case 'POST /api/isp/subscribers/me/1/reservierungen':
        return _reservieren(k);
      case 'PUT /api/isp/subscribers/me/1/gastnetz':
        if (k['an'] is! bool) return (status: 400, json: {'error': 'an (true/false) fehlt'});
        _gastnetz = k['an'] as bool;
        return (status: 200, json: {'ok': true, 'gastnetz': _gastnetz});
      case 'GET /api/isp/portfreigaben/me':
        return (
          status: 200,
          json: {
            'portfreigaben': ohneWohnung ? [] : _pf,
            'anschluesse': ohneWohnung
                ? []
                : [
                    {
                      'id': 1, 'label': 'RW9-3.OG', 'haus': 9,
                      'geraete': [
                        for (final e in _reserviert.entries)
                          {'ip': '100.64.99.${e.key}', 'mac': e.value['mac'], 'bezeichnung': e.value['bezeichnung'], 'ipv6_vorschlaege': ['2a02:16a:1400:f209::${e.key}']},
                      ],
                    }
                  ],
            'usernetze': ohneWohnung
                ? []
                : [
                    {'id': 7, 'name': 'Werkstatt', 'haus': 9, 'subnet_v4': '192.168.99.48/28', 'gateway': '192.168.99.49', 'subnet_v6': null, 'ausgang': null, 'grund': 'Das Usernetz ist noch nicht eingerichtet'},
                  ],
            'max': 20,
            'haeuser': [9, 11, 13, 0],
          }
        );
      case 'POST /api/isp/portfreigaben/me':
        return _pfAnlegen(k);
      case 'GET /api/isp/ipv6-client/me':
        return (
          status: 200,
          json: {
            'antraege': ohneWohnung ? [] : _v6,
            'anschluesse': ohneWohnung
                ? []
                : [
                    {'id': 1, 'label': 'RW9-3.OG', 'haus': 9, 'geraete': _v6Geraete}
                  ],
          }
        );
      case 'POST /api/isp/ipv6-client/me':
        if (k['subscriber_id'] != 1) return (status: 403, json: {'error': 'Das ist nicht Ihr Anschluss'});
        final g = _v6Geraete.where((g) => g['mac'] == k['mac']).firstOrNull;
        if (g == null) {
          return (status: 400, json: {'error': 'Das Gerät hat keine Reservierung an diesem Anschluss — zuerst beim Anschluss Ihrer Wohnung eine Adresse für das Gerät reservieren'});
        }
        if (_v6.any((a) => a['geraet_mac'] == k['mac'] && (a['status'] == 'beantragt' || a['status'] == 'aktiv'))) {
          return (status: 409, json: {'error': 'Für dieses Gerät gibt es schon einen offenen oder aktiven Antrag'});
        }
        _v6.insert(0, {
          'id': _naechsterV6++, 'subscriber_id': 1, 'geraet_mac': g['mac'], 'geraet_bezeichnung': g['bezeichnung'], 'geraet_ip': g['ip'],
          'status': 'beantragt', 'praefix': null, 'wohnung_bezeichnung': 'RW9-3.OG', 'haus': 9, 'ablehnung_grund': null,
        });
        return (status: 200, json: _v6.first);
      case 'GET /api/isp/vlan-requests?nur=meine':
        return (status: 200, json: {'vlan_requests': ohneWohnung ? [] : _netze});
      case 'POST /api/isp/vlan-requests':
        if (k['wohnung_id'] != 3) return (status: 403, json: {'error': 'Diese Einheit gehört nicht zu Ihnen'});
        final f = _netzFehler(k, neu: true);
        if (f != null) return (status: 400, json: {'error': f});
        final vx = k['art'] == 'vxlan' ? this.vx.vxlans.where((v) => v['id'] == k['vxlan_id']).firstOrNull : null;
        if (k['art'] == 'vxlan') {
          if (vx == null) return (status: 400, json: {'error': 'VXLAN nicht gefunden'});
          if (k['schleife_bestaetigt'] != true) return (status: 400, json: {'error': 'Bitte den Schleifen-Hinweis bestätigen'});
          if ((vx['netze'] as List).any((n) => '${n['innen']}' == '${k['vxlan_innen']}')) return (status: 400, json: {'error': 'Innere VLAN-ID ${k['vxlan_innen']} ist im VXLAN schon vergeben'});
        } else if (k['vxlan_id'] != null || k['vxlan_innen'] != null) {
          return (status: 400, json: {'error': 'vxlan_id/vxlan_innen nur mit art=vxlan'});
        }
        if (k['vrf_id'] != null && this.vx.vrfName(k['vrf_id']) == null) return (status: 400, json: {'error': 'VRF nicht gefunden'});
        _netze.insert(0, {
          'id': _naechstesNetz++, 'status': 'pending', 'art': 'vlan', 'vlan_id': null, 'subnet_v4': null, 'is_owner': true, 'is_mitnutzer': false,
          'wlan_password': null, 'unifi_network_id': null, 'wohnung_bezeichnung': 'RW9-3.OG', 'mitnutzer_emails': <String>[],
          for (final n in _netzFelder) if (k.containsKey(n)) n: k[n],
          'wohnung_id': 3,
          if (vx != null) ...{'art': 'vxlan', 'kind': 'vlan', 'vxlan_id': vx['id'], 'vxlan_innen': k['vxlan_innen'], 'vxlan_name': vx['name'], 'vxlan_vni': vx['vni']},
          if (vx == null && k['vrf_id'] != null) ...{'vrf_id': k['vrf_id'], 'vrf_name': this.vx.vrfName(k['vrf_id'])},
        });
        return (status: 200, json: _netze.first);
      case 'GET /api/wifi':
        return (
          status: 200,
          json: {
            'ssid': 'Rosenweg',
            'wlans': ohneWohnung
                ? []
                : [
                    {'hausNr': 9, 'password': 'Beispiel-Haus9-Passwort', 'network': 'RW9-Clients', 'vlan': 99, 'rolle': 'bewohner'},
                  ],
            'guest': {'ssid': 'Rosenweg-Guest', 'password': null, 'security': 'open'},
            'allPpsks': null,
            'kann_alle_sehen': false,
          }
        );
      case 'GET /api/isp/stoerungen/meine':
        return (
          status: 200,
          json: {
            'haeuser': ohneWohnung ? [] : [9],
            'wartungen': [
              {
                'id': 5,
                'title': 'Switch-Tausch im Keller',
                'description': 'Das Internet fällt für etwa 10 Minuten aus.',
                'severity': 'warning',
                'status': 'planned',
                'start_at': '2026-12-02T20:00:00Z',
                'end_at': '2026-12-02T21:00:00Z',
                'betrifft': 'haus',
              },
            ],
          }
        );
      case 'GET /api/isp/maintenance/public':
        // fuer alle sichtbar, auch was ein anderes Haus betrifft (hier: erkanntes UniFi-Update in Haus 13)
        return (
          status: 200,
          json: {
            'maintenance': [
              {'id': 5, 'title': 'Switch-Tausch im Keller', 'description': 'Das Internet fällt für etwa 10 Minuten aus.', 'severity': 'warning', 'status': 'planned',
                'start_at': '2026-12-02T20:00:00Z', 'end_at': '2026-12-02T21:00:00Z', 'scope': {'houses': [9]}, 'auto_source': null},
              {'id': 6, 'title': 'Access Point Haus 13 wird aktualisiert', 'description': null, 'severity': 'info', 'status': 'active',
                'start_at': '2026-12-02T19:50:00Z', 'end_at': null, 'scope': {'houses': [13]}, 'auto_source': 'unifi_device_update'},
            ],
          }
        );
      case 'GET /api/isp/status-summary':
        return (status: 200, json: {'mail': true, 'web': true, 'internet': true});
      case 'GET /api/isp/vpn-accounts?nur=meine':
        return (status: 200, json: {'vpn_accounts': ohneWohnung ? [] : _vpn, 'is_admin': false, 'nur_meine': false});
      case 'GET /api/isp/vpn-accounts/options':
        return (
          status: 200,
          json: {
            'options': ohneWohnung
                ? []
                : [
                    {'kind': 'wohnung', 'vlan': 99, 'bezeichnung': 'RW9-3.OG', 'wohnung_id': 3}
                  ],
          }
        );
      case 'POST /api/isp/vpn-accounts':
        // wie die Haupt-API: ein gueltiger oeffentlicher Schluessel (nie ein privater) oder keiner (Schluessel vom Server)
        final pk = '${k['public_key'] ?? ''}';
        if (pk.isNotEmpty && !wgOeffentlichGueltig(pk)) return (status: 400, json: {'error': 'Der öffentliche Schlüssel ist kein WireGuard-Schlüssel.'});
        final id = _naechsteVpn++;
        if (pk.isEmpty) {
          _vpn.add({
            'id': id, 'bezeichnung': k['bezeichnung'], 'backend': 'wireguard', 'username': 'peer-$id', 'assigned_ip': '100.64.99.${200 + id}',
            'active': true, 'gesperrt': false, 'schluessel': 'server', 'public_key': 'SERVER-OEFFENTLICH-NUR-ATTRAPPE=', 'notizen': 'vlan=99 name=${k['name']}',
          });
          return (status: 200, json: {'id': id, 'vlan': 99, 'schluessel': 'server', 'config': vpnKonfigAttrappe(id)});
        }
        _vpn.add({
          'id': id,
          'bezeichnung': k['bezeichnung'],
          'assigned_ip': '100.64.99.${200 + id}',
          'active': true,
          'gesperrt': false,
          'schluessel': 'geraet',
          'backend': 'wireguard',
          'username': 'peer-$id',
          'public_key': pk,
          'notizen': 'vlan=99 name=${k['name']}',
        });
        return (
          status: 200,
          json: {
            'id': id,
            'vlan': 99,
            'schluessel': 'geraet',
            'config_vorlage': '[Interface]\nPrivateKey = %PRIVATKEY%\nAddress = 100.64.99.${200 + id}/32\nDNS = 100.64.99.1\n\n'
                '[Peer]\nPublicKey = SERVERSCHLUESSEL-NUR-ATTRAPPE=\nAllowedIPs = 0.0.0.0/0\nEndpoint = vpn.example.org:51820\nPersistentKeepalive = 25\n',
            'platzhalter': '%PRIVATKEY%',
          }
        );
      case 'GET /api/isp/mailbox-requests?nur=meine':
        return (status: 200, json: {'requests': ohneWohnung ? [] : _mail, 'is_admin': false, 'nur_meine': false});
      case 'GET /api/isp/mailbox-eligible-relays':
        return (
          status: 200,
          json: {
            'relays': [
              {'id': 1, 'domain': 'beispiel.example'},
              {'id': 2, 'domain': 'haus9.example'},
            ]
          }
        );
      case 'POST /api/isp/mailbox-requests':
        final lokal = '${k['local_part']}';
        if (_mail.any((m) => m['local_part'] == lokal)) return (status: 409, json: {'error': 'Diese Mailbox existiert bereits oder ist beantragt'});
        final id = _naechsteMail++;
        final domain = k['relay_id'] == 2 ? 'haus9.example' : 'beispiel.example';
        // wie der Server: Funktionsadressen und alles ausser dem Standard (1024 MB, ohne Notiz) prueft zuerst die Technik
        final standard = (k['quota_mb'] ?? 1024) == 1024 && '${k['notizen'] ?? ''}'.trim().isEmpty;
        if (!standard || const {'info', 'technik', 'verwaltung', 'postmaster'}.contains(lokal)) {
          _mail.add({'id': id, 'local_part': lokal, 'domain': domain, 'status': 'pending', 'full_name': k['full_name'], 'quota_mb': k['quota_mb'] ?? 1024});
          return (status: 200, json: {'id': id, 'status': 'pending', 'local_part': lokal});
        }
        _mail.add({'id': id, 'local_part': lokal, 'domain': domain, 'status': 'approved', 'has_initial_password': true, 'initial_password': 'Beispiel-Neu-5678'});
        return (status: 200, json: {'id': id, 'status': 'approved', 'auto_approved': true, 'initial_password': 'Beispiel-Neu-5678', 'username': '$lokal@$domain', 'local_part': lokal});
    }
    final res = RegExp(r'^DELETE /api/isp/subscribers/me/1/reservierungen/(\d+)$').firstMatch('$methode $pfad');
    if (res != null) {
      final n = _reserviert.entries.where((e) => '${e.value['id']}' == res.group(1)).firstOrNull?.key;
      if (n == null) return (status: 404, json: {'error': 'Reservierung nicht gefunden'});
      _reserviert.remove(n);
      return (status: 200, json: {'ok': true});
    }
    final pf = RegExp(r'^DELETE /api/isp/portfreigaben/me/(\d+)$').firstMatch('$methode $pfad');
    if (pf != null) {
      final vorher = _pf.length;
      _pf.removeWhere((f) => '${f['id']}' == pf.group(1));
      return _pf.length == vorher ? (status: 404, json: {'error': 'Portweiterleitung nicht gefunden'}) : (status: 200, json: {'ok': true});
    }
    final v6 = RegExp(r'^DELETE /api/isp/ipv6-client/me/(\d+)$').firstMatch('$methode $pfad');
    if (v6 != null) {
      final z = _v6.where((a) => '${a['id']}' == v6.group(1)).firstOrNull;
      if (z == null) return (status: 404, json: {'error': 'Antrag nicht gefunden'});
      if (z['status'] == 'aktiv') return (status: 409, json: {'error': 'Aktives Präfix — zum Zurückgeben bitte der Technik melden'});
      _v6.remove(z);
      return (status: 200, json: {'ok': true});
    }
    final nz = RegExp(r'^(PUT|DELETE) /api/isp/vlan-requests/(\d+)(/[a-z-]+)?$').firstMatch('$methode $pfad');
    if (nz != null) return _netzAnfrage(methode, int.parse(nz.group(2)!), nz.group(3), k);
    final m = RegExp(r'^(PUT|DELETE|POST) /api/isp/(vpn-accounts|mailbox-requests)/(\d+)(/[a-z-]+)?$').firstMatch('$methode $pfad');
    if (m != null) {
      final id = int.parse(m.group(3)!);
      if (m.group(2) == 'mailbox-requests' && methode == 'DELETE' && m.group(4) == null) {
        // Wie der Server: der Besitzer nimmt nur offene Antraege zurueck.
        final x = _mail.where((x) => x['id'] == id).firstOrNull;
        if (x == null) return (status: 404, json: {'error': 'Nicht gefunden'});
        if (x['status'] != 'pending') return (status: 403, json: {'error': 'Nur Admin (alle) bzw. Owner (nur pending)'});
        _mail.remove(x);
        return (status: 200, json: {'ok': true});
      }
      if (m.group(2) == 'vpn-accounts') {
        if (methode == 'DELETE') {
          _vpn.removeWhere((v) => v['id'] == id);
          return (status: 200, json: {'ok': true});
        }
        if (methode == 'PUT') {
          _vpn.firstWhere((v) => v['id'] == id)['bezeichnung'] = k['bezeichnung'];
          return (status: 200, json: {'ok': true});
        }
      } else if (m.group(4) == '/reset-password') {
        _mail.firstWhere((x) => x['id'] == id)['initial_password'] = 'Beispiel-Zurueck-9012';
        return (status: 200, json: {'ok': true, 'new_password': 'Beispiel-Zurueck-9012'});
      } else if (m.group(4) == '/clear-password') {
        final x = _mail.firstWhere((x) => x['id'] == id);
        x['initial_password'] = null;
        x['has_initial_password'] = false;
        return (status: 200, json: {'ok': true});
      }
    }
    return (status: 404, json: {'error': 'Nicht gefunden: $methode $pfad'});
  }
}

/// Konfiguration eines Kontos mit Schluessel auf dem Server (erfunden, kein echter Schluessel).
String vpnKonfigAttrappe(int id) => '[Interface]\nPrivateKey = SERVER-PRIVAT-NUR-ATTRAPPE-$id=\nAddress = 100.64.99.${200 + id}/32\nDNS = 100.64.99.1\n\n'
    '[Peer]\nPublicKey = SERVERSCHLUESSEL-NUR-ATTRAPPE=\nAllowedIPs = 0.0.0.0/0\nEndpoint = vpn.example.org:51820\nPersistentKeepalive = 25\n';

/// Speedtest-Server aus der Attrappe: antwortet sofort mit Nutzlast, ohne Netz.
http.Client speedtestAttrappe() => MockClient.streaming((r, body) async {
      if (r.url.path.endsWith('garbage.php')) {
        return http.StreamedResponse(Stream.value(List.filled(1024 * 1024, 0)), 200);
      }
      await body.drain<void>();
      return http.StreamedResponse(const Stream.empty(), 200);
    });

/// Messung ins Internet mit erfundenen Zahlen, ohne Netz.
class MesserAttrappe implements InternetMesser {
  MesserAttrappe({this.schritt = const Duration(milliseconds: 500), this.vonDiesemGeraet = !kIsWeb});
  final Duration schritt;
  @override
  final bool vonDiesemGeraet;
  bool _aus = false;

  static const _werte = [(8.1, 912.0, 884.0), (15.4, 897.0, 861.0), (19.8, 874.0, 842.0), (0.0, 0.0, 0.0), (92.6, 512.0, 388.0)];

  @override
  Stream<InternetStand> messen(MessArt art) async* {
    _aus = false;
    const laeuft = Richtung(RichtungStand.laeuft), besetzt = Richtung(RichtungStand.besetzt), weg = Richtung(RichtungStand.abgebrochen);
    final orte = [for (final o in messOrte) OrtStand(o.name)];
    for (var i = 0; i < orte.length; i++) {
      final (ping, runter, rauf) = _werte[i];
      final name = orte[i].name;
      for (final o in [
        OrtStand(name, download: laeuft),
        if (ping == 0)
          OrtStand(name, download: besetzt, upload: besetzt)
        else ...[
          OrtStand(name, pingMs: ping, download: Richtung.gemessen(runter, 6), upload: laeuft),
          OrtStand(name, pingMs: ping, download: Richtung.gemessen(runter, 6), upload: Richtung.gemessen(rauf, i == 4 ? 4 : 6)),
        ],
      ]) {
        orte[i] = _aus ? OrtStand(name, download: weg, upload: weg) : o;
        yield InternetStand(orte: [...orte], laeuft: true);
        if (!_aus) await Future<void>.delayed(schritt);
      }
    }
    yield InternetStand(orte: orte, laeuft: false, beendet: DateTime.now());
  }

  @override
  Future<void> abbrechen() async => _aus = true;
}

/// Dienste fuer RW_ATTRAPPE und die Vorfuehrung: Schluessel nur im Speicher (im Browser gar nicht), Messung gegen die Attrappe, Links nur melden.
Dienste attrappeDienste() => Dienste(
      // Im Browser wie die echte Web-Version: der Schluessel wird nicht behalten, auch nicht im Speicher
      vpn: kIsWeb ? EinmalVpnSpeicher() : SpeicherVpnSpeicher(),
      speedtest: Speedtest(client: speedtestAttrappe(), dauer: const Duration(milliseconds: 900), verbindung: () async => 'WLAN'),
      internetMesser: (_) => MesserAttrappe(),
      verbindung: () async => 'WLAN',
      oeffnen: (u) async {
        Protokoll.schreiben('Attrappe öffnet', u.toString().split('?').first);
        return true;
      },
    );
