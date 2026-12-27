// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'daten.dart';

/// Messung ins Internet (Entscheid Stefan 27.12.2026): fünf Orte nacheinander, mit iperf3.
///
/// Die installierte App misst selbst von diesem Gerät aus (`iperf3.dart`). Ein Browser kann das
/// nicht; dort misst der Server vom Rosenweg aus ([ServerMesser]). Beide liefern [InternetStand].

/// Ein iperf3-Server mit seinem Portbereich.
class IperfZiel {
  const IperfZiel(this.host, this.von, this.bis);
  final String host;
  final int von;
  final int bis;
}

class MessOrt {
  const MessOrt(this.id, this.name, this.ziele);
  final String id;
  final String name;

  /// zuerst das erste, dann das zweite
  final List<IperfZiel> ziele;
}

/// Dieselbe Liste wie im Messdienst (Website-Repo, speedtest-lxc/messdienst/internet_messung.py).
const messOrte = [
  MessOrt('frankfurt', 'Frankfurt', [IperfZiel('fra.speedtest.clouvider.net', 5200, 5209), IperfZiel('speedtest.fra1.de.leaseweb.net', 5201, 5210)]),
  MessOrt('amsterdam', 'Amsterdam', [IperfZiel('ams.speedtest.clouvider.net', 5200, 5209), IperfZiel('speedtest.ams1.nl.leaseweb.net', 5201, 5210)]),
  MessOrt('london', 'London', [IperfZiel('lon.speedtest.clouvider.net', 5200, 5209), IperfZiel('speedtest.lon1.uk.leaseweb.net', 5202, 5210)]),
  MessOrt('paris', 'Paris', [IperfZiel('ping.online.net', 5200, 5209), IperfZiel('iperf3.moji.fr', 5200, 5240)]),
  MessOrt('usa-ost', 'USA Ostküste', [IperfZiel('nyc.speedtest.clouvider.net', 5200, 5209), IperfZiel('speedtest.wdc2.us.leaseweb.net', 5201, 5210)]),
];

/// Wie gemessen wird: 5 s je Richtung, 4 Ströme. Im Mobilfunk ohne Anlauf und mit einer Obergrenze
/// je Richtung, damit die Warnung eine verlässliche Menge nennen kann.
class MessArt {
  const MessArt({this.sekunden = 5, this.anlauf = 1, this.stroeme = 4, this.hoechstens});
  static const normal = MessArt();
  static const sparsam = MessArt(anlauf: 0, hoechstens: 60 * 1000 * 1000);

  final int sekunden;

  /// Sekunden davor, die nicht zählen (die Leitung kommt erst in Fahrt)
  final int anlauf;
  final int stroeme;

  /// Bytes je Richtung; danach endet sie früher
  final int? hoechstens;
}

/// Geschätzte Höchstmenge im Mobilfunk, für die Warnung: alle Orte, beide Richtungen.
final sparsamMegabyte = messOrte.length * 2 * MessArt.sparsam.hoechstens! ~/ 1000000;

enum RichtungStand { offen, laeuft, gemessen, besetzt, nichtErreichbar, abgebrochen }

class Richtung {
  const Richtung(this.stand) : mbit = null, ip = null;
  const Richtung.gemessen(double this.mbit, this.ip) : stand = RichtungStand.gemessen;

  factory Richtung.aus(Object? j) {
    if (j is! Map) return const Richtung(RichtungStand.offen);
    final mbit = j['mbit'];
    return switch (j['stand']) {
      'gemessen' when mbit is num && mbit > 0 => Richtung.gemessen(mbit.toDouble(), j['ip'] is int ? j['ip'] as int : null),
      'laeuft' => const Richtung(RichtungStand.laeuft),
      'besetzt' => const Richtung(RichtungStand.besetzt),
      'gemessen' || 'nicht_erreichbar' => const Richtung(RichtungStand.nichtErreichbar), // nie eine falsche 0
      'abgebrochen' => const Richtung(RichtungStand.abgebrochen),
      _ => const Richtung(RichtungStand.offen),
    };
  }

