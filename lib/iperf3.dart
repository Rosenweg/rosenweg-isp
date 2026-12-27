// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'internet_messung.dart';

/// Kleiner iperf3-Client: nur TCP, Download und Upload. Nachgebaut nach iperf 3.22.2
/// (`iperf_api.h`, `iperf_client_api.c`, `iperf_server_api.c`), geprüft gegen iperf3 3.18.
///
/// Ablauf auf der Steuerverbindung: Kennung senden (37 Bytes), dann schickt der Server Zustände (je
/// ein Byte). Antworten darauf sind Pakete aus 4 Bytes Länge und JSON. Die Daten laufen über eigene
/// Verbindungen, die mit derselben Kennung beginnen. «Besetzt» ist das Byte -1 statt des ersten Zustands.
abstract final class _Z {
  static const testStart = 1, testLaeuft = 2, testEnde = 4, angaben = 9, stroemeOeffnen = 10, ergebnisse = 13, anzeigen = 14, fertig = 16;
  static const besetzt = 255; // -1
}

/// Warum ein Versuch nichts ergab.
enum IperfGrund {
  /// der Server misst gerade für jemand anderen: nächster Port
  besetzt,

  /// nur dieser Port geht nicht: nächster Port
  port,

  /// das ganze Ziel antwortet so nicht: nächstes Ziel
  ziel,
  abgebrochen,
}

class IperfFehler implements Exception {
  const IperfFehler(this.grund);
  final IperfGrund grund;
  @override
  String toString() => 'IperfFehler(${grund.name})';
}

/// Merkt sich den Abbruch und schliesst dabei alle offenen Verbindungen.
class IperfHalt {
  final _offen = <Socket>{};
  final _ende = Completer<void>();
  bool get an => _ende.isCompleted;

  void ausloesen() {
    if (an) return;
    _ende.complete();
    for (final s in [..._offen]) {
      s.destroy();
    }
  }
}

/// Liest genau so viele Bytes, wie verlangt sind.
class _Leser {
  _Leser(Socket s) {
    s.listen((b) {
      _da.add(b);
      _weiter();
    }, onError: (Object e) => _schluss(), onDone: _schluss);
  }

  final _da = BytesBuilder(copy: false);
  Completer<void>? _wartet;
  bool _zu = false;

  void _weiter() {
    final w = _wartet;
    _wartet = null;
    w?.complete();
  }

  void _schluss() {
    _zu = true;
    _weiter();
  }

  Future<Uint8List> lesen(int n) async {
    while (_da.length < n) {
      if (_zu) throw const IperfFehler(IperfGrund.port);
      await (_wartet = Completer<void>()).future;
    }
    final alles = _da.takeBytes();
    _da.add(Uint8List.sublistView(alles, n));
    return Uint8List.sublistView(alles, 0, n);
  }

  Future<int> byte() async => (await lesen(1))[0];

  Future<Map<String, dynamic>> json() async {
    final laenge = ByteData.sublistView(await lesen(4)).getUint32(0);
    if (laenge > 1024 * 1024) throw const IperfFehler(IperfGrund.port);
    final j = jsonDecode(utf8.decode(await lesen(laenge), allowMalformed: true));
    return j is Map<String, dynamic> ? j : const {};
  }
}

class IperfErgebnis {
  const IperfErgebnis(this.mbit, this.pingMs);

  /// was beim Empfänger angekommen ist
  final double mbit;

  /// kürzester Verbindungsaufbau vor der Last
  final double pingMs;
}

const _antwortZeit = Duration(seconds: 5);

