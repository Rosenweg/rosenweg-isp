// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_dose.dart';
import '../modus.dart';
import '../texte.dart';
import 'anschluss.dart' show bezeichnungFehler, macFehler, macNormal;
import 'technik_senden.dart';

/// Uhr der Probe-Anzeige (Tests stellen daran).
@visibleForTesting
DateTime Function() doseUhr = DateTime.now;

/// Antwort des Servers nach dem Eintragen oder Entfernen zeigen: [danach] samt Hinweisen als Meldung,
/// eine Warnung (die Dose hat nicht mitgemacht) als Dialog, damit sie niemand übersieht.
Future<void> zeigeDoseMeldung(BuildContext context, String danach, DoseMeldung m) async {
  final text = [danach, ...m.hinweise].join(' ');
  if (m.warnung == null && m.hinweise.isEmpty) return zeigeMeldung(context, text);
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(m.warnung == null ? 'Erledigt' : 'Bitte beachten'),
      content: SingleChildScrollView(child: Text(m.warnung == null ? text : [danach, m.warnung!, ...m.hinweise].join('\n\n'))),
      actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Verstanden'))],
    ),
  );
}

/// «Netze an dieser Dose»: welche eigenen Netze an der Netzwerkdose anliegen. Erscheint erst, wenn ein
/// eigenes Netz läuft. Einfach: ein Schalter je Netz. Experte und Technik ([technik]): Lage je Netz;
/// ein anderes ungetaggtes Netz gilt zuerst 5 Minuten zur Probe. Die Regeln prüft der Server.
class DoseNetzeTeil extends StatefulWidget {
  const DoseNetzeTeil({super.key, required this.api, required this.anschluss, this.technik = false, this.stand});
  final IspApi api;
  final int anschluss;
  final bool technik;

  /// Ändert sich dieser Wert (Seite neu geladen), lädt auch der Abschnitt neu.
  final Object? stand;

  @override
  State<DoseNetzeTeil> createState() => _DoseNetzeTeilState();
}

class _DoseNetzeTeilState extends State<DoseNetzeTeil> {
  DoseNetze? _d;
  Map<Object, DoseLage> _entwurf = {};
  bool _ladefehler = false;
  bool _arbeitet = false;
  String? _fehler;
  DateTime? _ende;
  Timer? _takt;
  int _ticks = 0;

  /// Zählt die Antworten: eine ältere Antwort überschreibt nie eine neuere.
  int _lauf = 0;

  bool get _ausfuehrlich => widget.technik || experte.value;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  @override
  void didUpdateWidget(DoseNetzeTeil alt) {
    super.didUpdateWidget(alt);
    if (alt.anschluss != widget.anschluss || !identical(alt.stand, widget.stand)) _laden();
  }

  @override
  void dispose() {
    _takt?.cancel();
    super.dispose();
  }

  Future<void> _laden() async {
    final lauf = ++_lauf;
    try {
      final d = await widget.api.doseNetze(widget.anschluss, technik: widget.technik);
      if (mounted && lauf == _lauf) _setzen(d);
    } catch (e) {
      if (mounted && lauf == _lauf) setState(() => _ladefehler = _d == null);
    }
  }