  final RichtungStand stand;
  final double? mbit;

  /// 6 oder 4: womit gemessen wurde
  final int? ip;
}

class OrtStand {
  const OrtStand(this.name, {this.pingMs, this.download = const Richtung(RichtungStand.offen), this.upload = const Richtung(RichtungStand.offen)});
  final String name;
  final double? pingMs;
  final Richtung download;
  final Richtung upload;

  /// 'IPv6', 'IPv4', 'IPv6/IPv4' oder leer
  String get ipText => {for (final r in [download, upload]) if (r.ip != null) 'IPv${r.ip}'}.join('/');
}

class InternetStand {
  const InternetStand({required this.orte, required this.laeuft, this.beendet, this.neueAb, this.hinweis, this.fremd = false});
  final List<OrtStand> orte;
  final bool laeuft;
  final DateTime? beendet;

  /// Nur im Browser: vorher startet der Server keine neue Messung.
  final DateTime? neueAb;

  /// Nur im Browser: Text des Servers, z. B. wenn die Tagesgrenze erreicht ist.
  final String? hinweis;

  /// Nur im Browser: diese Messung hat jemand anderes gestartet (oder sie ist noch frisch).
  final bool fremd;
}

class MessFehler implements Exception {
  MessFehler(this.text);
  final String text;
  @override
  String toString() => text;
}

abstract class InternetMesser {
  /// true: von diesem Gerät aus; false: vom Rosenweg aus (Server)
  bool get vonDiesemGeraet;

  /// Misst alle Orte und meldet jeden Fortschritt; endet mit einem Stand, der nicht mehr läuft.
  /// Wer das Abo beendet, hört auf zuzusehen; am Gerät endet damit auch die Messung.
  Stream<InternetStand> messen(MessArt art);

  /// Bricht die eigene Messung ab.
  Future<void> abbrechen();
}

/// Browser: der Server misst vom Rosenweg aus, die Seite fragt den Stand ab.
class ServerMesser implements InternetMesser {
  ServerMesser(this.api, {this.takt = const Duration(seconds: 1)});
  final IspApi api;
  final Duration takt;
  String? _lauf;

  static const _weg = '/api/isp/internet-messung';

  @override
  bool get vonDiesemGeraet => false;

  InternetStand _lesen(Map<String, dynamic> j) => InternetStand(
        orte: [
          for (final o in (j['orte'] as List? ?? const []))
            if (o is Map)
              OrtStand('${o['name'] ?? ''}',
                  pingMs: (o['ping_ms'] as num?)?.toDouble(), download: Richtung.aus(o['download']), upload: Richtung.aus(o['upload'])),
        ],
        laeuft: j['stand'] == 'laeuft',
        beendet: DateTime.tryParse('${j['beendet']}')?.toLocal(),
        neueAb: DateTime.tryParse('${j['neue_ab']}')?.toLocal(),
        hinweis: j['hinweis'] is String ? j['hinweis'] as String : null,
        fremd: _lauf == null,
      );

  @override
  Stream<InternetStand> messen(MessArt art) async* {
    _lauf = null;
    final erste = await api.api.post(_weg, const <String, dynamic>{});
    final j = erste is Map<String, dynamic> ? erste : const <String, dynamic>{};
    _lauf = j['lauf'] as String?;
    var stand = _lesen(j);
    yield stand;
    var fehler = 0;
    while (stand.laeuft) {
      await Future<void>.delayed(takt);
      try {
        stand = _lesen(await api.api.objekt(_weg));
        fehler = 0;
      } on Object {
        if (++fehler >= 5) rethrow; // kurze Aussetzer überbrücken: der Server misst weiter
        continue;
      }
      yield stand;
    }
  }

  @override
  Future<void> abbrechen() async {
    final l = _lauf;
    if (l != null) await api.api.delete('$_weg/$l');
  }
}