/// Eine Richtung gegen einen Server und Port. Wirft [IperfFehler].
Future<IperfErgebnis> iperfMessen(InternetAddress adresse, int port,
    {required bool hinunter, required MessArt art, required IperfHalt halt, Duration verbinden = const Duration(seconds: 3)}) async {
  final pings = <double>[];
  final sockets = <Socket>[];

  Future<Socket> oeffnen() async {
    final t = Stopwatch()..start();
    final s = await Socket.connect(adresse, port, timeout: verbinden);
    pings.add(t.elapsedMicroseconds / 1000);
    sockets.add(s);
    halt._offen.add(s);
    if (halt.an) throw const IperfFehler(IperfGrund.abgebrochen);
    s.setOption(SocketOption.tcpNoDelay, true);
    // Schreibfehler nach dem Ende der Messung sind normal: der Server schliesst die Datenströme zuerst
    s.done.ignore();
    return s;
  }

  try {
    final Socket steuer;
    try {
      steuer = await oeffnen();
    } on SocketException catch (e) {
      // abgelehnt (Linux/Android 111, macOS/iOS 61, Windows 10061 bzw. 1225) oder gleich wieder getrennt
      // (104, 54, 10054): so antwortet auch ein Server, der sich eben erst neu bereit macht
      throw IperfFehler(const {111, 61, 10061, 1225, 104, 54, 10054}.contains(e.osError?.errorCode) ? IperfGrund.port : IperfGrund.ziel);
    }
    final leser = _Leser(steuer);
    final zufall = Random.secure();
    const zeichen = 'abcdefghijklmnopqrstuvwxyz234567';
    final kennung = Uint8List.fromList([for (var i = 0; i < 36; i++) zeichen.codeUnitAt(zufall.nextInt(zeichen.length)), 0]);
    void zustand(int z) => steuer.add([z]);
    void senden(Map<String, dynamic> j) {
      final b = utf8.encode(jsonEncode(j));
      steuer.add((ByteData(4)..setUint32(0, b.length)).buffer.asUint8List());
      steuer.add(b);
    }

    steuer.add(kennung);
    final daten = <Socket>[];
    final abos = <StreamSubscription<Uint8List>>[];
    void Function()? takt; // läuft bei jedem Datenpaket mit
    final empfangen = List.filled(art.stroeme, 0);
    final gesendet = List.filled(art.stroeme, 0);
    int summe(List<int> l) => l.fold(0, (a, b) => a + b);
    final nutzlast = Uint8List.fromList(List.generate(128 * 1024, (_) => zufall.nextInt(256)));
    var senden_ = true;
    double? mbit;

    Stream<List<int>> laden(int i) async* {
      final t = Stopwatch()..start();
      while (senden_ && !halt.an) {
        yield nutzlast;
        gesendet[i] += nutzlast.length;
        // Nimmt das System alles sofort ab, liefe diese Schleife ohne Pause und Uhr und Steuerverbindung kämen nie dran
        if (t.elapsedMilliseconds >= 2) {
          await Future<void>.delayed(Duration.zero);
          t.reset();
        }
      }
    }

    /// Bis zum Ende der Messzeit bzw. der Obergrenze; bei Download gleich mit Ergebnis.
    Future<int> laufen() async {
      final naechster = leser.byte(); // meldet der Server mittendrin etwas, ist die Messung ungültig
      var vorzeitig = false;
      unawaited(naechster.then((_) => vorzeitig = true, onError: (_) => vorzeitig = true));
      final uhr = Stopwatch()..start();
      if (!hinunter) {
        for (var i = 0; i < daten.length; i++) {
          unawaited(daten[i].addStream(laden(i)).then<void>((_) {}, onError: (_) {}));
        }
      }
      final anlauf = Duration(seconds: art.anlauf), ende = Duration(seconds: art.anlauf + art.sekunden);
      var abZeit = Duration.zero, abBytes = 0;
      var zaehlt = art.anlauf == 0;
      var zeit = Duration.zero, bytes = 0;
      final fertig = Completer<void>();
      void pruefen() {
        if (fertig.isCompleted) return;
        final jetzt = uhr.elapsed;
        if (!zaehlt && jetzt >= anlauf) {
          zaehlt = true;
          abZeit = jetzt;
          abBytes = summe(empfangen);
        }
        final voll = art.hoechstens != null && summe(hinunter ? empfangen : gesendet) >= art.hoechstens!;
        if (jetzt < ende && !voll && !vorzeitig && !halt.an) return;
        zeit = jetzt - abZeit;
        bytes = summe(empfangen) - abBytes;
        fertig.complete();
      }

      // Bei sehr schneller Leitung kommen Zeitgeber verspätet dran: darum auch bei jedem Datenpaket prüfen
      takt = pruefen;
      final zeitgeber = Timer.periodic(const Duration(milliseconds: 20), (_) => pruefen());
      await fertig.future;
      zeitgeber.cancel();
      takt = null;
      senden_ = false;
      // nicht weiter lesen, damit die Antwort des Servers drankommt; er schliesst die Ströme selbst
      for (final a in abos) {
        a.pause();
      }
      if (halt.an) throw const IperfFehler(IperfGrund.abgebrochen);
      if (vorzeitig) throw const IperfFehler(IperfGrund.port);
      if (hinunter) mbit = bytes * 8 / zeit.inMicroseconds;
      zustand(_Z.testEnde);
      return naechster.timeout(_antwortZeit * 2);
    }

    var z = await leser.byte().timeout(_antwortZeit);
    if (z == _Z.besetzt) throw const IperfFehler(IperfGrund.besetzt);
    while (true) {
      switch (z) {
        case _Z.angaben:
          senden({
            'tcp': true, 'omit': art.anlauf, 'time': art.sekunden, 'num': 0, 'blockcount': 0, //
            'parallel': art.stroeme, if (hinunter) 'reverse': true, 'len': nutzlast.length, 'pacing_timer': 1000,
          });
        case _Z.stroemeOeffnen:
          for (var i = 0; i < art.stroeme; i++) {
            final s = await oeffnen();
            s.add(kennung);
            abos.add(s.listen((b) {
              empfangen[i] += b.length;
              takt?.call();
            }, onError: (_) {}, cancelOnError: true));
            daten.add(s);
          }
        case _Z.testStart:
          break;
        case _Z.testLaeuft:
          z = await laufen();
          continue;
        case _Z.ergebnisse:
          senden({
            'cpu_util_total': 0, 'cpu_util_user': 0, 'cpu_util_system': 0, 'sender_has_retransmits': -1, //
            'streams': [
              for (var i = 0; i < art.stroeme; i++)
                {
                  'id': i == 0 ? 1 : i + 2, // so nummeriert iperf3 seine Ströme: 1, 3, 4, 5
                  'bytes': hinunter ? empfangen[i] : gesendet[i],
                  'retransmits': -1, 'jitter': 0, 'errors': 0, 'packets': 0, 'start_time': 0, 'end_time': art.sekunden,
                },
            ],
          });
          final r = await leser.json().timeout(_antwortZeit);
          if (!hinunter) mbit = _angekommen(r);
        case _Z.anzeigen:
          zustand(_Z.fertig);
          await steuer.flush();
          final m = mbit;
          if (m == null || !m.isFinite || m <= 0) throw const IperfFehler(IperfGrund.port); // nie eine falsche 0
          return IperfErgebnis(m, pings.reduce(min));
        default: // SERVER_TERMINATE, SERVER_ERROR oder unbekannt
          throw const IperfFehler(IperfGrund.port);
      }
      z = await leser.byte().timeout(_antwortZeit);
    }
  } on TimeoutException {
    throw const IperfFehler(IperfGrund.ziel);
  } on IperfFehler {
    if (halt.an) throw const IperfFehler(IperfGrund.abgebrochen);
    rethrow;
  } on Object {
    throw IperfFehler(halt.an ? IperfGrund.abgebrochen : IperfGrund.port);
  } finally {
    for (final s in sockets) {
      s.destroy();
      halt._offen.remove(s);
    }
  }
}

