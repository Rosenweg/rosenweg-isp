// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'verbindung.dart';

/// Adresse des LibreSpeed-Servers im Haus (Ordner `backend/` mit `empty.php`
/// und `garbage.php`). Aenderbar beim Bauen: `--dart-define=RW_SPEEDTEST=https://…/backend/`.
/// Solange der Server nicht steht, meldet die App das ehrlich (Entscheid Stefan 28.11.2026).
const speedtestAdresse = String.fromEnvironment('RW_SPEEDTEST', defaultValue: 'https://speedtest.rosenweg4303.ch/backend/');

class SpeedtestFehler implements Exception {
  SpeedtestFehler(this.text);
  final String text;
  @override
  String toString() => text;
}

class Messung {
  const Messung({required this.zeit, this.pingMs, this.jitterMs, this.downMbps, this.upMbps, this.verbindung});
  final DateTime zeit;
  final double? pingMs;
  final double? jitterMs;
  final double? downMbps;
  final double? upMbps;

  /// Verbindung dieses Geräts: 'WLAN', 'Kabel', 'Mobilfunk' oder null (nicht bekannt)
  final String? verbindung;
}

/// LibreSpeed-Messung: Ping (`empty.php`), Download (`garbage.php`), Upload (`empty.php` per POST).
/// Gemessen wird nur bis zum Server im Haus; ins Internet misst `internet_messung.dart`.
class Speedtest {
  Speedtest({String? adresse, this.client, this.dauer = const Duration(seconds: 6), this.parallel = 3, Future<String?> Function()? verbindung, this.cors = kIsWeb})
      : basis = Uri.parse((adresse ?? speedtestAdresse).endsWith('/') ? (adresse ?? speedtestAdresse) : '${adresse ?? speedtestAdresse}/'),
        _verbindung = verbindung ?? verbindungsArt;

  final Uri basis;
  final Duration dauer;
  final int parallel;
  final http.Client? client;

  /// Im Browser (Web-Version unter isp.rosenweg4303.ch) liegt der Speedtest-Server auf einem anderen
  /// Hostnamen: der Browser liest die Antworten nur, wenn der Server es erlaubt. LibreSpeed schickt
  /// die Erlaubnis (`Access-Control-Allow-Origin`), sobald die Anfrage `cors=true` traegt – so wie
  /// die eigene Seite von LibreSpeed es auch macht. Ausserhalb des Browsers unnoetig.
  final bool cors;
  final Future<String?> Function() _verbindung;
  final _zufall = Random();

  Uri _url(String datei, [Map<String, String>? q]) => basis.resolve(datei).replace(queryParameters: {...?q, if (cors) 'cors': 'true', 'r': '${_zufall.nextDouble()}'});

  /// [stand] meldet die Phase: ('Ping', null), ('Download', Mbit/s) …; [abbrechen] true = Schluss.
  Future<Messung> messen({void Function(String phase, double? wert)? stand, bool Function()? abbrechen}) async {
    final c = client ?? http.Client();
    bool aus() => abbrechen?.call() ?? false;
    try {
      stand?.call('Ping', null);
      final pings = await _ping(c);
      if (aus()) throw SpeedtestFehler('Die Messung wurde abgebrochen.');
      final down = await _download(c, (w) => stand?.call('Download', w), aus);
      if (aus()) throw SpeedtestFehler('Die Messung wurde abgebrochen.');
      final up = await _upload(c, (w) => stand?.call('Upload', w), aus);
      final art = await _verbindung();
      pings.sort();
      final median = pings[pings.length ~/ 2];
      var jitter = 0.0;
      for (var i = 1; i < pings.length; i++) {
        jitter += (pings[i] - pings[i - 1]).abs();
      }
      return Messung(
        zeit: DateTime.now(),
        pingMs: median,
        jitterMs: pings.length > 1 ? jitter / (pings.length - 1) : 0,
        downMbps: down,
        upMbps: up,
        verbindung: art,
      );
    } on SpeedtestFehler {
      rethrow;
    } on Object catch (e) {
      Protokoll.schreiben('Speedtest', e);
      throw SpeedtestFehler(
          'Der Speedtest-Server im Haus ist gerade nicht erreichbar. Sind Sie im Rosenweg-Netz? '
          'Sonst die Messung bitte später nochmals starten.');
    } finally {
      if (client == null) c.close();
    }
  }

  Future<List<double>> _ping(http.Client c) async {
    final raus = <double>[];
    for (var i = 0; i < 8; i++) {
      final t = Stopwatch()..start();
      final r = await c.get(_url('empty.php')).timeout(const Duration(seconds: 5));
      t.stop();
      if (r.statusCode != 200 && r.statusCode != 204) throw SpeedtestFehler('Der Speedtest-Server antwortet nicht richtig (${r.statusCode}).');
      raus.add(t.elapsedMicroseconds / 1000);
    }
    return raus;
  }

  Future<double> _download(http.Client c, void Function(double) stand, bool Function() aus) async {
    var bytes = 0;
    final t = Stopwatch()..start();
    Future<void> strom() async {
      while (t.elapsed < dauer && !aus()) {
        final r = await c.send(http.Request('GET', _url('garbage.php', {'ckSize': '50'})));
        if (r.statusCode != 200) throw SpeedtestFehler('Der Speedtest-Server antwortet nicht richtig (${r.statusCode}).');
        await for (final teil in r.stream) {
          bytes += teil.length;
          if (t.elapsed >= dauer || aus()) break;
        }
      }
    }

    final ticker = Timer.periodic(const Duration(milliseconds: 400), (_) => stand(_mbit(bytes, t.elapsed)));
    try {
      await Future.wait([for (var i = 0; i < parallel; i++) strom()]);
    } finally {
      ticker.cancel();
    }
    return _mbit(bytes, t.elapsed);
  }

  Future<double> _upload(http.Client c, void Function(double) stand, bool Function() aus) async {
    var bytes = 0;
    final teil = Uint8List(2 * 1024 * 1024);
    for (var i = 0; i < teil.length; i += 4099) {
      teil[i] = _zufall.nextInt(256); // nicht komprimierbar genug fuer eine Messung, ohne 2 MB Zufall zu ziehen
    }
    final t = Stopwatch()..start();
    Future<void> strom() async {
      while (t.elapsed < dauer && !aus()) {
        final r = await c.post(_url('empty.php'), body: teil, headers: {'Content-Type': 'application/octet-stream'}).timeout(const Duration(seconds: 15));
        if (r.statusCode != 200 && r.statusCode != 204) throw SpeedtestFehler('Der Speedtest-Server antwortet nicht richtig (${r.statusCode}).');
        bytes += teil.length;
      }
    }

    final ticker = Timer.periodic(const Duration(milliseconds: 400), (_) => stand(_mbit(bytes, t.elapsed)));
    try {
      await Future.wait([for (var i = 0; i < parallel; i++) strom()]);
    } finally {
      ticker.cancel();
    }
    return _mbit(bytes, t.elapsed);
  }

  static double _mbit(int bytes, Duration d) => d.inMicroseconds == 0 ? 0 : bytes * 8 / d.inMicroseconds;
}
