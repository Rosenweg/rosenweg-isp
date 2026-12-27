// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'verbindung_browser_leer.dart' if (dart.library.js_interop) 'verbindung_browser.dart' as browser;

/// Wie dieses Gerät verbunden ist: 'Kabel', 'WLAN', 'Mobilfunk' oder null (nicht bekannt).
///
/// Im Browser zählt nur, was der Browser selbst nennt: connectivity_plus meldet dort immer «wifi»,
/// sobald man online ist – auch am Kabel (Meldung Stefan 27.12.2026).
Future<String?> verbindungsArt({bool imBrowser = kIsWeb, String? Function()? browserArt, Future<List<ConnectivityResult>> Function()? system}) async {
  try {
    if (imBrowser) return _browserName((browserArt ?? browser.verbindungsTyp)());
    return _systemName(await (system ?? Connectivity().checkConnectivity)());
  } catch (e) {
    Protokoll.schreiben('Verbindungsart', e);
    return null;
  }
}

/// `navigator.connection.type`; viele Browser kennen die Angabe nicht oder sagen «unknown».
String? _browserName(String? typ) => switch (typ) { 'ethernet' => 'Kabel', 'wifi' => 'WLAN', 'cellular' => 'Mobilfunk', _ => null };

/// Sind mehrere Wege zugleich aktiv (Kabel und WLAN), ist offen, welcher benutzt wird: nicht raten.
String? _systemName(List<ConnectivityResult> r) {
  final namen = {
    if (r.contains(ConnectivityResult.ethernet)) 'Kabel',
    if (r.contains(ConnectivityResult.wifi)) 'WLAN',
    if (r.contains(ConnectivityResult.mobile)) 'Mobilfunk',
  };
  return namen.length == 1 ? namen.single : null;
}

/// Satz unter einer Messung, die von diesem Gerät ausging; leer, wenn die Art nicht bekannt ist.
String verbindungsSatz(String? art) => switch (art) {
      'Kabel' => ' Dieses Gerät war dabei am Kabel.',
      'WLAN' => ' Dieses Gerät war dabei im WLAN: Dort begrenzt oft die Funkstrecke, nicht der Anschluss.',
      'Mobilfunk' => ' Dieses Gerät war dabei im Mobilfunk.',
      _ => '',
    };