/// Upload: der Server sagt, was angekommen ist. Eigene Zahlen wären zu hoch (Sendepuffer).
double? _angekommen(Map<String, dynamic> r) {
  var bytes = 0.0, zeit = 0.0;
  for (final s in (r['streams'] as List? ?? const [])) {
    if (s is! Map) continue;
    bytes += (s['bytes'] as num?) ?? 0;
    zeit = max(zeit, ((s['end_time'] as num?) ?? 0).toDouble() - ((s['start_time'] as num?) ?? 0).toDouble());
  }
  return zeit > 0 ? bytes * 8 / zeit / 1000000 : null;
}

bool _eingepackt(InternetAddress a) => a.rawAddress.take(10).every((b) => b == 0) && a.rawAddress[10] == 0xff && a.rawAddress[11] == 0xff;

typedef IperfLauf = Future<IperfErgebnis> Function(IperfZiel ziel, int port, int ip, bool hinunter);
typedef IperfTreffer = ({IperfZiel ziel, int port, int ip});

/// Sucht für eine Richtung ein freies Ziel: IPv6 vor IPv4, Ziel 1 vor Ziel 2, je Ziel Port um Port.
/// Ein besetztes Ziel wird über IPv4 nicht nochmals gefragt: es ist derselbe Server.
/// Gleiche Regeln wie im Messdienst des Servers.
Future<({Richtung richtung, double? ping, IperfTreffer? treffer})> iperfSuchen(List<IperfZiel> ziele, bool hinunter, IperfLauf lauf,
    {IperfTreffer? zuerst, bool Function()? zeitUm, Random? zufall}) async {
  final besetzt = <IperfZiel>{};
  bool erster((IperfZiel, int) f) => zuerst != null && f.$1 == zuerst.ziel && f.$2 == zuerst.ip;
  final folge = [for (final ip in [6, 4]) for (final z in ziele) (z, ip)];
  final ohne = Richtung(RichtungStand.abgebrochen);
  suche:
  for (final f in [...folge.where(erster), ...folge.where((f) => !erster(f))]) {
    final (ziel, ip) = f;
    if (besetzt.contains(ziel)) continue;
    final anzahl = ziel.bis - ziel.von + 1, start = (zufall ?? Random()).nextInt(anzahl);
    final ports = [for (var i = 0; i < anzahl; i++) ziel.von + (start + i) % anzahl];
    if (erster(f)) ports..remove(zuerst!.port)..insert(0, zuerst.port);
    for (final port in ports.take(10)) {
      if (zeitUm?.call() ?? false) break suche;
      try {
        final e = await lauf(ziel, port, ip, hinunter);
        return (richtung: Richtung.gemessen(e.mbit, ip), ping: e.pingMs, treffer: (ziel: ziel, port: port, ip: ip));
      } on IperfFehler catch (e) {
        if (e.grund == IperfGrund.abgebrochen) return (richtung: ohne, ping: null, treffer: null);
        if (e.grund == IperfGrund.besetzt) besetzt.add(ziel);
        if (e.grund == IperfGrund.ziel) break;
      }
    }
  }
  return (richtung: Richtung(besetzt.isEmpty ? RichtungStand.nichtErreichbar : RichtungStand.besetzt), ping: null, treffer: null);
}