  void _setzen(DoseNetze? d) {
    final probe = d?.probe;
    setState(() {
      // Den Entwurf behalten, wenn sich am Server nichts geändert hat (Nachladen im Hintergrund)
      final gleich = _d != null && d != null && '${_d!.lagen}' == '${d.lagen}';
      _d = d;
      _ladefehler = false;
      if (!gleich) _entwurf = {...?d?.lagen};
      _ende = probe == null || probe.rueckweg ? null : doseUhr().add(Duration(seconds: probe.restSekunden));
    });
    _takt?.cancel();
    _ticks = 0;
    // Läuft eine Probe: jede Sekunde zählen, nach Ablauf (und während des Zurückstellens) nachsehen.
    if (probe != null) _takt = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  int get _rest => _ende == null ? 0 : _ende!.difference(doseUhr()).inSeconds.clamp(0, 3600);

  void _tick() {
    if (!mounted) return;
    if (_rest > 0) return setState(() {});
    if (_ticks == 0) setState(() {});
    // gleich nach Ablauf einmal, danach alle 15 Sekunden
    if (_ticks++ % 15 == 1 && !_arbeitet) _laden();
  }

  Future<T> _senden<T>(Future<T> Function() aktion) => widget.technik ? tkSenden(context, aktion) : aktion();

  Future<void> _tun(Future<DoseNetze> Function() aktion, {String? danach}) async {
    final lauf = ++_lauf;
    setState(() {
      _arbeitet = true;
      _fehler = null;
    });
    try {
      final d = await _senden(aktion);
      if (!mounted) return;
      // Inzwischen neu geladen: jene Antwort kann den Stand davor zeigen, darum nochmals nachsehen.
      if (lauf != _lauf) return await _laden();
      _entwurf = {...d.lagen};
      _setzen(d);
      if (danach != null && !widget.technik) zeigeMeldung(context, danach);
    } on DoseWechselFrage {
      rethrow;
    } on DosePortPruefen {
      rethrow;
    } catch (e) {
      if (!mounted) return;
      setState(() => _fehler = fehlerSatz(e).satz);
      await _laden();
    } finally {
      if (mounted) setState(() => _arbeitet = false);
    }
  }

  Future<void> _umstellen(Map<Object, DoseLage> lagen, {String? danach}) async {
    Future<void> los(bool ok) => _tun(() => widget.api.doseNetzeSetzen(widget.anschluss, lagen, technik: widget.technik, wechselOk: ok), danach: danach);
    try {
      await los(false);
    } on DoseWechselFrage catch (f) {
      if (!mounted) return;
      final ja = await frage(context, 'Netz ohne Kennzeichnung wechseln?', '${f.text}${_ohneAdressen(lagen)}', ja: 'Wechseln', gefaehrlich: true);
      if (!ja || !mounted) return;
      // Hat die Person bestätigt, fragt der Server nicht nochmals.
      try {
        await los(true);
      } on DoseWechselFrage catch (f) {
        if (mounted) setState(() => _fehler = f.text);
      }
    }
  }

  String _ohneAdressen(Map<Object, DoseLage> lagen) {
    final n = _d?.netze.where((n) => lagen[n.id] == DoseLage.ungetaggt).firstOrNull;
    return n == null || n.adressen || n.fremd ? '' : '\n\nIn diesem Netz vergibt der Rosenweg keine Adressen.';
  }

  Future<void> _insHausnetz() async {
    final ja = await frage(context, 'Zurück ins Hausnetz?',
        'Geräte direkt an dieser Dose kommen wieder ins Hausnetz und bekommen dort eine neue Adresse. Netze mit Kennzeichnung bleiben an der Dose.',
        ja: 'Zurück ins Hausnetz');
    if (ja && mounted) await _tun(() => widget.api.doseZurueck(widget.anschluss, technik: widget.technik), danach: 'An der Dose liegt wieder das Hausnetz an.');
  }

  Future<void> _aufgeben() async {
    try {
      await _tun(() => widget.api.doseAufgeben(widget.anschluss));
    } on DosePortPruefen catch (p) {
      if (!mounted) return;
      final ja = await frage(context, 'Port von Hand geprüft?', p.text, ja: 'Geprüft, Zurückstellen beenden', gefaehrlich: true);
      if (!ja || !mounted) return;
      try {
        await _tun(() => widget.api.doseAufgeben(widget.anschluss, geprueft: true));
      } on DosePortPruefen catch (p) {
        if (mounted) setState(() => _fehler = p.text);
      }
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(valueListenable: experte, builder: (context, _, _) => _bauen(context));

  Widget _bauen(BuildContext context) {
    final d = _d;
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    if (_ladefehler) {
      return Row(children: [
        Expanded(child: Text('Die Netze an dieser Dose liessen sich nicht laden.', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant))),
        TextButton(onPressed: _laden, child: const Text('Nochmals')),
      ]);
    }
    if (d == null || (!d.anzeigen && d.probe == null)) return const SizedBox.shrink();
    final frei = d.aenderbar && d.probe == null && !_arbeitet;
    return Column(
      key: ValueKey('dose-netze-${widget.anschluss}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(Wort.netzeAnDose, style: t.titleSmall),
        if (_arbeitet) const Padding(padding: EdgeInsets.only(top: 4), child: LinearProgressIndicator()),
        const SizedBox(height: 4),
        Text(
          _ausfuehrlich
              ? 'Höchstens ein Netz liegt ohne Kennzeichnung (ungetaggt) an: das bekommen Geräte direkt an der Dose. '
                  'Netze mit Kennzeichnung (getaggt) braucht nur ein eigener Router, Switch oder Access Point, der sie kennt.'
              : 'Für einen eigenen Router oder WLAN-Sender, der mehrere Netze kennt. Geräte direkt an der Dose bleiben, wo sie sind.',
          style: t.bodySmall?.copyWith(color: f.onSurfaceVariant),
        ),
        if (d.probe != null) Padding(padding: const EdgeInsets.only(top: 8), child: _probe(context, d.probe!)),
        if (d.grund != null) Padding(padding: const EdgeInsets.only(top: 8), child: Erklaerung(d.grund!)),
        if (d.zurueckgestelltAm != null && d.probe == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Erklaerung('Der letzte Wechsel wurde nicht bestätigt. Die Dose steht wieder wie vorher (${_zeit(d.zurueckgestelltAm!)}).'),
          ),
        if (_ausfuehrlich) ..._experte(context, d, frei) else ..._einfach(context, d, frei),
        if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: f.error))),
      ],
    );
  }

  static String _zwei(int n) => '$n'.padLeft(2, '0');
  static String _zeit(DateTime z) => '${_zwei(z.day)}.${_zwei(z.month)}. ${_zwei(z.hour)}:${_zwei(z.minute)}';

  Widget _probe(BuildContext context, DoseProbe p) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final rest = _rest;
    final laeuft = !p.rueckweg && rest > 0;
    final wann = p.naechsterSekunden == null ? null : (p.naechsterSekunden! < 90 ? 'in etwa einer Minute' : 'in etwa ${(p.naechsterSekunden! / 60).round()} Minuten');
    return Container(
      key: const ValueKey('dose-probe'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: f.primary), borderRadius: BorderRadius.circular(8)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
            laeuft
                ? 'Wechsel läuft – bitte innert ${rest ~/ 60}:${_zwei(rest % 60)} bestätigen'
                : p.rueckweg
                    ? 'Die Dose wird zurückgestellt'
                    : 'Die Frist ist abgelaufen. Die Dose wird zurückgestellt',
            style: t.titleSmall),
        const SizedBox(height: 4),
        Text(laeuft
            ? 'Ziehen Sie das Netzwerkkabel kurz aus und stecken Sie es wieder ein. Geht alles, behalten Sie den Wechsel. '
                'Ohne Bestätigung stellen wir die Dose von selbst zurück. Bestätigen können Sie auch über das Mobilfunknetz.'
            : 'Bis das erledigt ist, lässt sich hier nichts ändern. Das dauert meist nur kurz.'),
        if (widget.technik && p.rueckweg) ...[
          const SizedBox(height: 8),
          if (p.versuche != null) Text('Bisher ${p.versuche} Versuche${wann == null ? '' : ', der nächste $wann'}.'),
          if (p.fehler != null) SelectableText('Grund: ${p.fehler}', style: t.bodySmall),
          if (p.soll != null) SelectableText('So muss der Port stehen: ${p.soll}', style: t.bodySmall),
        ],
        if (laeuft || (widget.technik && p.rueckweg)) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (laeuft) ...[
              FilledButton(
                onPressed: _arbeitet ? null : () => _tun(() => widget.api.doseBestaetigen(widget.anschluss, technik: widget.technik), danach: 'Der Wechsel bleibt.'),
                child: const Text('Wechsel behalten'),
              ),
              OutlinedButton(
                onPressed: _arbeitet ? null : () => _tun(() => widget.api.doseZurueck(widget.anschluss, technik: widget.technik), danach: 'Die Dose steht wieder wie vorher.'),
                child: const Text('Jetzt zurückstellen'),
              ),
            ] else ...[
              FilledButton.tonal(
                onPressed: _arbeitet ? null : () => _tun(() => widget.api.doseZurueck(widget.anschluss, technik: true)),
                child: const Text('Jetzt nochmals versuchen'),
              ),
              OutlinedButton(onPressed: _arbeitet ? null : _aufgeben, child: const Text('Von Hand erledigt …')),
            ],
          ]),
        ],
      ]),
    );
  }

  List<Widget> _einfach(BuildContext context, DoseNetze d, bool frei) {
    final lagen = d.lagen;
    final direkt = d.netze.where((n) => n.lage == DoseLage.ungetaggt).firstOrNull;
    return [
      if (direkt != null && !direkt.haus)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(direkt.fremd ? 'Geräte direkt an der Dose sind in einem weiteren Netz' : 'Geräte direkt an der Dose sind im Netz «${direkt.name}»'),
          trailing: TextButton(onPressed: frei ? _insHausnetz : null, child: const Text('Zurück ins Hausnetz')),
        ),
      for (final n in d.netze)
        if (!n.haus && n != direkt)
          if (n.fremd)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(n.name),
              subtitle: const Text('Liegt an dieser Dose an. Wieder hinzufügen kann es danach nur, wem es gehört, oder die Technik.'),
              trailing: TextButton(
                onPressed: frei && n.lage != null ? () => _wegnehmen(lagen, n) : null,
                child: const Text('Wegnehmen'),
              ),
            )
          else
            SwitchListTile(
              key: ValueKey('dose-netz-${n.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text('«${n.name}» an dieser Dose bereitstellen'),
              subtitle: n.lage == null ? null : Text(n.lage == DoseLage.aus ? 'Aus' : 'Ein'),
              value: n.lage == DoseLage.getaggt,
              onChanged: frei
                  ? (an) => _umstellen(doseUmstellen(lagen, n.id, an ? DoseLage.getaggt : DoseLage.aus),
                      danach: an ? '«${n.name}» liegt jetzt an Ihrer Dose an.' : '«${n.name}» liegt nicht mehr an Ihrer Dose an.')
                  : null,
            ),
    ];
  }

  Future<void> _wegnehmen(Map<Object, DoseLage> lagen, DoseNetz n) async {
    final ja = await frage(context, 'Netz von der Dose nehmen?', 'Wieder hinzufügen kann es nur, wem es gehört, oder die Technik.', ja: 'Wegnehmen', gefaehrlich: true);
    if (ja && mounted) await _umstellen(doseUmstellen(lagen, n.id, DoseLage.aus), danach: 'Das Netz liegt nicht mehr an Ihrer Dose an.');
  }

  List<Widget> _experte(BuildContext context, DoseNetze d, bool frei) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final geaendert = d.netze.any((n) => n.lage != null && _entwurf[n.id] != n.lage);
    final ohne = !_entwurf.values.contains(DoseLage.ungetaggt);
    final leer = _entwurf.values.every((l) => l == DoseLage.aus);
    final direkt = d.netze.where((n) => n.lage == DoseLage.ungetaggt).firstOrNull;
    final hinweis = leer
        ? 'Mindestens ein Netz muss an der Dose bleiben.'
        : ohne && !d.ohneUngetaggtMoeglich
            ? 'Ganz ohne ungetaggtes Netz geht an dieser Dose noch nicht. Bitte wählen Sie eines.'
            : null;
    return [
      const SizedBox(height: 8),
      for (final n in d.netze)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: n.lage == null
              ? AngabeText(n.vlan == null ? n.name : '${n.name} (VLAN ${n.vlan})', 'nicht über diese Wahl eingestellt')
              : DropdownButtonFormField<DoseLage>(
                  // neu aufbauen, wenn der Entwurf von aussen wechselt (höchstens ein ungetaggtes Netz)
                  key: ValueKey('dose-lage-${n.id}-${_entwurf[n.id]?.name}'),
                  initialValue: _entwurf[n.id],
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: n.vlan == null ? n.name : '${n.name} (VLAN ${n.vlan})',
                    helperText: _entwurf[n.id] == DoseLage.ungetaggt && !n.adressen && !n.fremd ? 'In diesem Netz vergibt der Rosenweg keine Adressen.' : null,
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    for (final l in DoseLage.values)
                      // Ein fremdes Netz darf man lassen oder wegnehmen, sonst nichts (der Server lehnt es ab)
                      if (!n.fremd || widget.technik || l == n.lage || l == DoseLage.aus) DropdownMenuItem(value: l, child: Text(l.text, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: frei ? (l) => setState(() => _entwurf = doseUmstellen(_entwurf, n.id, l ?? DoseLage.aus)) : null,
                ),
        ),
      if (hinweis != null && geaendert) Text(hinweis, style: t.bodySmall?.copyWith(color: f.error)),
      Wrap(spacing: 8, runSpacing: 4, children: [
        FilledButton.tonal(
          onPressed: frei && geaendert && hinweis == null ? () => _umstellen(_entwurf, danach: 'Die Netze an der Dose sind umgestellt.') : null,
          child: const Text('Übernehmen'),
        ),
        if (geaendert) TextButton(onPressed: _arbeitet ? null : () => setState(() => _entwurf = {...d.lagen}), child: const Text('Verwerfen')),
        if (direkt == null || !direkt.haus)
          if (d.netze.any((n) => n.lage != null)) TextButton(onPressed: frei ? _insHausnetz : null, child: const Text('Zurück ins Hausnetz')),
      ]),
    ];
  }
}

