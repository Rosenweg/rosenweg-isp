// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../abfrage.dart';
import '../app.dart';
import '../daten.dart';
import '../dienste.dart';
import '../speedtest.dart';
import '../stoerung.dart';
import '../texte.dart';
import '../verbindung.dart';
import 'anschluss.dart' show AngabeZeile;
import 'internet_messung.dart';

/// Wohin die Knöpfe «Was möchten Sie tun?» führen. Welle C1: in den passenden Reiter oder auf die
/// heutige Seite; die geführten Wege selbst kommen mit C2.
enum StartZiel { geraet, vonAussen, vpn, netz, mail, wlan }

/// Reiter «Start»: Lage im Haus, die drei Lampen, «Was möchten Sie tun?», "Stoerung melden"
/// (Rosenweg Reparatur) und die Messungen bis ins Haus und ins Internet. Der Anschluss selbst steht im Reiter «Anschluss».
class StartSeite extends StatefulWidget {
  const StartSeite({super.key, required this.api, required this.dienste, required this.gehe, this.meldungen = false, this.name, this.bisherigeAnsicht});

  /// Ein Knopf wurde gewählt.
  final void Function(StartZiel) gehe;

  /// Web-Version im Parallelbetrieb: Verweis zu den bisherigen Seiten ganz unten; null = keiner.
  final VoidCallback? bisherigeAnsicht;
  final IspApi api;
  final Dienste dienste;

  /// Name der angemeldeten Person fuer die Begruessung (wie im Web: nur der Vorname).
  final String? name;

  /// Am Computer nach dem Laden benachrichtigen (dort gibt es keine Abfrage
  /// des Systems); false in Tests, in der Attrappe und auf geteilten Telefonen.
  final bool meldungen;

  @override
  State<StartSeite> createState() => _StartSeiteState();
}

class _StartSeiteState extends State<StartSeite> {
  List<Anschluss>? _anschluesse;
  Lage? _lage;
  Object? _fehler;
  Timer? _takt;

  @override
  void initState() {
    super.initState();
    neueDaten.addListener(_laden);
    _laden();
    // Wie das Banner im Web: Wartungen und Dienste-Lage jede Minute neu, solange die Seite offen ist.
    _takt = Timer.periodic(const Duration(seconds: 60), (_) => _lageNeu());
  }

  @override
  void dispose() {
    _takt?.cancel();
    neueDaten.removeListener(_laden);
    super.dispose();
  }

  /// Still im Hintergrund: ein Fehler laesst die gezeigte Lage stehen.
  Future<void> _lageNeu() async {
    if (_lage == null || _fehler != null) return;
    try {
      final l = await widget.api.lage();
      if (mounted) setState(() => _lage = l);
    } on Object {
      // naechste Minute wieder
    }
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final r = await Future.wait<Object>([widget.api.lage(), widget.api.anschluesse()]);
      if (!mounted) return;
      setState(() {
        _lage = r[0] as Lage;
        _anschluesse = r[1] as List<Anschluss>;
      });
      if (widget.meldungen && !HintergrundAbfrage.vomSystem) {
        await wartungenMelden(await AppSpeicher.app('hintergrund'), (r[0] as Lage).meine);
      }
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _melden() async {
    final laufend = [for (final w in _lage?.meine ?? const <Wartung>[]) if (w.laeuft) w.titel];
    if (laufend.isNotEmpty) {
      final trotzdem = await frage(context, 'Das ist schon bekannt',
          'Im Haus läuft gerade: ${laufend.join(', ')}.\nMöchten Sie trotzdem eine Störung melden?',
          ja: 'Trotzdem melden');
      if (!trotzdem || !mounted) return;
    }
    final a = _anschluesse?.isNotEmpty == true ? _anschluesse!.first : null;
    final ok = await widget.dienste.oeffnen(stoerungsUri(anschluss: a, messung: widget.dienste.letzteMessung.value));
    if (!ok && mounted) zeigeMeldung(context, 'Rosenweg Reparatur liess sich nicht öffnen. Bitte auf pwa.rosenweg4303.ch/reparatur melden.', fehler: true);
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden);
    final lage = _lage, anschluesse = _anschluesse;
    if (lage == null || anschluesse == null) return const LadeAnzeige();
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _Kopf(name: widget.name, lage: lage),
          const SizedBox(height: 8),
          LageKarte(lage: lage),
          const SizedBox(height: 8),
          _Wege(gehe: widget.gehe),
          const SizedBox(height: 8),
          Abschnitt(
            titel: 'Störung melden',
            symbol: Icons.report_problem_outlined,
            erklaerung: 'Geht das Internet nicht? Zuerst oben nachsehen, ob die Störung im Haus schon bekannt ist.',
            kind: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: _melden,
                icon: const Icon(Icons.build_outlined),
                label: const Text('Störung melden'),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _SpeedtestKarte(dienste: widget.dienste),
          const SizedBox(height: 8),
          InternetMessKarte(api: widget.api, dienste: widget.dienste),
          if (widget.bisherigeAnsicht != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('uebersicht-bisher'),
                onPressed: widget.bisherigeAnsicht,
                icon: const Icon(Icons.undo),
                label: const Text('Zur bisherigen Ansicht'),
              ),
            ),
        ],
      ),
    );
  }
}

