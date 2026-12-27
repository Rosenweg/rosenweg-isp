// SPDX-License-Identifier: GPL-3.0-or-later
// iperf3-Client der App: Protokoll gegen einen Nachbau auf dem eigenen Rechner, Suche nach einem
// freien Ziel. Gegen ein echtes iperf3 nur auf Wunsch: RW_IPERF3=/usr/bin/iperf3 flutter test …
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/internet_messung.dart';
import 'package:rosenweg_internet/iperf3.dart';

const kurz = MessArt(sekunden: 1, anlauf: 0, stroeme: 2);

/// Nachbau der Server-Seite, so weit der Client sie braucht.
class IperfNachbau {
  IperfNachbau(this._s, {this.besetzt = false, this.stumm = false, this.abbruch = false, this.angekommen = 5000000}) {
    _s.listen(_verbindung);
  }
  static Future<IperfNachbau> starten({InternetAddress? adresse, bool besetzt = false, bool stumm = false, bool abbruch = false, int angekommen = 5000000}) async =>
      IperfNachbau(await ServerSocket.bind(adresse ?? InternetAddress.loopbackIPv4, 0), besetzt: besetzt, stumm: stumm, abbruch: abbruch, angekommen: angekommen);

  final ServerSocket _s;
  final bool besetzt, stumm, abbruch;
  final int angekommen;
  int get port => _s.port;
  /// Angaben und Ergebnis der letzten Messung (für die Prüfung) bzw. der laufenden
  Map<String, dynamic>? angaben, ergebnis, angaben_;
  bool ergebnisFertig = false;
  final zustaende = <int>[];
  final _frei = Completer<void>();

  /// TEST_END und IPERF_DONE sind angekommen: der Server kann wieder messen.
  Future<void> get frei => _frei.future;
  int stroeme = 0, empfangen = 0;
  Socket? _steuer;
  String? _kennung;
  final _daten = <Socket>[];
  final verbindungen = <Socket>[];

  void _paket(Object j) {
    final b = utf8.encode(jsonEncode(j));
    _steuer!
      ..add((ByteData(4)..setUint32(0, b.length)).buffer.asUint8List())
      ..add(b);
  }

  void _verbindung(Socket s) {
    verbindungen.add(s);
    s.done.ignore();
    if (besetzt) return s.add([255]);
    if (stumm) return;
    if (_steuer == null) {
      _steuer = s;
      final da = <int>[];
      s.listen((b) {
        da.addAll(b);
        _lesen(da);
      }, onError: (_) {});
      return;
    }
    // Datenverbindung: beginnt mit derselben Kennung
    final da = <int>[];
    var bekannt = false;
    s.listen((b) {
      if (bekannt) {
        empfangen += b.length;
        return;
      }
      da.addAll(b);
      if (da.length < 37) return;
      bekannt = utf8.decode(da.sublist(0, 37)) == _kennung;
      expect(bekannt, isTrue);
      _daten.add(s);
      if (++stroeme == angaben_!['parallel']) {
        _steuer!.add([1, 2]); // TEST_START, TEST_RUNNING
        if (abbruch) {
          _steuer!.add([11]); // SERVER_TERMINATE
        } else if (angaben_!['reverse'] == true) {
          for (final d in _daten) {
            d.addStream(Stream.periodic(const Duration(milliseconds: 1), (_) => Uint8List(10000))).ignore();
          }
        }
      }
    }, onError: (_) {});
  }