/// Name und Zustand in einer Zeile.
class AngabeText extends StatelessWidget {
  const AngabeText(this.name, this.wert, {super.key});
  final String name;
  final String wert;

  @override
  Widget build(BuildContext context) => Text.rich(TextSpan(children: [
        TextSpan(text: name),
        TextSpan(text: '  $wert', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]));
}

/// «Geräte ohne feste Adresse»: dürfen an die Dose, brauchen aber keine Adresse im Hausnetz (zum
/// Beispiel Geräte, die nur in einem eigenen Netz leben). Der erste Eintrag schaltet die Sperre ein.
class DoseGeraeteTeil extends StatefulWidget {
  const DoseGeraeteTeil({super.key, required this.api, required this.anschluss, this.technik = false, this.stand});
  final IspApi api;
  final int anschluss;
  final bool technik;
  final Object? stand;

  @override
  State<DoseGeraeteTeil> createState() => _DoseGeraeteTeilState();
}

class _DoseGeraeteTeilState extends State<DoseGeraeteTeil> {
  DoseGeraete? _d;
  bool _ladefehler = false;
  bool _arbeitet = false;
  String? _fehler;
  int _lauf = 0;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  @override
  void didUpdateWidget(DoseGeraeteTeil alt) {
    super.didUpdateWidget(alt);
    if (alt.anschluss != widget.anschluss || !identical(alt.stand, widget.stand)) _laden();
  }

