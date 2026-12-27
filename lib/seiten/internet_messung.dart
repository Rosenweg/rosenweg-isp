// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../dienste.dart';
import '../internet_messung.dart';
import '../verbindung.dart';

/// «Geschwindigkeit ins Internet»: ein Tipp misst alle fünf Orte, die Tabelle füllt sich laufend.
class InternetMessKarte extends StatefulWidget {
  const InternetMessKarte({super.key, required this.api, required this.dienste});
  final IspApi api;
  final Dienste dienste;

  @override
  State<InternetMessKarte> createState() => _InternetMessKarteState();
}

class _InternetMessKarteState extends State<InternetMessKarte> {
  late final InternetMesser _messer = widget.dienste.internetMesser(widget.api);
  StreamSubscription<InternetStand>? _abo;
  InternetStand? _stand;
  String? _verbindung;
  String? _fehler;
  bool _bricht = false;

  bool get _laeuft => _abo != null;

  @override
  void dispose() {
    if (_laeuft) {
      unawaited(_abo!.cancel()); // am Gerät endet damit die Messung
      final misst = widget.dienste.misst;
      scheduleMicrotask(() => misst.value = false); // nicht während des Abbaus melden
    }
    super.dispose();
  }

  Future<void> _start() async {
    final misst = widget.dienste.misst;
    if (misst.value) return;
    misst.value = true; // schon vor der Rückfrage: ein zweiter Tipp startet nichts
    var gestartet = false;
    try {
      var art = MessArt.normal;
      String? verbindung;
      if (_messer.vonDiesemGeraet) {
        verbindung = await widget.dienste.verbindung();
        if (!mounted) return;
        final handy = defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
        if (verbindung == 'Mobilfunk' || (verbindung == null && handy)) {
          final ja = await frage(
              context,
              verbindung == null ? 'Vielleicht im Mobilfunk' : 'Im Mobilfunk messen?',
              '${verbindung == null ? 'Die App erkennt nicht, ob Sie im WLAN oder im Mobilfunk sind.' : 'Sie sind gerade im Mobilfunk.'} '
              'Die Messung überträgt bis zu etwa $sparsamMegabyte MB. Je nach Abo kostet das Geld oder braucht Ihr Datenvolumen auf.',
              ja: 'Trotzdem messen');
          if (!ja || !mounted) return;
          art = MessArt.sparsam;
        }
      }
      gestartet = true;
      setState(() {
        _fehler = null;
        _stand = null;
        _bricht = false;
        _verbindung = verbindung;
        _abo = _messer.messen(art).listen(_neu, onError: _aus, onDone: _ende);
      });
    } finally {
      if (!gestartet) misst.value = false;
    }
  }

  void _neu(InternetStand s) {
    setState(() => _stand = s);
    if (s.laeuft && _messer.vonDiesemGeraet && _verbindung != 'Mobilfunk' && _verbindung != null) unawaited(_wechselPruefen());
  }

  /// Unterwegs vom WLAN in den Mobilfunk gewechselt: aufhören statt ungefragt Datenvolumen zu brauchen.
  Future<void> _wechselPruefen() async {
    if (await widget.dienste.verbindung() != 'Mobilfunk' || !mounted || !_laeuft || _bricht) return;
    setState(() => _fehler = 'Ihr Gerät ist in den Mobilfunk gewechselt. Die Messung wurde darum abgebrochen.');
    await _abbrechen();
  }

  void _aus(Object e) {
    if (mounted) setState(() => _fehler = e is MessFehler ? e.text : fehlerText(e));
  }

  void _ende() {
    widget.dienste.misst.value = false;
    if (mounted) setState(() => _abo = null);
  }

  Future<void> _abbrechen() async {
    setState(() => _bricht = true);
    try {
      await _messer.abbrechen();
    } on Object catch (e) {
      if (mounted) setState(() => _bricht = false);
      _aus(e);
    }
  }

  /// Mit Datum, wenn es nicht heute ist (die Tagesgrenze reicht in den nächsten Tag).
  static String _uhr(DateTime t) {
    final heute = DateTime.now();
    final tag = t.day == heute.day && t.month == heute.month ? '' : '${t.day.toString().padLeft(2, '0')}.${t.month.toString().padLeft(2, '0')}. ';
    return '$tag${_zeit(t)}';
  }