  void _lesen(List<int> da) {
    if (_kennung == null) {
      if (da.length < 37) return;
      _kennung = utf8.decode(da.sublist(0, 37));
      da.removeRange(0, 37);
      _steuer!.add([9]);
    }
    while (da.isNotEmpty) {
      if (angaben_ == null || (zustaende.lastOrNull == 4 && !ergebnisFertig)) {
        if (da.length < 4) return;
        final n = ByteData.sublistView(Uint8List.fromList(da), 0, 4).getUint32(0);
        if (da.length < 4 + n) return;
        final j = jsonDecode(utf8.decode(da.sublist(4, 4 + n))) as Map<String, dynamic>;
        da.removeRange(0, 4 + n);
        if (angaben_ == null) {
          angaben = angaben_ = j;
          _steuer!.add([10]);
        } else {
          ergebnis = j;
          ergebnisFertig = true;
          _paket({
            'streams': [for (final id in [1, 3]) {'id': id, 'bytes': angekommen ~/ 2, 'start_time': 0, 'end_time': 1.0}]
          });
          _steuer!.add([14]);
        }
        continue;
      }
      zustaende.add(da.removeAt(0));
      if (zustaende.last == 4) _steuer!.add([13]);
      if (zustaende.last == 16) {
        // bereit für die nächste Messung
        expect(zustaende, [4, 16]);
        if (!_frei.isCompleted) _frei.complete();
        _steuer = _kennung = null;
        angaben_ = null;
        zustaende.clear();
        _daten.clear();
        stroeme = 0;
        ergebnisFertig = false;
        return;
      }
    }
  }

