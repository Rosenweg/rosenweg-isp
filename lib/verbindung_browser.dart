// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:js_interop';

@JS('navigator.connection')
external _Verbindung? get _verbindung;

extension type _Verbindung._(JSObject _) implements JSObject {
  external String? get type;
}

/// `navigator.connection.type`, null wenn der Browser die Angabe nicht kennt (Firefox, Safari,
/// Chrome am Computer).
String? verbindungsTyp() => _verbindung?.type;