  Future<void> _laden() async {
    final lauf = ++_lauf;
    try {
      final d = await widget.api.doseGeraete(widget.anschluss, technik: widget.technik);
      if (!mounted || lauf != _lauf) return;
      setState(() {
        _d = d;
        _ladefehler = false;
      });
    } catch (e) {
      if (mounted && lauf == _lauf) setState(() => _ladefehler = _d == null);
    }
  }

  Future<T> _senden<T>(Future<T> Function() aktion) => widget.technik ? tkSenden(context, aktion) : aktion();

  Future<void> _eintragen(DoseGeraete d) async {
    Future<DoseMeldung> senden(String mac, String bez) =>
        _senden(() => widget.api.doseGeraetEintragen(widget.anschluss, mac: mac, bezeichnung: bez, technik: widget.technik));
    Widget dialog(BuildContext _) => DoseGeraetDialog(erstes: d.eingetragen == 0, technik: widget.technik, senden: senden);
    final m = widget.technik ? await tkDialog<DoseMeldung>(context: context, builder: dialog) : await showDialog<DoseMeldung>(context: context, builder: dialog);
    if (m == null || !mounted) return;
    setState(() => _fehler = null);
    await _laden();
    if (mounted) await zeigeDoseMeldung(context, 'Das Gerät ist eingetragen und darf an die Netzwerkdose.', m);
  }