String _wann(DateTime? t) => t == null
    ? ''
    : '${t.day.toString().padLeft(2, '0')}.${t.month.toString().padLeft(2, '0')}. ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Bekannte Stoerungen und Wartungen. [oeffentlich]: ohne Anmeldung (Web-Version) – ohne Haus-Bezug,
/// der Server zeigt dort nur, was er allen zeigt.
class LageKarte extends StatelessWidget {
  const LageKarte({super.key, required this.lage, this.oeffentlich = false});
  final Lage lage;
  final bool oeffentlich;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final haus = oeffentlich ? ' im Rosenweg' : lage.haeuser.isEmpty ? '' : (lage.haeuser.length == 1 ? ' in Rosenweg ${lage.haeuser.first}' : ' im Rosenweg');
    final stoerung = lage.internet == false;
    final ruhig = lage.wartungen.isEmpty && !stoerung;
    Color farbe(Wartung w) => switch (w.schwere) { 'critical' => f.error, 'warning' => Colors.amber.shade800, _ => f.primary };
    return Abschnitt(
      titel: 'Lage$haus',
      symbol: ruhig ? Icons.check_circle_outline : Icons.warning_amber_outlined,
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (ruhig) const Text('Keine Störung und keine Wartung bekannt.'),
        if (stoerung)
          Text('Das Netz meldet gerade ein Problem. Die Technik weiss davon.',
              style: TextStyle(color: f.error, fontWeight: FontWeight.w600)),
        for (final w in lage.wartungen)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(w.laeuft ? Icons.build_circle : Icons.event, size: 20, color: farbe(w)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${w.marke}${w.meinHaus || oeffentlich ? '' : ' · betrifft Ihr Haus nicht'}'.toUpperCase(),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(color: farbe(w), fontWeight: FontWeight.w700)),
                  Text(w.titel, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(w.laeuft
                      ? 'läuft jetzt${w.bis != null ? ', voraussichtlich bis ${_wann(w.bis)}' : ''}'
                      : 'geplant${w.von != null ? ' ab ${_wann(w.von)}' : ''}'),
                  if (w.text != null) Text(w.text!, style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
            ]),
          ),
      ]),
    );
  }
}

/// «Was möchten Sie tun?» – die häufigen Anliegen als grosse Knöpfe (Konzept 4.1; sechster Knopf
/// «WLAN-Passwort zeigen»: Stefan 25.12.2026).
class _Wege extends StatelessWidget {
  const _Wege({required this.gehe});
  final void Function(StartZiel) gehe;

