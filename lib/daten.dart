// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'daten_dose.dart';
import 'texte.dart';

/// Datenklassen der Haupt-API (lesen tolerant: fehlende Felder werden leer).
String? _text(Object? v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

int? _zahl(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

/// Hinweis zu den IPv6-Zeilen (gleicher Text wie im Web, isp-mein-zugang.html).
const v6Hinweis = 'IPv6 richtet sich von selbst ein (SLAAC): Adresse, Gateway und DNS kommen automatisch. '
    'Eintragen müssen Sie die IPv6-Werte nur, wenn Ihr Gerät das nicht kann. Als Gateway geht jede der beiden Adressen.';

/// IPv6-Angaben eines Netzes als Zeilen (Name, Wert) fuers Einrichten von Hand: Netz, Praefixlaenge,
/// Gateway (global und Link-Local), DNS. Der Server liefert sie in `statisch.ipv6`,
/// `adressblock.angaben.ipv6` und `einrichtung.wan`. Leer, wenn er nichts kennt (kein IPv6 im Netz
/// oder die Werte sind gerade nicht bekannt) – dann zeigt die App nichts statt etwas Geratenem.
List<(String, String)> v6Zeilen(Object? v6) {
  if (v6 is! Map || _text(v6['gateway']) == null) return const [];
  final dns = [for (final d in (v6['dns'] as List? ?? const [])) '$d'].join(', ');
  return [
    if (_text(v6['praefix']) != null) ('IPv6-Netz', _text(v6['praefix'])!),
    if (_zahl(v6['praefixlaenge']) != null) ('IPv6-Präfixlänge', '/${_zahl(v6['praefixlaenge'])}'),
    ('IPv6-Gateway', _text(v6['gateway'])!),
    if (_text(v6['gateway_link_local']) != null) ('IPv6-Gateway (Link-Local)', _text(v6['gateway_link_local'])!),
    if (dns.isNotEmpty) ('IPv6-DNS', dns),
  ];
}
DateTime? _zeit(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

/// Ein Anschluss der Person (GET /api/isp/subscribers/me).
class Anschluss {
  const Anschluss({
    required this.id,
    required this.name,
    this.status,
    this.vlan,
    this.typ,
    this.schalter,
    this.port,
    this.downMbps,
    this.upMbps,
    this.reserviertIp,
    this.mac,
    this.netz,
    this.zustand = '',
    this.grund,
    this.statisch,
    this.gastnetz = false,
    this.adressblock,
    this.adressblockHinweis,
    this.stweg,
  });

  final int id;
  final String name;

  /// Stockwerkeigentum der Wohnung (wie im Web neben der Bezeichnung).
  final String? stweg;
  final String? status;
  final int? vlan;
  final String? typ;
  final String? schalter;
  final String? port;
  final int? downMbps;
  final int? upMbps;
  final String? reserviertIp;
  final String? mac;
  final String? netz;

  /// 'aktiv' | 'provisioniert' | 'fehler' (wie im NOC)
  final String zustand;
  final String? grund;
  final Map<String, dynamic>? statisch;

  /// Gastnetz Rosenweg an der Dose zugeschaltet (getaggt, VLAN 8).
  final bool gastnetz;

  /// Adressblock der Einheit im Hausnetz; null, solange keiner zugeteilt ist
  /// (dann steht der Grund in [adressblockHinweis]).
  final Adressblock? adressblock;
  final String? adressblockHinweis;

  /// Gastnetz und Freigaben an der Dose brauchen einen Switch-Port (Regel des Servers).
  bool get hatPort => schalter != null && port != null;

  factory Anschluss.aus(Map<String, dynamic> j) => Anschluss(
        id: _zahl(j['id']) ?? 0,
        name: _text(j['label']) ?? 'Anschluss',
        status: _text(j['status']),
        vlan: _zahl(j['vlan']),
        typ: _text(j['typ']),
        schalter: _text(j['switch']),
        port: _text(j['port']),
        downMbps: _zahl(j['down_mbps']),
        upMbps: _zahl(j['up_mbps']),
        reserviertIp: _text(j['reserviert_ip']),
        mac: _text(j['mac']),
        netz: _text(j['netz_name']),
        zustand: _text(j['zustand']) ?? '',
        grund: mehrzahl(_text(j['grund'])),
        statisch: j['statisch'] is Map<String, dynamic> ? j['statisch'] as Map<String, dynamic> : null,
        gastnetz: j['gastnetz'] == true,
        adressblock: j['adressblock'] is Map<String, dynamic> ? Adressblock.aus(j['adressblock'] as Map<String, dynamic>) : null,
        adressblockHinweis: _text(j['adressblock_hinweis']),
        stweg: _text(j['stweg']),
      );

  String get zustandText => switch (zustand) {
        'aktiv' => Stand.laeuft,
        'provisioniert' => 'Eingerichtet, noch kein Gerät gesehen',
        'fehler' => 'Fehler',
        _ => 'Unbekannt',
      };

  String? get bandbreite => downMbps == null ? null : '$downMbps/${upMbps ?? downMbps} Mbit/s';
}

/// Name oder Hersteller eines fremden Geräts für die Anzeige: Der Text kommt aus dem Netz (das Gerät
/// nennt ihn selbst) und wird nur als Text gezeigt. Steuer-, unsichtbare und Richtungszeichen
/// (U+202E dreht die Schrift um und täuscht einen anderen Namen vor) fallen weg; leer → null.
String? anzeigeName(Object? wert, {int laenge = 60}) {
  if (wert == null) return null;
  final s = '$wert'
      .replaceAll(RegExp(r'[\u0000-\u001f\u007f-\u009f]'), ' ')
      .replaceAll(RegExp(r'[\u00ad\u061c\u115f\u1160\u180b-\u180f\u200b-\u200f\u2028-\u202e\u2060-\u206f\u3164\ufe00-\ufe0f\ufeff\uffa0]'), '')
      // Tag-Zeichen (U+E0000–E007F) und weitere Variantenwähler (U+E0100–E01EF)
      .replaceAll(RegExp(r'[\u{E0000}-\u{E007F}\u{E0100}-\u{E01EF}]', unicode: true), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (s.isEmpty) return null;
  return s.length > laenge ? s.substring(0, laenge) : s;
}

/// Ein Gerät, das gerade am Kabel an der eigenen Dose hängt (GET …/subscribers/me/:id/gesehen).
class GesehenesGeraet {
  const GesehenesGeraet({required this.mac, this.name, this.hersteller, this.zuletzt, this.eingetragen = false});
  final String mac;
  final String? name;
  final String? hersteller;
  final DateTime? zuletzt;

  /// Schon an diesem Anschluss eingetragen.
  final bool eingetragen;

  /// Was in der Liste steht: der Name aus dem Netz, sonst der Hersteller, sonst «Gerät».
  String get titel => name ?? (hersteller == null ? 'Gerät' : 'Gerät von $hersteller');

  /// Vorschlag für die Bezeichnung beim Eintragen: der Name ohne die Zeichen, die der Server dort
  /// ablehnt (< und >); die Person kann ihn ändern.
  String? get vorschlag {
    final v = name?.replaceAll(RegExp('[<>]'), '').trim();
    return v == null || v.isEmpty ? null : v;
  }
}

/// Antwort der Abfrage «gesehen». [geraete] null: keine Auskunft (Anlage nicht erreichbar oder der
/// Server kennt die Abfrage noch nicht) – dann bleibt die MAC von Hand.
class GesehenDaten {
  const GesehenDaten({this.geraete, this.text});
  final List<GesehenesGeraet>? geraete;
  final String? text;

  factory GesehenDaten.aus(Map<String, dynamic> j) {
    final l = j['geraete'];
    if (l is! List) return GesehenDaten(text: _text(j['text']));
    final mac = RegExp(r'^[0-9a-f]{2}(:[0-9a-f]{2}){5}$');
    return GesehenDaten(
      text: _text(j['text']),
      geraete: [
        for (final g in l)
          if (g is Map<String, dynamic> && mac.hasMatch('${g['mac'] ?? ''}'.toLowerCase()))
            GesehenesGeraet(
              mac: '${g['mac']}'.toLowerCase(),
              name: anzeigeName(g['name']),
              hersteller: anzeigeName(g['hersteller'], laenge: 40),
              zuletzt: DateTime.tryParse('${g['zuletzt'] ?? ''}')?.toLocal(),
              eingetragen: g['eingetragen'] == true,
            ),
      ],
    );
  }
}

/// Der Adressblock einer Einheit im Hausnetz (Feld `adressblock` von GET /api/isp/subscribers/me):
/// zehn Adressen, die erste gibt die Technik vor, die anderen kann man fuer Geraete reservieren.
class Adressblock {
  const Adressblock({this.einheitNr, this.vlan, this.netz, this.angaben, this.adressen = const []});
  final int? einheitNr;
  final int? vlan;
  final String? netz;

  /// Maske, Gateway, DNS des Hausnetzes (fuer das Einrichten von Hand).
  final Map<String, dynamic>? angaben;
  final List<BlockAdresse> adressen;

  factory Adressblock.aus(Map<String, dynamic> j) => Adressblock(
        einheitNr: _zahl(j['einheit_nr']),
        vlan: _zahl(j['vlan']),
        netz: _text(j['netz']),
        angaben: j['angaben'] is Map<String, dynamic> ? j['angaben'] as Map<String, dynamic> : null,
        adressen: [for (final a in (j['adressen'] as List? ?? const [])) if (a is Map<String, dynamic> && _text(a['ip']) != null) BlockAdresse.aus(a)],
      );

  /// "100.64.99.30 – 100.64.99.39"
  String get bereich => adressen.isEmpty ? '' : '${adressen.first.ip} – ${adressen.last.ip}';

  /// Frei fuer eine neue Reservierung (nicht von der Technik, nicht belegt).
  List<BlockAdresse> get freie => [for (final a in adressen) if (a.frei) a];

  /// MACs, die im Block schon eine Reservierung haben (der Server erlaubt eine je MAC).
  Set<String> get reservierteMacs => {for (final a in adressen) if (a.reserviert && a.mac != null) a.mac!};

  /// Das Geraet, das diese Adresse gerade ohne Reservierung benutzt, darf sie festhalten
  /// (jede andere MAC lehnt der Server ab). Liefert seine MAC oder null.
  String? festhaltbar(BlockAdresse a) {
    final m = a.mac;
    if (a.technik || a.quelle != 'client' || a.reserviert || m == null) return null;
    if (!RegExp(r'^[0-9a-f]{2}(:[0-9a-f]{2}){5}$').hasMatch(m) || reservierteMacs.contains(m)) return null;
    return m;
  }
}

class BlockAdresse {
  const BlockAdresse({
    required this.ip,
    this.zweck,
    this.technik = false,
    this.belegt = false,
    this.quelle,
    this.mac,
    this.name,
    this.reserviert = false,
    this.eigeneReservierung,
  });
  final String ip;

  /// Wofuer die Technik die Adresse vorgibt (nur bei [technik]).
  final String? zweck;
  final bool technik;
  final bool belegt;

  /// 'client' (ein Geraet laeuft damit) | 'reservierung' | 'technik' | null
  final String? quelle;
  final String? mac;
  final String? name;
  final bool reserviert;

  /// Nummer der eigenen Reservierung: nur diese kann man loesen.
  final int? eigeneReservierung;

  bool get frei => !technik && !belegt;

  factory BlockAdresse.aus(Map<String, dynamic> j) => BlockAdresse(
        ip: _text(j['ip'])!,
        zweck: _text(j['zweck']),
        technik: j['technik'] == true,
        belegt: j['belegt'] == true,
        quelle: _text(j['quelle']),
        mac: _text(j['mac'])?.toLowerCase(),
        name: _text(j['name']),
        reserviert: j['reserviert'] == true,
        eigeneReservierung: _zahl(j['eigene_reservierung_id']),
      );

  /// "reserviert" (Technik), "belegt", "belegt (reserviert)", "frei". Laeuft ein reserviertes
  /// Geraet gerade, meldet der Server `quelle: client` und `reserviert: true`: auch das ist
  /// "belegt (reserviert)" (Geraetetest 23.12.: sonst steht "belegt" neben "Lösen").
  String get statusText =>
      technik ? 'reserviert' : (belegt ? (reserviert || quelle == 'reservierung' ? 'belegt (reserviert)' : 'belegt') : 'frei');
}

/// Eine Portweiterleitung der Person (GET /api/isp/portfreigaben/me, Feld `portfreigaben`).
class Portfreigabe {
  const Portfreigabe({
    required this.id,
    required this.bezeichnung,
    required this.status,
    this.usernetz = false,
    this.zielName,
    this.zielIp = '',
    this.zielIp6,
    this.zielPort,
    this.protokoll = 'tcp',
    this.internet = false,
    this.quellText,
    this.oeffentlicherPort,
    this.erreichbar = const [],
    this.ablehnungGrund,
    this.fehler,
    this.hinweis,
  });
  final int id;
  final String bezeichnung;

  /// 'beantragt' | 'aktiv' | 'abgelehnt' | 'fehler'
  final String status;

  /// Ziel in einem eigenen Netz (sonst: Geraet mit reservierter Adresse am Anschluss).
  final bool usernetz;
  final String? zielName;
  final String zielIp;
  final String? zielIp6;
  final int? zielPort;
  final String protokoll;

  /// Umfang «internet»: auch aus dem Internet; sonst nur im Rosenweg-Netz.
  final bool internet;
  final String? quellText;
  final int? oeffentlicherPort;

  /// Unter welchen Adressen sie erreichbar ist (oder nach der Bewilligung sein wird).
  final List<({bool internet, String adresse})> erreichbar;
  final String? ablehnungGrund;
  final String? fehler;
  final String? hinweis;

  factory Portfreigabe.aus(Map<String, dynamic> j) => Portfreigabe(
        id: _zahl(j['id']) ?? 0,
        bezeichnung: _text(j['bezeichnung']) ?? 'Portweiterleitung',
        status: _text(j['status']) ?? 'fehler',
        usernetz: j['art'] == 'usernetz',
        zielName: j['art'] == 'usernetz' ? _text(j['usernetz_name']) : _text(j['wohnung_bezeichnung']),
        zielIp: _text(j['ziel_ip']) ?? '',
        zielIp6: _text(j['ziel_ip6']),
        zielPort: _zahl(j['ziel_port']),
        protokoll: _text(j['protokoll']) ?? 'tcp',
        internet: j['umfang'] == 'internet',
        quellText: _text(j['quell_text']),
        oeffentlicherPort: _zahl(j['oeffentlicher_port']),
        erreichbar: [
          for (final e in (j['erreichbar'] as List? ?? const []))
            if (e is Map && _text(e['adresse']) != null) (internet: e['wo'] != 'GBT', adresse: _text(e['adresse'])!),
        ],
        ablehnungGrund: _text(j['ablehnung_grund']),
        fehler: _text(j['fehler']),
        hinweis: _text(j['hinweis']),
      );

  String get statusText => switch (status) {
        'beantragt' => Stand.wartet,
        'aktiv' => Stand.laeuft,
        'abgelehnt' => Stand.abgelehnt,
        _ => 'Fehler',
      };

  String get protokollText => protokoll == 'beide' ? 'TCP+UDP' : protokoll.toUpperCase();
  String get umfangText => internet ? 'aus dem Internet' : Wort.nurNachbarn;
}

/// Ein Geraet mit reservierter Adresse: moegliches Ziel einer Portweiterleitung.
class PfGeraet {
  const PfGeraet({required this.anschluss, required this.ip, this.bezeichnung, this.wohnung, this.ipv6Vorschlaege = const [], this.allgemein = false});
  final int anschluss;

  /// Das Geraet haengt an einem allgemeinen Anschluss: Weiterleitungen dorthin gibt es
  /// nur im Rosenweg-Netz, nie aus dem Internet (Entscheid Stefan 23.12.2026; der Server lehnt es ab).
  final bool allgemein;
  final String ip;
  final String? bezeichnung;
  final String? wohnung;
  final List<String> ipv6Vorschlaege;
}

/// Ein eigenes Netz (Netzwerk-Antrag mit eigenem IP-Netz) als Ziel; [grund] sagt, warum es (noch) nicht geht.
class PfUsernetz {
  const PfUsernetz({required this.id, required this.name, this.subnetV4, this.subnetV6, this.ausgang, this.grund});
  final int id;
  final String name;
  final String? subnetV4;
  final String? subnetV6;
  final String? ausgang;
  final String? grund;
}

class PortDaten {
  const PortDaten({this.freigaben = const [], this.geraete = const [], this.usernetze = const [], this.max = 20, this.haeuser = const []});
  final List<Portfreigabe> freigaben;
  final List<PfGeraet> geraete;
  final List<PfUsernetz> usernetze;
  final int max;

  /// Haeuser des Rosenweg-Netzes, aus denen zugegriffen werden darf; 0 = Kooperation (RK).
  final List<int> haeuser;

  /// Gibt es ueberhaupt etwas, wofuer man beantragen kann?
  bool get hatZiele => geraete.isNotEmpty || usernetze.any((u) => u.grund == null);

  factory PortDaten.aus(Map<String, dynamic> j) => PortDaten(
        freigaben: [for (final f in (j['portfreigaben'] as List? ?? const [])) if (f is Map<String, dynamic>) Portfreigabe.aus(f)],
        geraete: [
          for (final a in (j['anschluesse'] as List? ?? const []))
            if (a is Map<String, dynamic> && _zahl(a['id']) != null)
              for (final g in (a['geraete'] as List? ?? const []))
                if (g is Map<String, dynamic> && _text(g['ip']) != null)
                  PfGeraet(
                    anschluss: _zahl(a['id'])!,
                    ip: _text(g['ip'])!,
                    bezeichnung: _text(g['bezeichnung']),
                    wohnung: _text(a['label']),
                    ipv6Vorschlaege: [for (final v in (g['ipv6_vorschlaege'] as List? ?? const [])) '$v'],
                    allgemein: g['allgemein'] == true,
                  ),
        ],
        usernetze: [
          for (final u in (j['usernetze'] as List? ?? const []))
            if (u is Map<String, dynamic> && _zahl(u['id']) != null)
              PfUsernetz(
                id: _zahl(u['id'])!,
                name: _text(u['name']) ?? 'Netz #${u['id']}',
                subnetV4: _text(u['subnet_v4']),
                subnetV6: _text(u['subnet_v6']),
                ausgang: _text(u['ausgang']),
                grund: _text(u['grund']),
              ),
        ],
        max: _zahl(j['max']) ?? 20,
        haeuser: [for (final h in (j['haeuser'] as List? ?? const [])) if (_zahl(h) != null) _zahl(h)!],
      );
}

/// Ein Netzwerk-Antrag bzw. das eigene Netz daraus (GET /api/isp/vlan-requests?nur=meine).
/// Nicht zu verwechseln mit dem Anschluss (Dose der Wohnung).
class NetzAntrag {
  const NetzAntrag({
    required this.id,
    required this.status,
    this.name,
    this.zweck = '',
    this.subnet = false,
    this.vxlan = false,
    this.vlan,
    this.subnetV4,
    this.eigentuemer = false,
    this.mitnutzer = false,
    this.mitnutzerEmails = const [],
    this.mitWlan = false,
    this.wlanPasswort,
    this.wlanAenderbar = false,
    this.einstellungen,
    this.ablehnungGrund,
    this.vrfName,
    this.vxlanText,
    this.wohnung,
    this.groesse,
    this.geraete,
    this.internet = true,
    this.wohnungId,
    this.vrfId,
    this.routerNeu = true,
  });
  final int id;

  /// 'pending' | 'approved' | 'deployed' | 'rejected'
  final String status;
  final String? name;
  final String zweck;

  /// true: Netz mit Router und DHCP von Rosenweg; false: nur das VLAN.
  final bool subnet;
  final bool vxlan;
  final int? vlan;
  final String? subnetV4;

  /// Antragsteller (darf aendern und loeschen) bzw. Mitnutzer (darf sich austragen).
  final bool eigentuemer;
  final bool mitnutzer;
  final List<String> mitnutzerEmails;
  final bool mitWlan;
  final String? wlanPasswort;

  /// Das Netz ist in UniFi angelegt: erst dann laesst sich das WLAN-Passwort setzen.
  final bool wlanAenderbar;
  final Map<String, dynamic>? einstellungen;
  final String? ablehnungGrund;
  final String? vrfName;
  final String? vxlanText;
  final String? wohnung;
  final String? groesse;
  final int? geraete;
  final bool internet;
  final int? wohnungId;
  final int? vrfId;

  /// false: das Haus laeuft noch auf dem alten Usernetz-Router; die VRF-Wahl wirkt erst nach der Umstellung.
  final bool routerNeu;

  factory NetzAntrag.aus(Map<String, dynamic> j) {
    final vx = j['art'] == 'vxlan';
    return NetzAntrag(
      id: _zahl(j['id']) ?? 0,
      status: _text(j['status']) ?? 'pending',
      name: _text(j['gewuenschter_name']),
      zweck: _text(j['zweck']) ?? '',
      subnet: j['kind'] == 'subnet',
      vxlan: vx,
      vlan: _zahl(j['vlan_id']),
      subnetV4: _text(j['subnet_v4']),
      eigentuemer: j['is_owner'] == true,
      mitnutzer: j['is_mitnutzer'] == true,
      mitnutzerEmails: [for (final e in (j['mitnutzer_emails'] as List? ?? const [])) '$e'],
      mitWlan: j['with_wlan'] == true,
      wlanPasswort: _text(j['wlan_password']),
      wlanAenderbar: _text(j['unifi_network_id']) != null,
      einstellungen: j['einstellungen'] is Map<String, dynamic> ? j['einstellungen'] as Map<String, dynamic> : null,
      ablehnungGrund: _text(j['ablehnung_grund']),
      vrfName: _text(j['vrf_name']),
      vxlanText: !vx
          ? null
          : '${_text(j['vxlan_name']) ?? 'VXLAN'}${j['vxlan_vni'] != null ? ' (VNI ${j['vxlan_vni']})' : ''}, innen '
              '${j['vxlan_innen'] == 'untagged' ? 'ungetaggt' : 'Tag ${j['vxlan_innen']}'}',
      wohnung: _text(j['wohnung_bezeichnung']),
      groesse: _text(j['gewuenschte_groesse']),
      geraete: _zahl(j['geraete_anzahl']),
      internet: j['internet_zugriff'] != false,
      wohnungId: _zahl(j['wohnung_id']),
      vrfId: _zahl(j['vrf_id']),
      routerNeu: j['router_art'] == 'routeros',
    );
  }

  String get titel => name ?? 'Netz ohne Namen';
  bool get laeuft => status == 'approved' || status == 'deployed';

  String get statusText => switch (status) {
        'pending' => Stand.wartet,
        'approved' => Stand.bewilligt,
        'deployed' => Stand.laeuft,
        'rejected' => Stand.abgelehnt,
        _ => status,
      };

  String get artText => vxlan ? 'Verbundenes Netz (VXLAN)' : (subnet ? 'Fertiges Netz' : 'Nur VLAN');

  /// Wie der Server: das WLAN des Netzes gibt es fuer Antragsteller und Mitnutzer, sobald es genehmigt ist.
  /// Wie im Web: das VRF waehlt der Antragsteller fuer geroutete Netze (nicht VXLAN), auch nach der Genehmigung.
  bool get vrfZeigen => subnet && !vxlan && status != 'rejected';
  bool get vrfWaehlbar => vrfZeigen && eigentuemer && wohnungId != null;

  bool get wlanSichtbar => mitWlan && (eigentuemer || mitnutzer) && laeuft;
}

/// Der Server schreibt "4 Gerät(e) im VLAN": hier mit richtiger Ein- und Mehrzahl.
String? mehrzahl(String? text) =>
    text?.replaceAllMapped(RegExp(r'(\d+) Gerät\(e\)'), (m) => m[1] == '1' ? '1 Gerät' : '${m[1]} Geräte');

/// Dieselbe Regel wie der Server (VLAN_NAME_RE): leer erlaubt, sonst 1–32 Zeichen ohne Umlaute.
String? netzNameFehler(String name) =>
    name.isEmpty || RegExp(r'^[A-Za-z0-9 ._-]{1,32}$').hasMatch(name) ? null : 'Höchstens 32 Zeichen: Buchstaben ohne Umlaute, Ziffern, Leerzeichen und . _ -';

/// Dieselbe Regel wie der Server (lib/wlan-ppsk.js passwortFehler).
String? wlanPasswortFehler(String pw) {
  if (pw.length < 8 || pw.length > 63) return 'Das Passwort braucht 8 bis 63 Zeichen.';
  if (!RegExp(r'^[\x20-\x7e]+$').hasMatch(pw)) return 'Nur druckbare Zeichen ohne Umlaute.';
  if (pw != pw.trim()) return 'Kein Leerzeichen am Anfang oder Ende.';
  return null;
}

/// E-Mail-Adressen aus einem Feld (Komma, Strichpunkt, Leerzeichen, Zeile); wie der Server
/// klein geschrieben, ohne Doppel. [ungueltig] sammelt, was keine Adresse ist.
List<String> mitnutzerAusText(String text, {List<String>? ungueltig}) {
  final aus = <String>{};
  for (final roh in text.split(RegExp(r'[,;\s]+'))) {
    final e = roh.trim().toLowerCase();
    if (e.isEmpty) continue;
    if (RegExp(r'^[^\s@]+@[^\s@.]+(?:\.[^\s@.]+)+$').hasMatch(e)) {
      aus.add(e);
    } else {
      ungueltig?.add(e);
    }
  }
  return aus.toList();
}

/// Antrag auf ein IPv6-Praefix (/60) fuer einen eigenen Router hinter dem Anschluss.
class V6Antrag {
  const V6Antrag({
    required this.id,
    required this.anschluss,
    required this.mac,
    required this.status,
    this.bezeichnung,
    this.ip,
    this.wohnung,
    this.ablehnungGrund,
    this.praefix,
    this.praefixe64 = const [],
    this.hinweise = const [],
    this.wan,
  });
  final int id;
  final int anschluss;
  final String mac;

  /// 'beantragt' | 'aktiv' | 'abgelehnt' | 'entzogen'
  final String status;
  final String? bezeichnung;
  final String? ip;
  final String? wohnung;
  final String? ablehnungGrund;

  /// Nur bei aktiven: das /60, die 16 Netze daraus und was im Router einzutragen ist.
  final String? praefix;
  final List<String> praefixe64;
  final List<String> hinweise;

  /// WAN des Routers im Hausnetz: `adresse` (an sie ist das /60 geroutet) und die IPv6-Angaben
  /// des Hausnetzes (siehe [v6Zeilen]). null, wenn der Server nichts liefert.
  final Map<String, dynamic>? wan;

  /// Zeilen fuer den Kasten «WAN deines Routers».
  List<(String, String)> get wanZeilen => [
        if (_text(wan?['adresse']) != null) ('Adresse des Routers', _text(wan!['adresse'])!),
        ...v6Zeilen(wan),
      ];

  factory V6Antrag.aus(Map<String, dynamic> j) {
    final e = j['einrichtung'] is Map<String, dynamic> ? j['einrichtung'] as Map<String, dynamic> : const <String, dynamic>{};
    return V6Antrag(
      id: _zahl(j['id']) ?? 0,
      anschluss: _zahl(j['subscriber_id']) ?? 0,
      mac: (_text(j['geraet_mac']) ?? '').toLowerCase(),
      status: _text(j['status']) ?? 'beantragt',
      bezeichnung: _text(j['geraet_bezeichnung']),
      ip: _text(j['geraet_ip']),
      wohnung: _text(j['wohnung_bezeichnung']),
      ablehnungGrund: _text(j['ablehnung_grund']),
      praefix: _text(e['praefix']) ?? _text(j['praefix']),
      praefixe64: [for (final x in (e['praefixe64'] as List? ?? const [])) '$x'],
      hinweise: [for (final x in (e['hinweise'] as List? ?? const [])) '$x'],
      wan: e['wan'] is Map<String, dynamic> ? e['wan'] as Map<String, dynamic> : null,
    );
  }

  String get titel => bezeichnung ?? mac;

  /// Offen oder aktiv: fuer dieses Geraet gibt es keinen zweiten Antrag.
  bool get belegt => status == 'beantragt' || status == 'aktiv';

  String get statusText => switch (status) {
        'beantragt' => Stand.wartet,
        'aktiv' => Stand.laeuft,
        'abgelehnt' => Stand.abgelehnt,
        'entzogen' => 'Entzogen',
        _ => status,
      };
}

/// Ein Geraet, das ein /60 bekommen kann: eigene Reservierung oder der Router am Anschluss.
class V6Geraet {
  const V6Geraet({required this.anschluss, required this.anschlussName, required this.mac, required this.ip, this.bezeichnung});
  final int anschluss;
  final String anschlussName;
  final String mac;
  final String ip;
  final String? bezeichnung;
}

class V6Daten {
  const V6Daten({this.antraege = const [], this.geraete = const [], this.hatAnschluss = false});
  final List<V6Antrag> antraege;
  final List<V6Geraet> geraete;
  final bool hatAnschluss;

  factory V6Daten.aus(Map<String, dynamic> j) {
    final an = [for (final a in (j['anschluesse'] as List? ?? const [])) if (a is Map<String, dynamic>) a];
    return V6Daten(
      antraege: [for (final a in (j['antraege'] as List? ?? const [])) if (a is Map<String, dynamic>) V6Antrag.aus(a)],
      hatAnschluss: an.isNotEmpty,
      geraete: [
        for (final a in an)
          for (final g in (a['geraete'] as List? ?? const []))
            if (g is Map<String, dynamic> && _text(g['mac']) != null)
              V6Geraet(
                anschluss: _zahl(a['id']) ?? 0,
                anschlussName: _text(a['label']) ?? 'Anschluss',
                mac: _text(g['mac'])!.toLowerCase(),
                ip: _text(g['ip']) ?? '',
                bezeichnung: _text(g['bezeichnung']),
              ),
      ],
    );
  }

  /// Wie im Web: den Abschnitt gibt es nur mit Anschluss oder bestehendem Antrag.
  bool get sichtbar => hatAnschluss || antraege.isNotEmpty;

  /// Fuer dieses Geraet laeuft schon ein Antrag oder ein Praefix.
  bool vergeben(V6Geraet g) => antraege.any((a) => a.belegt && a.anschluss == g.anschluss && a.mac == g.mac);
}

String hausName(int h) => h == 0 ? 'Kooperation (RK)' : 'Haus $h';

enum WlanArt { haus, kooperation, eigenesNetz }

/// Ein WLAN-Passwort der Person (GET /api/isp/../wifi, Feld `wlans`).
class WlanKarte {
  const WlanKarte({
    required this.art,
    required this.ssid,
    required this.passwort,
    required this.netz,
    this.vlan,
    this.hausNr,
    this.antragsteller,
    this.mitnutzerVon,
  });

  final WlanArt art;
  final String ssid;
  final String passwort;
  final String netz;
  final int? vlan;
  final int? hausNr;

  /// eigenes Netz: true = die Person hat es beantragt
  final bool? antragsteller;
  final String? mitnutzerVon;

  factory WlanKarte.aus(Map<String, dynamic> j, String ssid) {
    final art = j['isUserVlan'] == true
        ? WlanArt.eigenesNetz
        : j['isRkClients'] == true
            ? WlanArt.kooperation
            : WlanArt.haus;
    return WlanKarte(
      art: art,
      ssid: ssid,
      passwort: _text(j['password']) ?? '',
      netz: _text(j['network']) ?? '',
      vlan: _zahl(j['vlan']),
      hausNr: _zahl(j['hausNr']),
      antragsteller: art == WlanArt.eigenesNetz ? j['rolle'] == 'antragsteller' : null,
      mitnutzerVon: _text(j['ownerEmail']),
    );
  }

  String get titel => switch (art) {
        WlanArt.haus => hausNr != null ? 'Rosenweg $hausNr' : 'Haus-WLAN',
        WlanArt.kooperation => 'Kooperation (Parkplatz)',
        WlanArt.eigenesNetz => 'Eigenes Netz $netz',
      };

  /// Zeile «VLAN 99 · RW9-Clients» wie im Web; null ohne VLAN.
  String? get vlanZeile => vlan == null ? null : 'VLAN $vlan${netz.isEmpty ? '' : ' · $netz'}';

  String get hinweis => switch (art) {
        WlanArt.haus => 'Das Passwort gilt für alle Bewohner Ihres Hauses. Es öffnet das ganze Hausnetz: die Geräte im Haus sehen sich gegenseitig. '
            'Lieber für Sie allein? Unter «Mehr» können Sie ein eigenes Netz beantragen. Für Besuch bitte das Gast-WLAN nehmen.',
        WlanArt.kooperation => 'Geteiltes Netz der Kooperation für Tiefgarage und allgemeine Geräte; alle Parkplatzbesitzer sehen es. '
            'Für Besuch bitte das Gast-WLAN nehmen.',
        WlanArt.eigenesNetz => antragsteller == false
            ? 'Ein eigenes Netz ist vom Hausnetz getrennt und nur für die Geräte seiner Nutzer da. '
                'Dieses gehört ${mitnutzerVon ?? 'einer anderen Person'}, Sie nutzen es mit.'
            : 'Ein eigenes Netz ist vom Hausnetz getrennt und nur für Ihre Geräte da. Sie haben es mit einem '
                'Antrag auf ein eigenes Netz bekommen. Das Passwort teilen Sie nur mit Ihren Mitnutzern.',
      };
}

class WlanDaten {
  const WlanDaten({required this.ssid, required this.karten, required this.gastSsid});
  final String ssid;
  final List<WlanKarte> karten;
  final String gastSsid;

  factory WlanDaten.aus(Map<String, dynamic> j) {
    final ssid = _text(j['ssid']) ?? 'Rosenweg';
    final gast = j['guest'];
    return WlanDaten(
      ssid: ssid,
      // Reihenfolge wie im Web: Haus-WLAN, Kooperation, dann eigene Netze (nach VLAN)
      karten: [
        for (final w in (j['wlans'] as List? ?? const []))
          if (w is Map<String, dynamic>) WlanKarte.aus(w, ssid),
      ]..sort((a, b) => a.art != b.art
          ? a.art.index.compareTo(b.art.index)
          : a.art == WlanArt.eigenesNetz
              ? (a.vlan ?? 0).compareTo(b.vlan ?? 0)
              : (a.hausNr ?? 0).compareTo(b.hausNr ?? 0)),
      gastSsid: gast is Map ? _text(gast['ssid']) ?? 'Rosenweg-Guest' : 'Rosenweg-Guest',
    );
  }
}

/// Ein VPN-Zugang der Person (GET /api/isp/vpn-accounts?nur=meine).
class VpnKonto {
  const VpnKonto({
    required this.id,
    required this.bezeichnung,
    this.ip,
    this.aktiv = true,
    this.gesperrt = false,
    this.gesperrtGrund,
    this.schluessel,
    this.letzterKontakt,
    this.vlan,
    this.oeffentlich,
    this.backend,
    this.benutzer,
  });

  final int id;
  final String bezeichnung;

  /// Technik dahinter (heute immer 'wireguard') und der Name des Kontos auf dem VPN-Server.
  final String? backend;
  final String? benutzer;
  final String? ip;
  final bool aktiv;
  final bool gesperrt;
  final String? gesperrtGrund;

  /// 'geraet' (privater Schluessel nur auf einem Geraet), 'server' (alter Weg) oder null
  final String? schluessel;
  final DateTime? letzterKontakt;
  final int? vlan;
  final String? oeffentlich;

  factory VpnKonto.aus(Map<String, dynamic> j) {
    final notizen = '${j['notizen'] ?? ''}';
    final v = RegExp(r'(?:^|\s)vlan=(\d+)').firstMatch(notizen);
    final name = _text(j['bezeichnung']) ?? _text(j['notizen']) ?? 'VPN ${j['id']}';
    return VpnKonto(
      id: _zahl(j['id']) ?? 0,
      bezeichnung: _text(j['bezeichnung']) ?? (v != null ? 'VPN ${_text(j['assigned_ip']) ?? j['id']}' : name),
      ip: _text(j['assigned_ip']),
      aktiv: j['active'] != false,
      gesperrt: j['gesperrt'] == true,
      gesperrtGrund: _text(j['gesperrt_grund']),
      schluessel: _text(j['schluessel']),
      letzterKontakt: _zeit(j['last_connect_at']),
      vlan: v != null ? int.tryParse(v.group(1)!) : null,
      oeffentlich: _text(j['public_key']),
      backend: _text(j['backend']),
      benutzer: _text(j['username']),
    );
  }

  /// Wie im Web: Konfiguration und QR-Code gibt der Server nur heraus, wenn er den
  /// privaten Schluessel selbst hat (nicht 'geraet') und das Konto nicht gesperrt ist.
  bool get vomServerAbrufbar => !gesperrt && schluessel != 'geraet';
}

/// Wohin ein neues VPN-Konto fuehrt (GET /api/isp/vpn-accounts/options).
class VpnOption {
  const VpnOption({required this.vlan, required this.name, this.wohnungId});
  final int vlan;
  final String name;

  /// Die Einheit dahinter (fuer Netzwerk-Antraege: `wohnung_id`).
  final int? wohnungId;

  factory VpnOption.aus(Map<String, dynamic> j) {
    final art = switch ('${j['kind']}') {
      'wohnung' => 'Wohnung',
      'hobbyraum' => 'Hobbyraum',
      'parkplatz' => 'Parkplatz',
      _ => 'Netz',
    };
    final bez = _text(j['bezeichnung']);
    return VpnOption(vlan: _zahl(j['vlan']) ?? 0, name: bez == null ? art : '$art $bez', wohnungId: _zahl(j['wohnung_id']));
  }
}

/// Wartung oder Stoerung, die das eigene Haus betrifft (GET /api/isp/stoerungen/meine).
class Wartung {
  const Wartung({
    required this.id,
    required this.titel,
    this.text,
    this.schwere = 'info',
    this.laeuft = false,
    this.von,
    this.bis,
    this.nurHaus = false,
    this.automatisch = false,
    this.unifiUpdate = false,
    this.meinHaus = true,
  });

  final int id;
  final String titel;
  final String? text;
  final String schwere;
  final bool laeuft;
  final DateTime? von;
  final DateTime? bis;
  final bool nurHaus;

  /// Automatisch erkannt (Geraet offline, Firmware-Update), nicht von der
  /// Technik angelegt: steht in der Uebersicht, benachrichtigt aber nicht.
  final bool automatisch;

  /// Vom Server aus einem laufenden UniFi-Update erkannt (Web: «UniFi-Update erkannt»).
  final bool unifiUpdate;

  /// false: steht nur in der Liste fuer alle (GET /api/isp/maintenance/public) und
  /// betrifft das eigene Haus nicht; solche benachrichtigen nie.
  final bool meinHaus;

  factory Wartung.aus(Map<String, dynamic> j, {bool meinHaus = true}) => Wartung(
        id: _zahl(j['id']) ?? 0,
        titel: _text(j['title']) ?? 'Wartung',
        text: _text(j['description']),
        schwere: _text(j['severity']) ?? 'info',
        laeuft: j['status'] == 'active',
        von: _zeit(j['start_at']),
        bis: _zeit(j['end_at']),
        nurHaus: j['betrifft'] == 'haus',
        automatisch: j['automatisch'] == true || (_text(j['auto_source']) != null && j['auto_source'] != 'manual'),
        unifiUpdate: j['auto_source'] == 'unifi_device_update',
        meinHaus: meinHaus,
      );

  /// Wie das Banner im Web: «STÖRUNG/WARTUNG LÄUFT» bzw. «WARTUNG GEPLANT», mit Zusatz bei UniFi-Updates.
  String get marke => '${laeuft ? 'Störung/Wartung läuft' : 'Wartung geplant'}${unifiUpdate ? ' (UniFi-Update erkannt)' : ''}';
}

class Lage {
  const Lage({this.haeuser = const [], this.wartungen = const [], this.internet, this.mail, this.web});
  final List<int> haeuser;
  final List<Wartung> wartungen;

  /// aus GET /api/isp/status-summary; null = nicht abgefragt
  final bool? internet;
  final bool? mail;
  final bool? web;

  /// Wie die Fusszeile im Web: alles in Ordnung, solange kein Dienst ausdruecklich false meldet.
  bool get alleDiensteOk => internet != false && mail != false && web != false;

  /// Nur die Wartungen des eigenen Hauses (fuer Benachrichtigungen und «Störung melden»).
  List<Wartung> get meine => [for (final w in wartungen) if (w.meinHaus) w];
}

/// Eine Mailbox der Person (GET /api/isp/mailbox-requests?nur=meine).
class Mailbox {
  const Mailbox({
    required this.id,
    required this.adresse,
    required this.status,
    this.anfangspasswort,
    this.hatAnfangspasswort = false,
    this.quotaMb,
    this.auto = false,
    this.name,
    this.grund,
    this.imapHost,
    this.imapPort = 993,
    this.smtpHost,
    this.smtpPort = 465,
  });

  final int id;
  final String adresse;

  /// Sofort eingerichtet, ohne Pruefung durch die Technik (Marke «auto» im Web).
  final bool auto;

  /// Anzeigename und Begruendung der Technik (z. B. Ablehnungsgrund).
  final String? name;
  final String? grund;

  /// Server fuer die Einrichtung im Mailprogramm (Werte des Relays, wie im Web).
  final String? imapHost;
  final int imapPort;
  final String? smtpHost;
  final int smtpPort;

  /// 'approved' | 'pending' | 'rejected' | 'provisioning'
  final String status;
  final String? anfangspasswort;
  final bool hatAnfangspasswort;
  final int? quotaMb;

  factory Mailbox.aus(Map<String, dynamic> j) {
    final lokal = _text(j['local_part']) ?? '?';
    final domain = _text(j['domain']);
    return Mailbox(
      id: _zahl(j['id']) ?? 0,
      adresse: domain == null ? lokal : '$lokal@$domain',
      status: _text(j['status']) ?? 'pending',
      anfangspasswort: _text(j['initial_password']),
      hatAnfangspasswort: j['has_initial_password'] == true || _text(j['initial_password']) != null,
      quotaMb: _zahl(j['quota_mb']),
      auto: j['auto_approved'] == true,
      name: _text(j['full_name']),
      grund: _text(j['approval_reason']),
      imapHost: _text(j['imap_sni_hostname']) ?? (domain == null ? null : 'imap.$domain'),
      imapPort: _zahl(j['imap_port']) ?? 993,
      smtpHost: _text(j['smtps_sni_hostname']) ?? (domain == null ? null : 'smtp.$domain'),
      smtpPort: _zahl(j['smtps_port']) ?? 465,
    );
  }

  String get statusText => switch (status) {
        'approved' => Stand.laeuft,
        'pending' => Stand.wartet,
        'rejected' => Stand.abgelehnt,
        'provisioning' => 'Wird gerade eingerichtet',
        'deleted' => 'Gelöscht',
        _ => status,
      };
}

class MailDomain {
  const MailDomain({required this.id, required this.domain});
  final int id;
  final String domain;
}

/// WLAN-QR-Text (Standard WIFI:T:…): Sonderzeichen \ ; , " : werden maskiert.
String wlanQrText(String ssid, String? passwort) {
  String m(String s) => s.replaceAllMapped(RegExp(r'[\\;,":]'), (x) => '\\${x[0]}');
  return passwort == null || passwort.isEmpty ? 'WIFI:T:nopass;S:${m(ssid)};;' : 'WIFI:T:WPA;S:${m(ssid)};P:${m(passwort)};;';
}

/// Der Aufruf der API. Alle Listen nur "meine" (auch fuer Technik und Praesident).
class IspApi {
  IspApi(this.api, {this.textLaden, this.gruppen});
  final RosenwegApi api;

  /// Antworten, die kein JSON sind (WireGuard-Konfiguration als Text): ueber den Datei-Abruf
  /// der Sitzung. Ohne ihn (Tests ohne Bedarf) meldet der Aufruf einen Fehler.
  final Future<String> Function(String pfad)? textLaden;

  /// Gruppen der angemeldeten Person (aus der Anmeldung), fuer Auswahlen wie «Gehört: der Gruppe …».
  /// Ob eine Gruppe gewaehlt werden darf, prueft der Server.
  final List<String> Function()? gruppen;

  Future<List<Anschluss>> anschluesse() async {
    final j = await api.objekt('/api/isp/subscribers/me');
    return [for (final s in (j['subscribers'] as List? ?? const [])) if (s is Map<String, dynamic>) Anschluss.aus(s)];
  }

  Future<void> macSetzen(int id, String mac) => api.put('/api/isp/subscribers/me/$id/mac', {'mac': mac});

  /// Geräte, die gerade am Kabel an der Dose dieses Anschlusses zu sehen sind (Weg «Gerät anschliessen»,
  /// Welle C). Kennt der Server die Abfrage noch nicht oder geht sie nicht, kommt `geraete: null` zurück:
  /// die Seite fällt dann auf die MAC von Hand zurück.
  Future<GesehenDaten> gesehen(int id) async {
    try {
      return GesehenDaten.aus(await api.objekt('/api/isp/subscribers/me/$id/gesehen'));
    } on Object catch (e) {
      Protokoll.schreiben('Gesehene Geräte', e);
      return const GesehenDaten();
    }
  }

  /// Adresse im eigenen Block fuer ein Geraet reservieren. Der Server prueft Block, MAC,
  /// ob die Adresse frei ist und ob das Geraet an der eigenen Dose bzw. im Haus haengt.
  Future<DoseMeldung> adresseReservieren(int anschluss, {required String ip, required String mac, required String bezeichnung}) async =>
      DoseMeldung.aus(await api.post('/api/isp/subscribers/me/$anschluss/reservierungen', {'ip': ip, 'mac': mac, 'bezeichnung': bezeichnung}));

  Future<DoseMeldung> reservierungLoesen(int anschluss, int reservierung) async =>
      DoseMeldung.aus(await api.delete('/api/isp/subscribers/me/$anschluss/reservierungen/$reservierung'));

  /// Netzwerk-Antraege und eigene Netze der Person (eigene und mitgenutzte).
  Future<List<NetzAntrag>> netzAntraege() async {
    final j = await api.objekt('/api/isp/vlan-requests?nur=meine');
    return [for (final v in (j['vlan_requests'] as List? ?? const [])) if (v is Map<String, dynamic>) NetzAntrag.aus(v)];
  }

  /// Felder wie im Web: wohnung_id, kind (vlan|subnet), with_wlan, gewuenschter_name, zweck,
  /// gewuenschte_groesse, geraete_anzahl, internet_zugriff, mitnutzer_emails.
  Future<void> netzBeantragen(Map<String, dynamic> felder) => api.post('/api/isp/vlan-requests', {...felder, 'andere_vlans_zugriff': false});

  /// Aendern geht fuer den Antragsteller, solange die Technik nicht entschieden hat.
  Future<void> netzAendern(int id, Map<String, dynamic> felder) => api.put('/api/isp/vlan-requests/$id', felder);

  /// Antragsteller: zurueckziehen bzw. Netz abbauen. Mitnutzer: nur sich selbst austragen.
  Future<void> netzLoeschen(int id) => api.delete('/api/isp/vlan-requests/$id');

  /// WLAN-Passwort des eigenen Netzes setzen; ohne [passwort] wuerfelt der Server. Liefert das neue.
  Future<String?> netzWlanPasswort(int id, {String? passwort}) async {
    final j = await api.put('/api/isp/vlan-requests/$id/wlan-passwort', {'passwort': ?passwort});
    return j is Map<String, dynamic> ? _text(j['wlan_password']) : null;
  }

  /// IPv6-Praefixe fuer eigene Router: Antraege und die Geraete, fuer die man beantragen kann.
  Future<V6Daten> v6Praefixe() async => V6Daten.aus(await api.objekt('/api/isp/ipv6-client/me'));

  /// Antrag; die Technik bestaetigt und vergibt das /60.
  Future<void> v6Beantragen(V6Geraet g) => api.post('/api/isp/ipv6-client/me', {'subscriber_id': g.anschluss, 'mac': g.mac});

  /// Nur offene Antraege; ein aktives Praefix entzieht die Technik.
  Future<void> v6Zurueckziehen(int id) => api.delete('/api/isp/ipv6-client/me/$id');

  /// Portweiterleitungen der Person samt moeglicher Ziele (reservierte Geraete, eigene Netze).
  Future<PortDaten> portfreigaben() async => PortDaten.aus(await api.objekt('/api/isp/portfreigaben/me'));

  /// Antrag; die Technik bewilligt, erst dann wird eingerichtet. Entweder [anschluss] (Geraet mit
  /// reservierter Adresse [zielIp]) oder [usernetz] (Geraet [zielIp] im eigenen Netz).
  Future<void> portfreigabeBeantragen({
    int? anschluss,
    int? usernetz,
    required String zielIp,
    required String zielPort,
    required String protokoll,
    required bool internet,
    required List<int> quellHaeuser,
    String? zielIp6,
    required String bezeichnung,
  }) =>
      api.post('/api/isp/portfreigaben/me', {
        if (usernetz != null) 'vlan_request_id': usernetz else 'subscriber_id': anschluss,
        'ziel_ip': zielIp,
        'ziel_port': zielPort,
        'protokoll': protokoll,
        'umfang': internet ? 'internet' : 'gbt',
        'quell_haeuser': quellHaeuser,
        'ziel_ip6': zielIp6 == null || zielIp6.isEmpty ? null : zielIp6,
        'bezeichnung': bezeichnung,
      });

  Future<void> portfreigabeLoeschen(int id) => api.delete('/api/isp/portfreigaben/me/$id');

  /// Gastnetz Rosenweg an der eigenen Dose zu- oder abschalten.
  Future<void> gastnetzSetzen(int anschluss, bool an) => api.put('/api/isp/subscribers/me/$anschluss/gastnetz', {'an': an});

  Future<WlanDaten> wlan() async => WlanDaten.aus(await api.objekt('/api/wifi'));

  /// Nur die Wartungen und Stoerungen des eigenen Hauses (Abfrage im Hintergrund).
  Future<List<Wartung>> wartungen() async {
    final j = await api.objekt('/api/isp/stoerungen/meine');
    return [for (final w in (j['wartungen'] as List? ?? const [])) if (w is Map<String, dynamic>) Wartung.aus(w)];
  }

  /// Nur die Lampen der Dienste (GET /api/isp/status-summary); null = nicht bekannt.
  Future<({bool? internet, bool? mail, bool? web})> diensteLage() async {
    try {
      final s = await api.objekt('/api/isp/status-summary');
      return (internet: s['internet'] as bool?, mail: s['mail'] as bool?, web: s['web'] as bool?);
    } on Object {
      return (internet: null, mail: null, web: null);
    }
  }

  /// Bekannte Wartungen und Stoerungen des eigenen Hauses plus Gesamtlage.
  Future<Lage> lage() async {
    final j = await api.objekt('/api/isp/stoerungen/meine');
    bool? i, m, w;
    try {
      final s = await api.objekt('/api/isp/status-summary');
      i = s['internet'] as bool?;
      m = s['mail'] as bool?;
      w = s['web'] as bool?;
    } on Object {
      // die Gesamtlage ist nur Beiwerk; die Wartungen zaehlen
    }
    final meine = [for (final x in (j['wartungen'] as List? ?? const [])) if (x is Map<String, dynamic>) Wartung.aus(x)];
    // Wie das Banner im Web: auch was andere Haeuser betrifft (naechste 24 Stunden), als Anzeige.
    final andere = <Wartung>[];
    try {
      final o = await api.objekt('/api/isp/maintenance/public');
      final bekannt = {for (final w in meine) w.id};
      for (final x in (o['maintenance'] as List? ?? const [])) {
        if (x is Map<String, dynamic> && !bekannt.contains(_zahl(x['id']))) andere.add(Wartung.aus(x, meinHaus: false));
      }
    } on Object {
      // Beiwerk wie die Gesamtlage
    }
    return Lage(
      haeuser: [for (final h in (j['haeuser'] as List? ?? const [])) if (_zahl(h) != null) _zahl(h)!],
      wartungen: [...meine, ...andere],
      internet: i,
      mail: m,
      web: w,
    );
  }

  /// Lage ohne Anmeldung (Web-Version, wie die alte Startseite isp.html): die drei Lampen und die
  /// Wartungen, die der Server allen zeigt. Beide Routen sind oeffentlich; ohne Haus-Bezug.
  Future<Lage> lageOeffentlich() async {
    final lampen = await diensteLage();
    final o = await api.objekt('/api/isp/maintenance/public');
    return Lage(
      wartungen: [for (final x in (o['maintenance'] as List? ?? const [])) if (x is Map<String, dynamic>) Wartung.aus(x, meinHaus: false)],
      internet: lampen.internet,
      mail: lampen.mail,
      web: lampen.web,
    );
  }

  Future<List<VpnKonto>> vpnKonten() async {
    final j = await api.objekt('/api/isp/vpn-accounts?nur=meine');
    return [for (final v in (j['vpn_accounts'] as List? ?? const [])) if (v is Map<String, dynamic>) VpnKonto.aus(v)];
  }

  Future<List<VpnOption>> vpnOptionen() async {
    final j = await api.objekt('/api/isp/vpn-accounts/options');
    return [for (final o in (j['options'] as List? ?? const [])) if (o is Map<String, dynamic>) VpnOption.aus(o)];
  }

  /// Legt das Konto an: nur der oeffentliche Schluessel geht an die API.
  /// Gibt die Vorlage der Konfiguration (mit Platzhalter) und die Nummer zurueck.
  ///
  /// Ohne [oeffentlich] (Rueckfall fuer aeltere Geraete, wie im Web): der Server erzeugt den
  /// Schluessel und schickt die fertige Konfiguration ([konfig]); sie ist spaeter wieder abrufbar.
  Future<({int id, String? vorlage, String? konfig})> vpnAnlegen({
    required String bezeichnung,
    required int vlan,
    String? oeffentlich,
  }) async {
    final j = await api.post('/api/isp/vpn-accounts', {
      'backend': 'wireguard',
      'name': vpnNameFuerApi(bezeichnung),
      'bezeichnung': bezeichnung,
      'vlan': vlan,
      'public_key': oeffentlich,
    });
    if (j is Map<String, dynamic> && _zahl(j['id']) != null) {
      final vorlage = j['config_vorlage'], konfig = j['config'];
      if (oeffentlich != null && vorlage is String) return (id: _zahl(j['id'])!, vorlage: vorlage, konfig: null);
      if (oeffentlich == null && konfig is String) return (id: _zahl(j['id'])!, vorlage: null, konfig: konfig);
    }
    throw ApiFehler(200, 'Der Server hat keine ${oeffentlich == null ? 'Konfiguration' : 'Vorlage'} geschickt. Das VPN-Konto wurde evtl. trotzdem angelegt – bitte in der Liste nachsehen.', j);
  }

  /// Konfiguration eines Kontos, dessen Schluessel auf dem Server liegt (Text mit privatem
  /// Schluessel). Der Server verweigert es fuer Konten mit Schluessel auf dem Geraet und fuer gesperrte.
  Future<String> vpnKonfiguration(int id) {
    final l = textLaden;
    if (l == null) throw ApiFehler(0, 'Die Konfiguration lässt sich hier nicht abrufen.', null);
    return l('/api/isp/vpn-accounts/$id/config');
  }

  Future<void> vpnUmbenennen(int id, String bezeichnung) => api.put('/api/isp/vpn-accounts/$id', {'bezeichnung': bezeichnung});

  Future<void> vpnLoeschen(int id) => api.delete('/api/isp/vpn-accounts/$id');

  Future<List<Mailbox>> mailboxen() async {
    final j = await api.objekt('/api/isp/mailbox-requests?nur=meine');
    return [for (final m in (j['requests'] as List? ?? const [])) if (m is Map<String, dynamic>) Mailbox.aus(m)];
  }

  Future<List<MailDomain>> mailDomains() async {
    final j = await api.objekt('/api/isp/mailbox-eligible-relays');
    return [
      for (final r in (j['relays'] as List? ?? const []))
        if (r is Map<String, dynamic> && _zahl(r['id']) != null) MailDomain(id: _zahl(r['id'])!, domain: '${r['domain']}'),
    ];
  }

  /// Wie im Web: mit 1024 MB und ohne Notiz richtet der Server sofort ein, sonst prueft die Technik.
  Future<Mailbox> mailboxBeantragen({required int domain, required String lokal, String? name, int quotaMb = 1024, String? notizen}) async {
    final j = await api.post('/api/isp/mailbox-requests', {
      'relay_id': domain,
      'local_part': lokal,
      if (name != null && name.isNotEmpty) 'full_name': name,
      'quota_mb': quotaMb,
      'notizen': notizen == null || notizen.isEmpty ? null : notizen,
    });
    if (j is Map<String, dynamic>) {
      final m = Mailbox.aus(j);
      // die Antwort kennt die Domain nicht immer; Adresse aus Benutzername
      final u = _text(j['username']);
      return u == null
          ? m
          : Mailbox(id: m.id, adresse: u, status: m.status, anfangspasswort: m.anfangspasswort, hatAnfangspasswort: m.hatAnfangspasswort, quotaMb: m.quotaMb, auto: m.auto, name: m.name, grund: m.grund);
    }
    throw ApiFehler(200, 'Unerwartete Antwort vom Server.', j);
  }

  Future<String?> mailboxPasswortNeu(int id) async {
    final j = await api.post('/api/isp/mailbox-requests/$id/reset-password');
    return j is Map<String, dynamic> ? _text(j['new_password']) : null;
  }

  Future<void> mailboxPasswortVergessen(int id) => api.post('/api/isp/mailbox-requests/$id/clear-password');

  /// Offenen Antrag zuruecknehmen. Eine aktive Mailbox loescht nur die Technik (Regel des Servers).
  Future<void> mailboxAntragZurueck(int id) => api.delete('/api/isp/mailbox-requests/$id');
}

/// Vorschlag fuer den Teil vor dem @ aus dem Namen der Person (wie im Web):
/// klein, ohne Akzente, ss statt Eszett, Leerzeichen zu Punkten.
String mailLokalVorschlag(String? name) {
  const ersatz = {'ä': 'a', 'ö': 'o', 'ü': 'u', 'à': 'a', 'á': 'a', 'â': 'a', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
    'ò': 'o', 'ó': 'o', 'ô': 'o', 'ù': 'u', 'ú': 'u', 'û': 'u', 'ç': 'c', 'ñ': 'n', 'ß': 'ss'};
  final klein = (name ?? '').toLowerCase().split('').map((z) => ersatz[z] ?? z).join();
  return klein.replaceAll(RegExp(r'[^a-z0-9 .-]'), '').trim().replaceAll(RegExp(r'\s+'), '.');
}

/// Benutzername fuer wg-control: nur Buchstaben, Ziffern, Leerzeichen und . _ @ - (hoechstens 80).
String vpnNameFuerApi(String s) {
  final t = s.replaceAll(RegExp(r'[^\w .@-]'), '-').trim();
  final n = t.isEmpty ? 'Konto' : t;
  return n.length > 80 ? n.substring(0, 80) : n;
}
