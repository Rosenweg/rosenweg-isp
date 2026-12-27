// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:url_launcher/url_launcher.dart';

import 'daten.dart';
import 'internet_messung.dart';
import 'iperf3_leer.dart' if (dart.library.io) 'iperf3.dart';
import 'speedtest.dart';
import 'verbindung.dart';

/// Wo der private WireGuard-Schluessel bleibt: nur auf diesem Geraet (Entscheid
/// Stefan 28.11.2026). Abgelegt wird die fertige Konfiguration je VPN-Konto.
abstract class VpnSpeicher {
  /// false: dieser Speicher behaelt nichts (Browser). Die Seiten zeigen die Konfiguration dann
  /// genau einmal, gleich nach dem Anlegen, und sagen das auch.
  bool get dauerhaft;
  Future<String?> konfiguration(int id);
  Future<void> merken(int id, String konfiguration);
  Future<void> vergessen(int id);
}

/// Im Schluesselbund des Systems (Android Keystore, Keychain, Secret Service,
/// Windows-Anmeldeinformationen). Ohne Schluesselbund (Linux ohne Secret
/// Service) bleibt die Konfiguration nur im Speicher, bis die App endet.
class SchluesselbundVpnSpeicher implements VpnSpeicher {
  SchluesselbundVpnSpeicher([Schluesselbund? bund]) : _bund = bund ?? Schluesselbund('rosenweg-internet-vpn');
  final Schluesselbund _bund;

  @override
  bool get dauerhaft => true;

  @override
  Future<String?> konfiguration(int id) => _bund.lesen('vpn.$id');

  @override
  Future<void> merken(int id, String konfiguration) => _bund.setzen({'vpn.$id': konfiguration});

  @override
  Future<void> vergessen(int id) => _bund.setzen({'vpn.$id': null});
}

/// Im Browser (Web-Version, Entscheid Stefan 24.12.2026): der private Schluessel darf nicht im
/// Speicher des Browsers landen (localStorage, IndexedDB – auch nicht «verschluesselt», der
/// Schluessel dazu laege daneben). Darum behaelt dieser Speicher nichts: der Schluessel entsteht im
/// Browser, Konfiguration und QR-Code gibt es genau einmal gleich nach dem Anlegen
/// ([VpnSpeicher.dauerhaft] = false), danach nie wieder.
class EinmalVpnSpeicher implements VpnSpeicher {
  @override
  bool get dauerhaft => false;

  @override
  Future<String?> konfiguration(int id) async => null;

  @override
  Future<void> merken(int id, String konfiguration) async {}

  @override
  Future<void> vergessen(int id) async {}
}

/// Fuer Tests.
class SpeicherVpnSpeicher implements VpnSpeicher {
  final daten = <int, String>{};

  @override
  bool get dauerhaft => true;

  @override
  Future<String?> konfiguration(int id) async => daten[id];

  @override
  Future<void> merken(int id, String konfiguration) async => daten[id] = konfiguration;

  @override
  Future<void> vergessen(int id) async => daten.remove(id);
}

/// Sperrt auf Android Bildschirmfotos und die Vorschau der App, solange
/// Geheimes zu sehen ist (FLAG_SECURE, MainActivity.kt). Anderswo ohne Wirkung –
/// auch im Browser: dort kann keine Seite Bildschirmfotos verhindern. Geheimes
/// (WLAN-Passwoerter, VPN-Konfiguration) bleibt darum hinter «Zeigen» bzw. erscheint nur einmal.
/// Mehrere Anzeigen gleichzeitig: erst wenn die letzte weg ist, wird entsperrt.
class SchirmSchutz {
  static const _kanal = MethodChannel('ch.rosenweg4303.internet/schutz');
  int _offen = 0;

  /// Fuer Tests: wie oft ist gerade gesperrt?
  @visibleForTesting
  int get offen => _offen;

  Future<void> an() async {
    if (_offen++ == 0) await _senden('an');
  }

  Future<void> aus() async {
    if (_offen > 0 && --_offen == 0) await _senden('aus');
  }

  Future<void> _senden(String was) async {
    if (kIsWeb) return; // kein Kanal im Browser
    try {
      await _kanal.invokeMethod<void>(was);
    } on MissingPluginException {
      // Desktop, iOS: es gibt nichts zu sperren
    } on PlatformException catch (e) {
      Protokoll.schreiben('Schirmschutz', e);
    }
  }
}

/// Haelt den Schutz, solange das Kind im Baum steht.
class Geheim extends StatefulWidget {
  const Geheim({super.key, required this.schutz, required this.kind});
  final SchirmSchutz schutz;
  final Widget kind;

  @override
  State<Geheim> createState() => _GeheimState();
}

class _GeheimState extends State<Geheim> {
  late final SchirmSchutz _schutz = widget.schutz;

  @override
  void initState() {
    super.initState();
    unawaited(_schutz.an());
  }

  @override
  void dispose() {
    unawaited(_schutz.aus());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.kind;
}

/// Alles, was die Seiten von aussen brauchen und Tests ersetzen koennen.
class Dienste {
  Dienste({VpnSpeicher? vpn, Speedtest? speedtest, Future<bool> Function(Uri)? oeffnen, SchirmSchutz? schutz, InternetMesser Function(IspApi)? internetMesser, Future<String?> Function()? verbindung})
      // Browser: nichts speichern (siehe [EinmalVpnSpeicher]); sonst der Schluesselbund des Systems
      : vpn = vpn ?? (kIsWeb ? EinmalVpnSpeicher() : SchluesselbundVpnSpeicher()),
        speedtest = speedtest ?? Speedtest(),
        oeffnen = oeffnen ?? _imBrowser,
        schutz = schutz ?? SchirmSchutz(),
        // Ein Browser kann kein iperf3: dort misst der Server vom Rosenweg aus
        internetMesser = internetMesser ?? (kIsWeb ? ServerMesser.new : (_) => geraeteMesser()),
        verbindung = verbindung ?? verbindungsArt;

  final VpnSpeicher vpn;
  final Speedtest speedtest;

  /// Messung ins Internet (fünf Orte)
  final InternetMesser Function(IspApi) internetMesser;

  /// Wie dieses Gerät verbunden ist (Mobilfunk-Warnung, Satz unter der Messung)
  final Future<String?> Function() verbindung;

  /// Eine der beiden Messungen läuft: die andere wartet, sonst verfälschen sie sich.
  final misst = ValueNotifier<bool>(false);

  /// Link oeffnen (Browser bzw. die App, die den Link nimmt, z. B. Rosenweg Reparatur).
  final Future<bool> Function(Uri) oeffnen;
  final SchirmSchutz schutz;

  /// Letzte Messung dieser Sitzung; die Stoerungsmeldung haengt sie an.
  final letzteMessung = ValueNotifier<Messung?>(null);

  static Future<bool> _imBrowser(Uri u) async {
    try {
      return await launchUrl(u, mode: LaunchMode.externalApplication);
    } catch (e) {
      Protokoll.schreiben('Link', e);
      return false;
    }
  }
}