/// Alle Orte nacheinander; [melden] nach jedem Schritt.
Future<void> iperfAlle(List<MessOrt> orte, MessArt art, IperfHalt halt, void Function(InternetStand) melden, {IperfLauf? lauf}) async {
  final stand = [for (final o in orte) OrtStand(o.name)];
  void sagen({bool laeuft = true}) => melden(InternetStand(orte: [...stand], laeuft: laeuft, beendet: laeuft ? null : DateTime.now()));

  Future<IperfErgebnis> echt(IperfZiel ziel, int port, int ip, bool hinunter) async {
    final List<InternetAddress> a;
    try {
      a = await InternetAddress.lookup(ziel.host, type: ip == 6 ? InternetAddressType.IPv6 : InternetAddressType.IPv4).timeout(_antwortZeit);
    } on Object {
      throw const IperfFehler(IperfGrund.ziel);
    }
    if (halt.an) throw const IperfFehler(IperfGrund.abgebrochen);
    // Manche Systeme geben auf die Frage nach IPv6 eine eingepackte IPv4-Adresse (::ffff:…): das ist keins
    final passend = a.where((x) => ip == 4 ? x.type == InternetAddressType.IPv4 : x.type == InternetAddressType.IPv6 && !_eingepackt(x)).firstOrNull;
    if (passend == null) throw const IperfFehler(IperfGrund.ziel);
    return iperfMessen(passend, port, hinunter: hinunter, art: art, halt: halt);
  }

  const laeuft = Richtung(RichtungStand.laeuft), weg = Richtung(RichtungStand.abgebrochen);
  for (var i = 0; i < orte.length; i++) {
    final name = orte[i].name;
    if (halt.an) {
      stand[i] = OrtStand(name, download: weg, upload: weg);
      continue;
    }
    final uhr = Stopwatch()..start();
    bool zeitUm() => uhr.elapsed > const Duration(seconds: 60);
    stand[i] = OrtStand(name, download: laeuft);
    sagen();
    final runter = await iperfSuchen(orte[i].ziele, true, lauf ?? echt, zeitUm: zeitUm);
    if (runter.treffer == null) {
      // nichts frei bzw. erreichbar: den Upload gar nicht erst suchen
      stand[i] = OrtStand(name, download: runter.richtung, upload: runter.richtung);
      continue;
    }
    stand[i] = OrtStand(name, pingMs: runter.ping, download: runter.richtung, upload: laeuft);
    sagen();
    // Der Server braucht einen Moment, bis er wieder frei ist
    if (lauf == null) await Future<void>.delayed(const Duration(milliseconds: 500));
    final rauf = await iperfSuchen(orte[i].ziele, false, lauf ?? echt, zuerst: runter.treffer, zeitUm: zeitUm);
    stand[i] = OrtStand(name, pingMs: runter.ping, download: runter.richtung, upload: rauf.richtung);
  }
  sagen(laeuft: false);
}