  static String _zeit(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final klein = Theme.of(context).textTheme.bodySmall;
    final geraet = _messer.vonDiesemGeraet, s = _stand;
    final von = geraet ? 'Von diesem Gerät' : 'Vom Rosenweg aus (höchstens 1 Gbit/s)';
    return Abschnitt(
      titel: 'Geschwindigkeit ins Internet',
      symbol: Icons.public,
      erklaerung: geraet
          ? 'Misst von diesem Gerät zu Servern in fünf Städten.'
          : 'Misst vom Rosenweg aus (höchstens 1 Gbit/s) zu Servern in fünf Städten, nicht von diesem Gerät.',
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (s != null) ...[
          // Nach einem Neustart des Servers gibt es eine Pause, aber noch kein Ergebnis
          if (s.laeuft || s.beendet != null) ...[_Tabelle(s.orte), const SizedBox(height: 8)],
          if (s.laeuft)
            Text(s.fremd ? 'Diese Messung läuft schon, jemand anderes hat sie gestartet.' : '$von, dauert etwa eine Minute.', style: klein)
          else
            Text(
                '${s.beendet == null ? 'Es gibt noch kein Ergebnis.' : '$von gemessen um ${_uhr(s.beendet!)}.'}'
                '${geraet ? verbindungsSatz(_verbindung) : ''}'
                '${s.neueAb == null ? '' : ' Eine neue Messung ist ab ${_uhr(s.neueAb!)} möglich.'}',
                style: klein),
          if (!s.laeuft && s.hinweis != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.hinweis!)),
        ] else if (_laeuft)
          const LinearProgressIndicator()
        else
          Text(
              geraet
                  ? 'Dauert etwa eine Minute und überträgt bei schneller Leitung mehrere GB. Die Messserver sehen dabei Ihre Internetadresse.'
                  : 'Dauert etwa eine Minute.',
              style: klein),
        if (_fehler != null)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 8),
        if (_laeuft)
          // eine fremde Messung kann nur abbrechen, wer sie gestartet hat
          if (s?.fremd ?? false) const SizedBox.shrink() else OutlinedButton(onPressed: _bricht || s == null ? null : _abbrechen, child: const Text('Abbrechen'))
        else
          ValueListenableBuilder<bool>(
            valueListenable: widget.dienste.misst,
            builder: (_, misst, _) => FilledButton.tonalIcon(
                onPressed: misst ? null : _start, icon: const Icon(Icons.play_arrow), label: Text(s == null ? 'Ins Internet messen' : 'Nochmals ins Internet messen')),
          ),
      ]),
    );
  }
}

class _Tabelle extends StatelessWidget {
  const _Tabelle(this.orte);
  final List<OrtStand> orte;

  static String _zahl(double w) => (w < 10 ? w.toStringAsFixed(1) : w.toStringAsFixed(0)).replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final trenner = BorderSide(color: Theme.of(context).colorScheme.outlineVariant);
    Widget zelle(Widget kind, {bool rechts = true}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4), child: Align(alignment: rechts ? Alignment.centerRight : Alignment.centerLeft, child: kind));
    Widget kopf(String name, String einheit) => zelle(Text('$name\n$einheit', style: t.bodySmall, textAlign: TextAlign.end));
    Widget wert(Richtung r) => zelle(switch (r.stand) {
          RichtungStand.gemessen => Text(_zahl(r.mbit!), style: t.titleMedium),
          RichtungStand.laeuft => const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: 'misst')),
          RichtungStand.besetzt => Text('gerade besetzt', style: t.bodySmall, textAlign: TextAlign.end),
          RichtungStand.nichtErreichbar => Text('keine Antwort', style: t.bodySmall, textAlign: TextAlign.end),
          RichtungStand.abgebrochen => Text('–', style: t.bodySmall),
          RichtungStand.offen => const SizedBox.shrink(),
        });
    return Table(
      columnWidths: const {0: FlexColumnWidth(1.5), 1: FlexColumnWidth(0.8), 2: FlexColumnWidth(), 3: FlexColumnWidth()},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: TableBorder(horizontalInside: trenner),
      children: [
        TableRow(children: [zelle(Text('Ort', style: t.bodySmall), rechts: false), kopf('Ping', 'ms'), kopf('Download', 'Mbit/s'), kopf('Upload', 'Mbit/s')]),
        for (final o in orte)
          TableRow(children: [
            zelle(
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(o.name),
                  if (o.ipText.isNotEmpty) Text(o.ipText, style: t.bodySmall),
                ]),
                rechts: false),
            zelle(Text(o.pingMs == null ? '' : _zahl(o.pingMs!))),
            wert(o.download),
            wert(o.upload),
          ]),
      ],
    );
  }
}