  static const _knoepfe = <(StartZiel, IconData, String, String)>[
    (StartZiel.geraet, Icons.devices_other_outlined, 'Gerät anschliessen', 'Ein Gerät an Ihrer Dose eintragen'),
    (StartZiel.wlan, Icons.wifi_password_outlined, 'WLAN-Passwort zeigen', 'Für Sie und für Gäste'),
    (StartZiel.vpn, Icons.vpn_key_outlined, 'Von unterwegs ins Heimnetz', 'VPN für ein Gerät einrichten'),
    (StartZiel.mail, Icons.mail_outline, 'Mailadresse', 'Eine Mailbox beim Rosenweg'),
    (StartZiel.vonAussen, Icons.swap_horiz, Wort.vonAussen, 'Für Nachbarn oder aus dem Internet'),
    (StartZiel.netz, Icons.lan_outlined, 'Eigenes WLAN oder eigenes Netz', 'Getrennt vom Hausnetz'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        child: Text('Was möchten Sie tun?', style: t.titleMedium),
      ),
      LayoutBuilder(builder: (context, c) {
        const abstand = 8.0;
        final spalten = c.maxWidth >= 620 ? 3 : (c.maxWidth >= 300 ? 2 : 1);
        final breite = (c.maxWidth - abstand * (spalten - 1)) / spalten;
        return Wrap(spacing: abstand, runSpacing: abstand, children: [
          for (final (ziel, symbol, titel, zusatz) in _knoepfe)
            SizedBox(
              width: breite,
              child: Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: ValueKey('start-${ziel.name}'),
                  onTap: () => gehe(ziel),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 112),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(symbol, color: f.primary),
                        const SizedBox(height: 8),
                        Text(titel, style: t.titleSmall),
                        const SizedBox(height: 2),
                        Text(zusatz, style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ]);
      }),
    ]);
  }
}

/// Begruessung und die drei Lampen der Dienste samt Gesamtstatus (wie Kopf und Fusszeile der Webseite).
class _Kopf extends StatelessWidget {
  const _Kopf({required this.name, required this.lage});
  final String? name;
  final Lage lage;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final vorname = (name ?? '').trim().split(' ').first;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Hallo${vorname.isEmpty ? '' : ', $vorname'}.', style: t.titleLarge),
        const SizedBox(height: 6),
        DiensteLampen(lage: lage),
      ]),
    );
  }
}

/// Die drei Lampen der Dienste samt Gesamtstatus (wie die Fusszeile der Webseite).
class DiensteLampen extends StatelessWidget {
  const DiensteLampen({super.key, required this.lage});
  final Lage lage;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    Widget lampe(String dienst, bool? ok) => Semantics(
          label: '$dienst: ${ok == null ? 'unbekannt' : ok ? 'läuft' : 'gestört'}',
          child: ExcludeSemantics(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.circle, size: 10, color: ok == null ? f.outline : ok ? Colors.green.shade700 : f.error),
              const SizedBox(width: 6),
              Text(dienst),
            ]),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 16, runSpacing: 4, children: [
        lampe('Internet', lage.internet),
        lampe('Mail', lage.mail),
        lampe('Webdienste', lage.web),
      ]),
      const SizedBox(height: 4),
      Text(lage.alleDiensteOk ? 'Alle Systeme laufen.' : 'Einige Dienste sind eingeschränkt.',
          style: t.bodySmall?.copyWith(color: lage.alleDiensteOk ? f.onSurfaceVariant : f.error)),
    ]);
  }
}

/// Feste Angaben zum Internet-Anschluss der Siedlung (wie auf der Webseite).
class AnbieterKarte extends StatelessWidget {
  const AnbieterKarte({super.key});