/// Misst in einem eigenen Isolate: die Oberfläche bleibt flüssig und bremst die Messung nicht.
class GeraeteMesser implements InternetMesser {
  GeraeteMesser({this.orte = messOrte});
  final List<MessOrt> orte;
  SendPort? _halt;
  bool _aus = false;

  @override
  bool get vonDiesemGeraet => true;

  @override
  Stream<InternetStand> messen(MessArt art) {
    _aus = false;
    _halt = null;
    final post = ReceivePort();
    late final StreamController<InternetStand> c;
    void zu() {
      post.close();
      if (!c.isClosed) unawaited(c.close());
    }

    c = StreamController<InternetStand>(
      onListen: () async {
        post.listen((m) {
          switch (m) {
            case SendPort p:
              _halt = p;
              if (_aus) p.send(null);
            case InternetStand s:
              if (!c.isClosed) c.add(s);
              if (!s.laeuft) zu();
            default: // Isolate zu Ende (null) oder Fehler (Liste)
              if (m != null) Protokoll.schreiben('Internet-Messung', '$m');
              if (!c.isClosed) c.addError(MessFehler('Die Messung ist fehlgeschlagen. Bitte versuchen Sie es nochmals.'));
              zu();
          }
        });
        try {
          await Isolate.spawn(_imIsolate, (post.sendPort, orte, art), onError: post.sendPort, onExit: post.sendPort);
        } on Object catch (e) {
          post.sendPort.send('$e');
        }
      },
      onCancel: abbrechen,
    );
    return c.stream;
  }

  @override
  Future<void> abbrechen() async {
    _aus = true;
    _halt?.send(null);
  }
}

Future<void> _imIsolate((SendPort, List<MessOrt>, MessArt) a) async {
  final (raus, orte, art) = a;
  final halt = IperfHalt();
  final rein = ReceivePort()..listen((_) => halt.ausloesen());
  raus.send(rein.sendPort);
  await iperfAlle(orte, art, halt, raus.send);
  rein.close();
}

InternetMesser geraeteMesser() => GeraeteMesser();