  Future<void> _entfernen(DoseGeraete d, DoseGeraet g) async {
    final ja = await frage(
        context,
        'Gerät entfernen?',
        '${g.bezeichnung} (${g.mac}) darf danach nicht mehr an die Netzwerkdose.'
            '${d.eingetragen <= 1 ? '\n\nEs ist das letzte eingetragene Gerät: Die Dose lässt danach wieder jedes Gerät zu.' : ''}',
        ja: Tun.geraetEntfernen,
        gefaehrlich: true);
    if (!ja || !mounted) return;
    setState(() {
      _arbeitet = true;
      _fehler = null;
    });
    try {
      final m = await _senden(() => widget.api.doseGeraetEntfernen(widget.anschluss, g.id, technik: widget.technik));
      await _laden();
      if (mounted) await zeigeDoseMeldung(context, 'Das Gerät ist entfernt.', m);
    } catch (e) {
      if (mounted) setState(() => _fehler = fehlerSatz(e).satz);
    } finally {
      if (mounted) setState(() => _arbeitet = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final grau = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    if (_ladefehler) {
      return Row(children: [
        Expanded(child: Text('Die Geräte ohne feste Adresse liessen sich nicht laden.', style: grau)),
        TextButton(onPressed: _laden, child: const Text('Nochmals')),
      ]);
    }
    if (d == null) return const SizedBox.shrink();
    return ExpansionTile(
      key: ValueKey('dose-geraete-${widget.anschluss}'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      initiallyExpanded: d.geraete.isNotEmpty,
      title: const Text(Wort.geraeteOhneAdresse),
      subtitle: Text(d.eingetragen == 0
          ? 'Kein Gerät eingetragen: Die Dose lässt jedes Gerät zu.'
          : 'Die Dose lässt nur eingetragene Geräte zu (${d.eingetragen} von höchstens ${d.hoechstens}).'),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_arbeitet) const LinearProgressIndicator(),
        Text('Für Geräte, die an die Dose dürfen, aber keine feste Adresse im Hausnetz brauchen – zum Beispiel Geräte, die nur in einem eigenen Netz laufen.', style: grau),
        for (final g in d.geraete)
          Row(key: ValueKey('dose-geraet-${g.id}'), children: [
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: g.bezeichnung),
                TextSpan(text: '  ${g.mac}', style: TextStyle(fontFamily: 'monospace', color: f.onSurfaceVariant)),
              ])),
            ),
            TextButton(onPressed: _arbeitet ? null : () => _entfernen(d, g), child: const Text(Tun.geraetEntfernen)),
          ]),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          onPressed: _arbeitet || d.voll ? null : () => _eintragen(d),
          icon: const Icon(Icons.add),
          label: const Text('Gerät ohne feste Adresse eintragen'),
        ),
        if (d.voll) Text('Mehr als ${d.hoechstens} Geräte gehen an einer Dose nicht.', style: grau),
        if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: f.error))),
      ],
    );
  }
}