  @override
  Widget build(BuildContext context) => Abschnitt(
        titel: 'Internet-Anschluss',
        symbol: Icons.public,
        erklaerung: 'Glasfaser durch Init7, Verteilung im Rosenweg-Netz.',
        kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const AngabeZeile('Anbieter', 'Init7 (Switzerland) Ltd.'),
          const AngabeZeile('Anschluss', 'Glasfaser'),
          const AngabeZeile('Übergabepunkt', 'T+T-Raum Rosenweg 9 UG'),
          const AngabeZeile('WLAN für Bewohner', 'Kostenlos'),
          const SizedBox(height: 8),
          Text(
            'Das Netzwerk und das WLAN werden in erster Linie für die technischen Anlagen am Rosenweg betrieben und den Bewohnern '
            'ohne Entgelt zur Verfügung gestellt. Die Erschliessung neuer Standorte (Verkabelung, Access Points) wird nach Aufwand verrechnet.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ]),
      );
}

class _SpeedtestKarte extends StatefulWidget {
  const _SpeedtestKarte({required this.dienste});
  final Dienste dienste;

  @override
  State<_SpeedtestKarte> createState() => _SpeedtestKarteState();
}

class _SpeedtestKarteState extends State<_SpeedtestKarte> {
  bool _laeuft = false;
  bool _abbrechen = false;
  String _phase = '';
  double? _wert;
  String? _fehler;

  Future<void> _start() async {
    final misst = widget.dienste.misst;
    if (misst.value) return;
    misst.value = true;
    setState(() {
      _laeuft = true;
      _abbrechen = false;
      _fehler = null;
      _phase = 'Ping';
      _wert = null;
    });
    try {
      final m = await widget.dienste.speedtest.messen(
        stand: (p, w) {
          if (mounted) {
            setState(() {
              _phase = p;
              _wert = w;
            });
          }
        },
        abbrechen: () => _abbrechen || !mounted,
      );
      widget.dienste.letzteMessung.value = m;
    } on SpeedtestFehler catch (e) {
      if (mounted) setState(() => _fehler = e.text);
    } finally {
      misst.value = false;
      if (mounted) setState(() => _laeuft = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Abschnitt(
      titel: 'Geschwindigkeit im Haus',
      symbol: Icons.speed_outlined,
      erklaerung: 'Misst bis zum Server im Rosenweg-Netz, nicht ins Internet.',
      kind: ValueListenableBuilder<Messung?>(
        valueListenable: widget.dienste.letzteMessung,
        builder: (_, m, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (_laeuft) ...[
            Text(_wert == null ? '$_phase …' : '$_phase: ${_wert!.toStringAsFixed(0)} Mbit/s'),
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ] else if (m != null) ...[
            Wrap(spacing: 24, runSpacing: 8, children: [
              _Wert('Download', m.downMbps, 'Mbit/s'),
              _Wert('Upload', m.upMbps, 'Mbit/s'),
              _Wert('Ping', m.pingMs, 'ms'),
            ]),
            const SizedBox(height: 8),
            Text('Gemessen am ${_wann(m.zeit)}.${verbindungsSatz(m.verbindung)}', style: t.bodySmall),
          ],
          if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            if (_laeuft)
              OutlinedButton(onPressed: () => setState(() => _abbrechen = true), child: const Text('Abbrechen'))
            else
              ValueListenableBuilder<bool>(
                valueListenable: widget.dienste.misst,
                builder: (_, misst, _) => FilledButton.tonalIcon(
                    onPressed: misst ? null : _start, icon: const Icon(Icons.play_arrow), label: Text(m == null ? 'Messen' : 'Nochmals messen')),
              ),
          ]),
        ]),
      ),
    );
  }
}

class _Wert extends StatelessWidget {
  const _Wert(this.name, this.wert, this.einheit);
  final String name;
  final double? wert;
  final String einheit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final text = wert == null ? '–' : (wert! < 10 ? wert!.toStringAsFixed(1) : wert!.toStringAsFixed(0));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(name, style: t.bodySmall),
      Text.rich(TextSpan(children: [
        TextSpan(text: text.replaceAll('.', ','), style: t.headlineSmall),
        TextSpan(text: ' $einheit', style: t.bodySmall),
      ])),
    ]);
  }
}