  Future<void> schliessen() async {
    for (final v in verbindungen) {
      v.destroy();
    }
    await _s.close();
  }
}

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  Future<IperfNachbau> server({InternetAddress? adresse, bool besetzt = false, bool stumm = false, bool abbruch = false, int angekommen = 5000000}) async {
    final s = await IperfNachbau.starten(adresse: adresse, besetzt: besetzt, stumm: stumm, abbruch: abbruch, angekommen: angekommen);
    addTearDown(s.schliessen);
    return s;
  }

  final v4 = InternetAddress.loopbackIPv4;
  Matcher grund(IperfGrund g) => throwsA(isA<IperfFehler>().having((e) => e.grund, 'grund', g));

  group('Protokoll', () {
    test('Download: zählt, was ankommt', () async {
      final s = await server();
      final e = await iperfMessen(v4, s.port, hinunter: true, art: kurz, halt: IperfHalt());
      expect(e.mbit, greaterThan(1));
      expect(e.pingMs, greaterThan(0));
      expect(s.angaben, containsPair('reverse', true));
      expect(s.angaben, allOf(containsPair('tcp', true), containsPair('parallel', 2), containsPair('time', 1), containsPair('omit', 0)));
      await s.frei; // TEST_END, IPERF_DONE: der Server ist danach wieder frei
      expect([for (final x in s.ergebnis!['streams'] as List) (x as Map)['id']], [1, 3]);
    });

    test('Upload: es gilt die Zahl des Servers, nicht die eigene', () async {
      final s = await server(angekommen: 12500000);
      final e = await iperfMessen(v4, s.port, hinunter: false, art: kurz, halt: IperfHalt());
      expect(e.mbit, closeTo(100, 0.01));
      expect(s.angaben!.containsKey('reverse'), isFalse);
      expect(s.empfangen, greaterThan(1000000));
    });

    test('ueber IPv6', () async {
      final s = await server(adresse: InternetAddress.loopbackIPv6);
      expect((await iperfMessen(InternetAddress.loopbackIPv6, s.port, hinunter: true, art: kurz, halt: IperfHalt())).mbit, greaterThan(1));
    });

    test('Obergrenze beendet die Richtung früher', () async {
      final s = await server();
      final t = Stopwatch()..start();
      await iperfMessen(v4, s.port, hinunter: true, art: const MessArt(sekunden: 30, anlauf: 0, stroeme: 2, hoechstens: 500000), halt: IperfHalt());
      expect(t.elapsed, lessThan(const Duration(seconds: 10)));
      await s.frei;
    });

    test('besetzt, abgelehnt, mittendrin beendet, ohne angekommene Daten: nie ein Messwert', () async {
      await expectLater(iperfMessen(v4, (await server(besetzt: true)).port, hinunter: true, art: kurz, halt: IperfHalt()), grund(IperfGrund.besetzt));
      final zu = await ServerSocket.bind(v4, 0);
      final zuPort = zu.port;
      await zu.close();
      await expectLater(iperfMessen(v4, zuPort, hinunter: true, art: kurz, halt: IperfHalt()), grund(IperfGrund.port));
      await expectLater(iperfMessen(v4, (await server(abbruch: true)).port, hinunter: true, art: kurz, halt: IperfHalt()), grund(IperfGrund.port));
      await expectLater(iperfMessen(v4, (await server(angekommen: 0)).port, hinunter: false, art: kurz, halt: IperfHalt()), grund(IperfGrund.port));
    });

    test('Server antwortet nicht: ganzes Ziel', () async {
      await expectLater(iperfMessen(v4, (await server(stumm: true)).port, hinunter: true, art: kurz, halt: IperfHalt()), grund(IperfGrund.ziel));
    });

    test('Abbrechen wirkt sofort', () async {
      final s = await server(), halt = IperfHalt(), t = Stopwatch()..start();
      Timer(const Duration(milliseconds: 300), halt.ausloesen);
      await expectLater(iperfMessen(v4, s.port, hinunter: true, art: const MessArt(sekunden: 30, anlauf: 0, stroeme: 2), halt: halt), grund(IperfGrund.abgebrochen));
      expect(t.elapsed, lessThan(const Duration(seconds: 3)));
    });
  });

  group('Suche', () {
    const a = IperfZiel('a', 1, 3), b = IperfZiel('b', 1, 2);
    const gut = IperfErgebnis(100, 8);

    Future<({Richtung richtung, List<String> rufe})> suchen(Future<IperfErgebnis> Function(IperfZiel z, int p, int ip) antwort,
        {IperfTreffer? zuerst, bool Function()? zeitUm}) async {
      final rufe = <String>[];
      final r = await iperfSuchen([a, b], true, (z, p, ip, _) {
        rufe.add('${z.host}$ip:$p');
        return antwort(z, p, ip);
      }, zuerst: zuerst, zeitUm: zeitUm, zufall: Random(1));
      return (richtung: r.richtung, rufe: rufe);
    }

    Never wirft(IperfGrund g) => throw IperfFehler(g);

    test('IPv6 zuerst', () async {
      final r = await suchen((_, _, _) async => gut);
      expect((r.richtung.ip, r.rufe.length), (6, 1));
    });

    test('besetzt: nächster Port, dann Ziel 2', () async {
      final r = await suchen((z, _, _) async => z == b ? gut : wirft(IperfGrund.besetzt));
      expect(r.richtung.stand, RichtungStand.gemessen);
      expect(r.rufe.take(3).toSet(), {'a6:1', 'a6:2', 'a6:3'});
      expect(r.rufe.last, startsWith('b6'));
    });

    test('alles besetzt: ohne Zahl und nicht nochmals über IPv4', () async {
      final r = await suchen((_, _, _) async => wirft(IperfGrund.besetzt));
      expect((r.richtung.stand, r.richtung.mbit), (RichtungStand.besetzt, null));
      expect(r.rufe.every((x) => x[1] == '6'), isTrue);
    });

    test('ohne IPv6: je Ziel ein Versuch, dann IPv4', () async {
      final r = await suchen((_, _, ip) async => ip == 4 ? gut : wirft(IperfGrund.ziel));
      expect((r.richtung.ip, r.rufe.length), (4, 3));
    });

    test('Ziel 1 ohne IPv6 (New York): Ziel 2 mit IPv6', () async {
      final r = await suchen((z, _, ip) async => z == a && ip == 6 ? wirft(IperfGrund.ziel) : gut);
      expect(r.richtung.ip, 6);
      expect(r.rufe.last, startsWith('b6'));
    });

    test('zweite Richtung beim selben Ziel und Port; Zeit um: kein Versuch mehr', () async {
      expect((await suchen((_, _, _) async => gut, zuerst: (ziel: b, port: 2, ip: 4))).rufe, ['b4:2']);
      final r = await suchen((_, _, _) async => gut, zeitUm: () => true);
      expect(r.richtung.stand, RichtungStand.nichtErreichbar);
      expect(r.rufe, isEmpty);
    });

    test('alle Orte: füllt sich laufend, ohne Download kein Upload-Versuch', () async {
      final staende = <InternetStand>[];
      var rufe = 0;
      await iperfAlle(const [MessOrt('x', 'X', [a]), MessOrt('y', 'Y', [b])], kurz, IperfHalt(), staende.add, lauf: (z, _, _, runter) async {
        rufe++;
        return z == a ? wirft(IperfGrund.ziel) : IperfErgebnis(runter ? 90 : 40, 7);
      });
      expect(staende.last.laeuft, isFalse);
      expect(staende.where((s) => s.laeuft), hasLength(3));
      final [x, y] = staende.last.orte;
      expect((x.download.stand, x.upload.stand, x.pingMs), (RichtungStand.nichtErreichbar, RichtungStand.nichtErreichbar, null));
      expect((y.download.mbit, y.upload.mbit, y.pingMs, y.ipText), (90, 40, 7, 'IPv6'));
      expect(rufe, 2 + 2); // X: je ein Versuch IPv6 und IPv4; Y: Download und Upload
    });
  });

  test('Im eigenen Isolate: Ergebnis kommt an, Abbrechen beendet', () async {
    final s = await server();
    final orte = [MessOrt('x', 'X', [IperfZiel('127.0.0.1', s.port, s.port)])];
    final alle = await GeraeteMesser(orte: orte).messen(kurz).toList();
    expect(alle.last.laeuft, isFalse);
    expect(alle.last.orte.single.download.mbit, greaterThan(1));
    expect(alle.last.orte.single.ipText, 'IPv4');

    final s2 = await server();
    final m = GeraeteMesser(orte: [MessOrt('x', 'X', [IperfZiel('127.0.0.1', s2.port, s2.port)]), ...orte]);
    final t = Stopwatch()..start();
    Timer(const Duration(milliseconds: 800), m.abbrechen);
    final ab = await m.messen(const MessArt(sekunden: 30, anlauf: 0, stroeme: 2)).toList();
    expect(t.elapsed, lessThan(const Duration(seconds: 6)));
    expect([for (final o in ab.last.orte) o.download.stand], everyElement(RichtungStand.abgebrochen));
  });

  final echt = Platform.environment['RW_IPERF3'];
  test('gegen ein echtes iperf3', () async {
    final p = await Process.start(echt!, ['-s', '-p', '15299']);
    addTearDown(p.kill);
    p.stdout.drain<void>().ignore();
    p.stderr.drain<void>().ignore();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    for (final a in [InternetAddress.loopbackIPv6, v4]) {
      for (final runter in [true, false]) {
        for (final art in const [MessArt(sekunden: 2), MessArt.sparsam]) {
          await Future<void>.delayed(const Duration(milliseconds: 500)); // iperf3 macht sich neu bereit
          final e = await iperfMessen(a, 15299, hinunter: runter, art: art, halt: IperfHalt());
          // ignore: avoid_print
          print('${a.address} ${runter ? 'runter' : 'rauf'}: ${e.mbit.round()} Mbit/s, Ping ${e.pingMs} ms');
          expect(e.mbit, greaterThan(50));
        }
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
    // besetzt: ein zweiter Client bekommt das Byte -1
    final erster = iperfMessen(v4, 15299, hinunter: true, art: const MessArt(sekunden: 2), halt: IperfHalt());
    await Future<void>.delayed(const Duration(seconds: 1));
    await expectLater(iperfMessen(v4, 15299, hinunter: true, art: kurz, halt: IperfHalt()), grund(IperfGrund.besetzt));
    await erster;
  }, skip: echt == null ? 'nur mit RW_IPERF3' : false, timeout: const Timeout(Duration(minutes: 2)));

  // Einmal ins Internet, nur von Hand: RW_IPERF_NETZ=Frankfurt
  final netz = Platform.environment['RW_IPERF_NETZ'];
  test('ins Internet', () async {
    final alle = await GeraeteMesser(orte: [for (final o in messOrte) if (netz == 'alle' || o.name == netz) o]).messen(MessArt.normal).toList();
    for (final o in alle.last.orte) {
      // ignore: avoid_print
      print('${o.name}: Ping ${o.pingMs} ms, ${o.download.mbit ?? o.download.stand.name} / ${o.upload.mbit ?? o.upload.stand.name} Mbit/s, ${o.ipText}');
    }
  }, skip: netz == null ? 'nur mit RW_IPERF_NETZ' : false, timeout: const Timeout(Duration(minutes: 5)));
}