/// Dialog «Gerät ohne feste Adresse eintragen». [erstes]: noch kein Gerät an der Dose eingetragen,
/// der Eintrag schaltet die Sperre ein. Ergebnis: was der Server dazu sagt; null = abgebrochen.
class DoseGeraetDialog extends StatefulWidget {
  const DoseGeraetDialog({super.key, required this.erstes, required this.senden, this.technik = false});
  final bool erstes;
  final bool technik;
  final Future<DoseMeldung> Function(String mac, String bezeichnung) senden;

  @override
  State<DoseGeraetDialog> createState() => _DoseGeraetDialogState();
}

class _DoseGeraetDialogState extends State<DoseGeraetDialog> {
  final _mac = TextEditingController();
  final _bez = TextEditingController();
  String? _macFehler;
  String? _bezFehler;
  String? _fehler;
  bool _arbeitet = false;

  @override
  void dispose() {
    _mac.dispose();
    _bez.dispose();
    super.dispose();
  }

  Future<void> _los() async {
    final bez = _bez.text.trim();
    setState(() {
      _macFehler = macFehler(_mac.text);
      _bezFehler = bezeichnungFehler(bez);
      _fehler = null;
    });
    if (_macFehler != null || _bezFehler != null || _arbeitet) return;
    setState(() => _arbeitet = true);
    try {
      final m = await widget.senden(macNormal(_mac.text)!, bez);
      if (mounted) Navigator.pop(context, m);
    } catch (e) {
      if (mounted) {
        setState(() {
          _arbeitet = false;
          _fehler = fehlerSatz(e).satz;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text(Tun.geraetEintragen),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (widget.erstes) ...[
            const Hinweis(
                'Das ist das erste Gerät an dieser Dose. Damit schalten Sie die Sperre ein: Ab dann lässt die Dose nur noch eingetragene Geräte zu. '
                'Tragen Sie danach auch alle anderen Geräte ein, die an der Dose hängen.',
                art: HinweisArt.warnung),
            const SizedBox(height: 12),
          ],
          TextField(
            key: const ValueKey('dose-geraet-mac'),
            controller: _mac,
            autofocus: true,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'MAC-Adresse des Geräts',
              hintText: '94:2a:6f:1c:3b:af',
              helperText: 'Steht auf dem Gerät (Aufkleber) oder in seinen Netzwerk-Einstellungen.',
              helperMaxLines: 2,
              errorText: _macFehler,
              errorMaxLines: 3,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('dose-geraet-bezeichnung'),
            controller: _bez,
            maxLength: 80,
            decoration: InputDecoration(labelText: 'Bezeichnung', hintText: 'z. B. Messgerät Werkstatt', errorText: _bezFehler, border: const OutlineInputBorder()),
            onSubmitted: (_) => _los(),
          ),
          if (!widget.technik)
            Text('Das Gerät muss zu Ihrer Wohnung gehören und per Kabel an Ihrer Netzwerkdose hängen.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: f.onSurfaceVariant)),
          if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: f.error))),
        ]),
      ),
      actions: [
        TextButton(onPressed: _arbeitet ? null : () => Navigator.pop(context), child: const Text(Tun.abbrechen)),
        FilledButton(onPressed: _arbeitet ? null : _los, child: Text(_arbeitet ? 'Trage ein …' : 'Eintragen')),
      ],
    );
  }
}
