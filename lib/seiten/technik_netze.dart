// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_technik_netze.dart';
import '../daten_technik_ports.dart' show tkFehlerText;
import '../dienste.dart';
import '../texte.dart';
import 'technik_liste.dart';
import 'technik_senden.dart';
import 'vxlan.dart';

const _rahmen = OutlineInputBorder();
const _fest = TextStyle(fontFamily: 'monospace');

/// Rueckfrage mit den Folgen, dann ausfuehren. true = der Server wurde gefragt (auch bei einem Fehler),
/// der Aufrufer laedt neu; false = abgebrochen.
Future<bool> _netzAktion(
  BuildContext context, {
  required String titel,
  required String zusammenfassung,
  required List<String> folgen,
  required Future<void> Function(String? grund) aktion,
  String? grundLabel,
  required String ja,
  bool gefaehrlich = true,
}) async {
  try {
    final r = await heikleAktion<bool>(context, titel: titel, zusammenfassung: zusammenfassung, folgen: folgen, grundLabel: grundLabel, ja: ja, gefaehrlich: gefaehrlich,
        aktion: (grund) async {
      await aktion(grund);
      return true;
    });
    if (r.abgebrochen) return false;
  } catch (e) {
    if (context.mounted) tkZeigeFehler(context, e);
  }
  return true;
}

/// «Bewilligen» eines eigenen Netzes: der Dialog der Seite (VLAN, Router, Subnetz – vom Server vorbelegt).
/// [router]: die aktiven Router fuer eigene Netze zur Auswahl. Hat der Server gleich eingerichtet, zeigt
/// die Funktion danach das Ergebnis. true = der Server wurde gefragt, der Aufrufer laedt neu. Mit
/// [neuLaden] laedt die Funktion selbst, und zwar bevor das Ergebnis erscheint (so macht es die Seite) –
/// der Aufrufer laedt dann nicht nochmals.
Future<bool> tkNetzBewilligen(BuildContext context, IspApi api, TkNetzAntrag a, {required List<TkRouter> router, Future<void> Function()? neuLaden}) async {
  final r = await tkDialog<Object>(context: context, builder: (_) => _GenehmigenDialog(api: api, antrag: a, router: router));
  if (r == null || !context.mounted) return false;
  await neuLaden?.call();
  if (r is TkProvErgebnis && context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (_) => _ErgebnisDialog(titel: r.ok ? 'Bewilligt und eingerichtet' : 'Bewilligt, Einrichten nur teilweise gelungen', ergebnis: r),
    );
  }
  return true;
}

/// «Ablehnen» eines eigenen Netzes, mit Grund. true = der Server wurde gefragt, der Aufrufer laedt neu.
Future<bool> tkNetzAblehnen(BuildContext context, IspApi api, TkNetzAntrag a) => _netzAktion(context,
    titel: 'Eigenes Netz #${a.id} ablehnen?',
    zusammenfassung: '${a.titel} · von ${a.antragsteller ?? '?'}',
    folgen: const ['Der Antragsteller sieht die Ablehnung und den Grund.', 'Es wird nichts eingerichtet.'],
    grundLabel: 'Grund der Ablehnung (sieht der Antragsteller)',
    ja: Tun.ablehnen,
    aktion: (grund) => api.tkNetzAblehnen(a.id, grund ?? ''));

/// Farbe des Stands in der Tabelle – dieselbe wie in der Karte.
StatusArt _standArt(String status) => switch (status) { 'pending' => StatusArt.warn, 'approved' => StatusArt.info, 'deployed' => StatusArt.gut, _ => StatusArt.schlecht };

/// Reiter «Netzwerk-Anträge» der Technik: Antraege auf eigene Netze und VLANs genehmigen (mit
/// VLAN, Router, Subnetz), ablehnen, provisionieren, von Hand als eingerichtet markieren,
/// Mitnutzer und Router aendern, das WLAN-Passwort eines fremden Netzes ansehen (wird protokolliert).
/// Netzwerk-ANTRAEGE – mit ANSCHLUESSEN hat das nichts zu tun.
class TkNetzSeite extends StatefulWidget {
  const TkNetzSeite({super.key, required this.api, required this.dienste, required this.fehlerAnzeige, this.offen});
  final IspApi api;
  final Dienste dienste;
  final Widget Function(Object fehler, VoidCallback nochmals) fehlerAnzeige;
  final ValueChanged<int>? offen;

  @override
  State<TkNetzSeite> createState() => _TkNetzSeiteState();
}

class _TkNetzSeiteState extends State<TkNetzSeite> {
  List<TkNetzAntrag>? _antraege;
  List<TkRouter> _router = const [];
  bool _routerFehler = false;
  Object? _fehler;

  /// Angesehene WLAN-Passwoerter: nur solange die Seite offen ist, nie gespeichert.
  final _passwort = <int, String>{};

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final a = await widget.api.tkNetzAntraege();
      // Die Router braucht es nur fuer die Auswahl: ohne sie bleibt die Liste benutzbar.
      var router = const <TkRouter>[];
      var routerFehler = false;
      try {
        router = await widget.api.tkRouter();
      } catch (_) {
        routerFehler = true;
      }
      if (!mounted) return;
      setState(() {
        _antraege = a;
        _router = router;
        _routerFehler = routerFehler;
        _passwort.removeWhere((id, _) => !a.any((x) => x.id == id && x.hatWlanPasswort));
      });
      widget.offen?.call(a.where((x) => x.offen).length);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  List<TkRouter> get _aktive => [for (final r in _router) if (r.aktiv) r];

  /// Rueckfrage mit den Folgen, dann ausfuehren; danach in jedem Fall neu laden.
  Future<void> _aktion({
    required String titel,
    required String zusammenfassung,
    required List<String> folgen,
    required Future<void> Function(String? grund) aktion,
    String? grundLabel,
    required String ja,
    bool gefaehrlich = true,
  }) async {
    final gefragt = await _netzAktion(context, titel: titel, zusammenfassung: zusammenfassung, folgen: folgen, aktion: aktion, grundLabel: grundLabel, ja: ja, gefaehrlich: gefaehrlich);
    if (gefragt && mounted) await _laden();
  }

  Future<void> _genehmigen(TkNetzAntrag a) => tkNetzBewilligen(context, widget.api, a, router: _aktive, neuLaden: _laden);

  Future<void> _ablehnen(TkNetzAntrag a) async {
    if (await tkNetzAblehnen(context, widget.api, a) && mounted) await _laden();
  }

  Future<void> _deployed(TkNetzAntrag a) => _aktion(
      titel: 'Antrag #${a.id} von Hand als eingerichtet markieren?',
      zusammenfassung: '${a.titel} · VLAN ${a.vlan ?? '?'}',
      folgen: const ['Der Antrag gilt danach als «${Stand.laeuftKurz}».', 'Am Netz wird dabei nichts umgestellt – das muss schon von Hand geschehen sein.'],
      ja: 'Markieren',
      gefaehrlich: false,
      aktion: (_) => widget.api.tkNetzDeployed(a.id));

  Future<void> _mitnutzer(TkNetzAntrag a) async {
    final ok = await tkDialog<bool>(context: context, builder: (_) => _MitnutzerDialog(api: widget.api, antrag: a));
    if (ok != null && mounted) await _laden();
  }

  Future<void> _routerZuweisen(TkNetzAntrag a) async {
    if (_router.isEmpty) {
      zeigeMeldung(context, _routerFehler ? 'Die Liste der Router für eigene Netze (Usernetz-Router) lässt sich nicht laden.' : 'Es gibt noch keinen Router für eigene Netze (Usernetz-Router). Bitte zuerst einen Router erfassen.', fehler: true);
      return;
    }
    final ok = await tkDialog<bool>(context: context, builder: (_) => _RouterDialog(api: widget.api, antrag: a, router: _aktive));
    if (ok != null && mounted) await _laden();
  }

  Future<void> _provisionieren(TkNetzAntrag a) async {
    await tkDialog<void>(context: context, builder: (_) => _ProvDialog(api: widget.api, antrag: a));
    if (mounted) await _laden();
  }

  /// Ausdruecklicher Tipp: erst dann holt die App das Passwort (der Server protokolliert das).
  Future<void> _passwortZeigen(TkNetzAntrag a) async {
    try {
      final pw = await tkSenden(context, () => widget.api.tkNetzWlanPasswort(a.id));
      if (mounted) setState(() => _passwort[a.id] = pw);
    } catch (e) {
      if (mounted) tkZeigeFehler(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return widget.fehlerAnzeige(_fehler!, _laden);
    final liste = _antraege;
    if (liste == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        if (_routerFehler) const Hinweis('Die Liste der Router für eigene Netze (Usernetz-Router) lässt sich nicht laden. Sie können darum gerade keinen Router wählen.', art: HinweisArt.warnung),
        TkListe<TkNetzAntrag>(
          name: 'netz',
          eintraege: liste,
          schluessel: (a) => a.id,
          leerText: 'Keine offenen Anträge für eigene Netze.',
          suchText: (a) => '#${a.id} ${a.titel} ${a.antragsteller ?? ''} ${a.mitnutzer.join(' ')} ${a.wohnung ?? ''} STWEG ${a.stweg ?? ''} ${a.zweck} '
              '${a.subnet ? 'SUBNET' : 'VLAN'} ${a.mitWlan ? 'WLAN' : ''} VLAN ${a.vlan ?? ''} ${a.subnetV4 ?? ''} ${a.dhcpGateway ?? ''} '
              '${a.routerBezeichnung ?? ''} ${a.vxlanText ?? ''} ${a.vrfName ?? ''} ${a.notizen ?? ''} ${Stand.von(a.status, kurz: true)} ${Stand.von(a.status)}',
          filter: [
            TkListenFilter(id: 'offen', titel: 'Braucht die Technik', passt: (a) => a.offen || a.genehmigt),
            TkListenFilter(id: 'laeuft', titel: Stand.laeuft, passt: (a) => a.status == 'deployed'),
            TkListenFilter(id: 'abgelehnt', titel: Stand.abgelehnt, passt: (a) => a.status == 'rejected'),
          ],
          spalten: [
            ListenSpalte(id: 'nr', titel: 'Nr.', text: (a) => '${a.id}', breite: 56, sortierbar: true),
            ListenSpalte(id: 'name', titel: 'Name', text: (a) => a.titel, flex: 2, sortierbar: true),
            ListenSpalte(id: 'wer', titel: 'Von', text: (a) => a.antragsteller ?? '', flex: 4, sortierbar: true),
            ListenSpalte(id: 'wohnung', titel: Wort.wohnung, text: (a) => a.wohnung ?? '', flex: 2, sortierbar: true),
            ListenSpalte(id: 'vlan', titel: 'VLAN-ID', text: (a) => a.vlan?.toString() ?? '', breite: 64, sortierbar: true),
            ListenSpalte(id: 'subnet', titel: 'Subnet', text: (a) => a.subnetV4 ?? '', flex: 4),
            ListenSpalte(id: 'stand', titel: 'Stand', breite: 96, sortierbar: true, text: (a) => Stand.von(a.status, kurz: true), zelle: (_, a) => Align(alignment: Alignment.centerLeft, child: StatusSchild(Stand.von(a.status, kurz: true), art: _standArt(a.status)))),
          ],
          karte: (context, a) => _karte(a, t, f),
        ),
        // wie im Web unter den Antraegen: VXLANs als direkte Eintraege der Technik, ohne Antrag
        const SizedBox(height: 24),
        VxlanSeite(api: widget.api, technik: true, eingebettet: true, fehlerAnzeige: widget.fehlerAnzeige),
      ]),
    );
  }

  Widget _karte(TkNetzAntrag a, TextTheme t, ColorScheme f) {
    final pw = _passwort[a.id];
    return Card(
      key: ValueKey('netz-${a.id}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text('#${a.id} ${a.titel}', style: t.titleSmall)),
            StatusSchild(Stand.von(a.status, kurz: true), art: switch (a.status) { 'pending' => StatusArt.warn, 'approved' => StatusArt.info, 'deployed' => StatusArt.gut, _ => StatusArt.schlecht }),
          ]),
          Text('von ${a.antragsteller ?? '?'}${a.mitnutzer.isNotEmpty ? ' · +${a.mitnutzer.length} Mitnutzer' : ''}', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            StatusSchild(a.subnet ? 'SUBNET' : 'VLAN', art: a.subnet ? StatusArt.info : StatusArt.grau),
            if (a.mitWlan) const StatusSchild('WLAN', art: StatusArt.gut),
            if (a.routerId != null) ...[
              Tooltip(message: 'Client-VLAN ${a.routerClientVlan ?? '?'}, ${a.routerGeraet}', child: StatusSchild('Router: ${a.routerBezeichnung}', art: StatusArt.info)),
              if (a.vxlan) StatusSchild(a.vxlanText ?? 'VXLAN', art: StatusArt.info) else if (a.subnet) StatusSchild(mitFachImmer('${Wort.netzeRedenKurz} ${a.vrfName ?? 'eigene'}', Wort.netzeRedenFach), art: StatusArt.grau),
            ] else if (a.laeuft)
              const StatusSchild('kein Router', art: StatusArt.warn),
          ]),
          const SizedBox(height: 4),
          Text('Zweck: ${a.zweck}', style: t.bodyMedium),
          for (final z in a.angaben) Text(z, style: t.bodySmall),
          if (a.notizen != null) Text('Notizen Technik: ${a.notizen}', style: t.bodySmall),
          if (a.hatWlanPasswort)
            // Wrap statt Row: am Handy rutscht der Knopf unter den Text statt über den Rand
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
              pw == null
                  ? Text('WLAN-Passwort: hinterlegt', style: t.bodySmall)
                  : Geheim(schutz: widget.dienste.schutz, kind: SelectableText(pw, key: ValueKey('netz-pw-${a.id}'), style: _fest)),
              if (pw == null)
                Tooltip(message: 'Wird protokolliert', child: TextButton(onPressed: () => _passwortZeigen(a), child: const Text('Anzeigen (wird protokolliert)')))
              else ...[
                IconButton(
                  tooltip: 'Kopieren',
                  icon: const Icon(Icons.copy, size: 18),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: pw));
                    if (mounted) zeigeMeldung(context, 'Passwort kopiert.');
                  },
                ),
                TextButton(onPressed: () => setState(() => _passwort.remove(a.id)), child: const Text('Verbergen')),
              ],
            ]),
          if (a.ablehnungGrund != null) Text('Ablehnung: ${a.ablehnungGrund}', style: t.bodySmall?.copyWith(color: f.error)),
          if (a.mitnutzer.isNotEmpty) Text('Mitnutzer: ${a.mitnutzer.join(', ')}', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
              if (a.offen) ...[
                TextButton(onPressed: () => _genehmigen(a), child: const Text(Tun.bewilligen)),
                TextButton(onPressed: () => _ablehnen(a), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.ablehnen)),
              ],
              if (a.laeuft) Tooltip(message: 'UniFi-Netz, WLAN-Passwort und Router einrichten', child: TextButton(onPressed: () => _provisionieren(a), child: const Text('Einrichten'))),
              if (a.genehmigt) Tooltip(message: 'Von Hand als eingerichtet markieren', child: TextButton(onPressed: () => _deployed(a), child: const Text('Von Hand eingerichtet'))),
              if (a.offen || a.genehmigt) TextButton(onPressed: () => _routerZuweisen(a), child: const Text('Router zuweisen …')),
              TextButton(onPressed: () => _mitnutzer(a), child: const Text('Mitnutzer')),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Schritte und Fehler einer Provisionierung, dazu das Script fuer den Router-CT (erst auf Tipp).
class _ErgebnisBlock extends StatelessWidget {
  const _ErgebnisBlock({required this.ergebnis});
  final TkProvErgebnis ergebnis;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final e = ergebnis;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final s in e.schritte) Text(s, style: t.bodySmall?.copyWith(color: s.startsWith('ok:') ? RosenwegFarben.gut : f.error)),
      for (final s in e.fehler) Text(s, style: t.bodySmall?.copyWith(color: f.error)),
      if (e.hatWlanPasswort) Text('WLAN-Passwort ist gesetzt – in der Liste über «Anzeigen» (wird protokolliert).', style: t.bodySmall),
      if (e.script != null) _Script(script: e.script!),
    ]);
  }
}

/// Script fuer den Router-CT: zugeklappt, bis jemand es ausdruecklich oeffnet.
class _Script extends StatelessWidget {
  const _Script({required this.script});
  final String script;

  @override
  Widget build(BuildContext context) => ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('Router-CT: Script (von Hand auf dem PVE-Host ausführen)', style: Theme.of(context).textTheme.bodySmall),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: SelectableText(script, style: _fest.merge(Theme.of(context).textTheme.bodySmall)),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('In die Zwischenablage'),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: script));
                if (context.mounted) zeigeMeldung(context, 'Script kopiert.');
              },
            ),
          ),
        ],
      );
}

class _ErgebnisDialog extends StatelessWidget {
  const _ErgebnisDialog({required this.titel, required this.ergebnis});
  final String titel;
  final TkProvErgebnis ergebnis;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(titel),
        content: SizedBox(width: 520, child: SingleChildScrollView(child: _ErgebnisBlock(ergebnis: ergebnis))),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text(Tun.schliessen))],
      );
}

/// «Genehmigen»: VLAN, Router und Subnetz sind vom Server vorbelegt. Ein Netz mit Router richtet der
/// Server beim Genehmigen gleich ein. Ergebnis: [TkProvErgebnis] (eingerichtet), true (nur genehmigt),
/// false (der Server hat geantwortet, aber nichts geaendert).
class _GenehmigenDialog extends StatefulWidget {
  const _GenehmigenDialog({required this.api, required this.antrag, required this.router});
  final IspApi api;
  final TkNetzAntrag antrag;
  final List<TkRouter> router;

  @override
  State<_GenehmigenDialog> createState() => _GenehmigenDialogState();
}

class _GenehmigenDialogState extends State<_GenehmigenDialog> {
  TkNetzVorschau? _vorschau;
  final _vlan = TextEditingController();
  final _subnet = TextEditingController();
  final _gw = TextEditingController();
  final _von = TextEditingController();
  final _bis = TextEditingController();
  final _notizen = TextEditingController();
  int? _router;
  bool _arbeitet = false;
  bool _gesendet = false;
  String? _fehler;

  @override
  void initState() {
    super.initState();
    final a = widget.antrag;
    // Ohne Vorschau geht es auch: dann stehen nur die Angaben aus dem Antrag da (wie im Web).
    widget.api.tkNetzVorschau(a.id).catchError((Object _) => const TkNetzVorschau()).then((v) {
      if (!mounted) return;
      final router = v.routerId ?? a.routerId;
      setState(() {
        _vorschau = v;
        _router = widget.router.any((r) => r.id == router) ? router : null;
      });
      _vlan.text = '${v.vlan ?? a.vlan ?? ''}';
      _subnet.text = v.cidr ?? a.subnetV4 ?? '';
      _gw.text = v.gateway ?? a.dhcpGateway ?? '';
      _von.text = v.dhcpVon ?? a.dhcpVon ?? '';
      _bis.text = v.dhcpBis ?? a.dhcpBis ?? '';
      _notizen.text = a.notizen ?? '';
    });
  }

  @override
  void dispose() {
    for (final c in [_vlan, _subnet, _gw, _von, _bis, _notizen]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _leer(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  /// Was beim Genehmigen geschieht, in den Worten des Webs.
  String get _wirkung {
    final a = widget.antrag;
    if (a.vxlan) return 'UniFi-Netz, WLAN-Passwort und die Brücke ins ${a.vxlanText ?? 'VXLAN'} werden eingerichtet – den Router gibt das VXLAN vor.';
    if (a.subnet) return 'UniFi-Netz, WLAN-Passwort und Router werden beim Bewilligen automatisch eingerichtet, sobald alle Angaben da sind.';
    return 'Nur VLAN: Es wird nur die VLAN-ID reserviert; Routing und DHCP macht der Antragsteller selbst.';
  }

  Future<void> _senden() async {
    final a = widget.antrag;
    final vlan = int.tryParse(_vlan.text.trim());
    if (vlan == null || vlan < 1 || vlan > 4094) {
      setState(() => _fehler = 'VLAN-ID ist Pflicht (1 bis 4094).');
      return;
    }
    final felder = <String, dynamic>{
      'vlan_id': vlan,
      'subnet_v4': _leer(_subnet),
      'notizen_technik': _leer(_notizen),
      'assigned_router_id': _router,
      'dhcp_gateway': a.subnet ? _leer(_gw) : null,
      'dhcp_range_from': a.subnet ? _leer(_von) : null,
      'dhcp_range_to': a.subnet ? _leer(_bis) : null,
    };
    final ja = await frageHeikel(context,
        titel: 'Eigenes Netz #${a.id} bewilligen?',
        zusammenfassung: '${a.titel} · VLAN $vlan${_leer(_subnet) != null ? ' · ${_leer(_subnet)}' : ''}',
        folgen: [_wirkung, 'Der Antragsteller sieht das Netz danach als bewilligt.'],
        ja: Tun.bewilligen,
        gefaehrlich: false);
    if (ja == null || !mounted) return;
    setState(() {
      _arbeitet = true;
      _fehler = null;
    });
    try {
      final r = await tkSenden(context, () => widget.api.tkNetzGenehmigen(a.id, felder));
      final hinweis = r.hinweis;
      if (hinweis != null && mounted) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Bewilligt, aber bitte prüfen'),
            content: Text(hinweis),
            actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Verstanden'))],
          ),
        );
      }
      if (mounted) Navigator.of(context).pop<Object>(r.ergebnis ?? true);
    } on BestaetigungPerEmail catch (e) {
      if (!mounted) return;
      await zeigeEmailBestaetigung(context, e);
      if (mounted) Navigator.of(context).pop<Object>(false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _arbeitet = false;
          _gesendet = true;
          _fehler = tkFehlerText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.antrag;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final v = _vorschau;
    final stern = a.subnet ? ' *' : ' (optional)';
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      title: Text('Antrag #${a.id} bewilligen'),
      content: SizedBox(
        width: 480,
        child: v == null
            ? const SizedBox(height: 120, child: LadeAnzeige())
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const SizedBox(height: 4),
                  TextField(
                    key: const ValueKey('ap-vlan'),
                    controller: _vlan,
                    keyboardType: TextInputType.number,
                    style: _fest,
                    decoration: InputDecoration(labelText: 'VLAN-ID *', helperText: 'Schema <HausNr><NN> — Vorschlag: ${v.vlan ?? '?'}', border: _rahmen),
                  ),
                  if (v.hinweis != null) Padding(padding: const EdgeInsets.only(top: 8), child: Hinweis(v.hinweis!, art: HinweisArt.warnung)),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int?>(
                    key: const ValueKey('ap-router'),
                    initialValue: _router,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: 'Router für das eigene Netz (Usernetz-Router)$stern', border: _rahmen),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('— kein Router (nur VLAN) —')),
                      for (final r in widget.router) DropdownMenuItem<int?>(value: r.id, child: Text(r.titel, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: _arbeitet ? null : (r) => setState(() => _router = r),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('ap-subnet'),
                    controller: _subnet,
                    autocorrect: false,
                    style: _fest,
                    decoration: InputDecoration(
                      labelText: 'Subnet (CIDR)$stern',
                      hintText: 'z. B. 192.168.99.16/28',
                      helperText: a.subnet ? 'Pool und Grösse (${a.groesse ?? 'auto /28'}) wurden vorbelegt.' : 'Nur VLAN: Routing und DHCP macht der Antragsteller selbst. Subnet optional.',
                      helperMaxLines: 2,
                      border: _rahmen,
                    ),
                  ),
                  if (v.fehler != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Subnet-Zuteilung: ${v.fehler}', style: t.bodySmall?.copyWith(color: f.error))),
                  if (a.subnet) ...[
                    const SizedBox(height: 12),
                    FormularRaster(spalten: 3, children: [
                      TextField(key: const ValueKey('ap-gw'), controller: _gw, autocorrect: false, style: _fest, decoration: const InputDecoration(labelText: 'DHCP-Gateway', border: _rahmen)),
                      TextField(key: const ValueKey('ap-von'), controller: _von, autocorrect: false, style: _fest, decoration: const InputDecoration(labelText: 'DHCP von', border: _rahmen)),
                      TextField(key: const ValueKey('ap-bis'), controller: _bis, autocorrect: false, style: _fest, decoration: const InputDecoration(labelText: 'DHCP bis', border: _rahmen)),
                    ]),
                  ],
                  const SizedBox(height: 12),
                  TextField(key: const ValueKey('ap-notizen'), controller: _notizen, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Notizen Technik', border: _rahmen)),
                  const SizedBox(height: 8),
                  Text(_wirkung, style: t.bodySmall?.copyWith(color: a.subnet || a.vxlan ? RosenwegFarben.gut : f.onSurfaceVariant)),
                  if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: f.error))),
                ]),
              ),
      ),
      actions: [
        TextButton(onPressed: _arbeitet ? null : () => Navigator.of(context).pop<Object>(_gesendet ? false : null), child: const Text(Tun.abbrechen)),
        FilledButton(onPressed: _arbeitet || v == null ? null : _senden, child: Text(_arbeitet ? 'Richte ein …' : (a.subnet ? 'Bewilligen & einrichten' : Tun.bewilligen))),
      ],
    );
  }
}

/// «Mitnutzer»: E-Mail-Adressen, durch Komma getrennt. true = gespeichert, false = Server hat geantwortet, nichts geaendert.
class _MitnutzerDialog extends StatefulWidget {
  const _MitnutzerDialog({required this.api, required this.antrag});
  final IspApi api;
  final TkNetzAntrag antrag;

  @override
  State<_MitnutzerDialog> createState() => _MitnutzerDialogState();
}

class _MitnutzerDialogState extends State<_MitnutzerDialog> {
  late final _feld = TextEditingController(text: widget.antrag.mitnutzer.join(', '));
  bool _arbeitet = false;
  bool _gesendet = false;
  String? _fehler;

  @override
  void dispose() {
    _feld.dispose();
    super.dispose();
  }

  Future<void> _senden() async {
    final liste = [for (final s in _feld.text.split(RegExp(r'[,;\s]+'))) if (s.trim().isNotEmpty) s.trim()];
    setState(() {
      _arbeitet = true;
      _fehler = null;
    });
    try {
      await tkSenden(context, () => widget.api.tkNetzMitnutzer(widget.antrag.id, liste));
      if (mounted) Navigator.of(context).pop(true);
    } on BestaetigungPerEmail catch (e) {
      if (!mounted) return;
      await zeigeEmailBestaetigung(context, e);
      if (mounted) Navigator.of(context).pop(false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _arbeitet = false;
          _gesendet = true;
          _fehler = tkFehlerText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.antrag;
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text('Mitnutzer von Antrag #${a.id}'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${a.titel} · von ${a.antragsteller ?? '?'}', style: t.bodySmall),
            const SizedBox(height: 4),
            Text('Mitnutzer sehen das Netz samt WLAN-Passwort und können es zurückziehen. Wer hier gelöscht wird, verliert diesen Zugriff sofort.', style: t.bodySmall),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('netz-mitnutzer'),
              controller: _feld,
              autocorrect: false,
              keyboardType: TextInputType.emailAddress,
              minLines: 1,
              maxLines: 4,
              enabled: !_arbeitet,
              decoration: const InputDecoration(labelText: 'E-Mail-Adressen (durch Komma getrennt)', border: _rahmen),
            ),
            if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _arbeitet ? null : () => Navigator.of(context).pop(_gesendet ? false : null), child: const Text(Tun.abbrechen)),
        FilledButton(onPressed: _arbeitet ? null : _senden, child: Text(_arbeitet ? 'Speichere …' : 'Mitnutzer speichern')),
      ],
    );
  }
}

/// «Router zuweisen …» vor dem Einrichten. true = gespeichert.
class _RouterDialog extends StatefulWidget {
  const _RouterDialog({required this.api, required this.antrag, required this.router});
  final IspApi api;
  final TkNetzAntrag antrag;
  final List<TkRouter> router;

  @override
  State<_RouterDialog> createState() => _RouterDialogState();
}

class _RouterDialogState extends State<_RouterDialog> {
  late int? _router = widget.router.any((r) => r.id == widget.antrag.routerId) ? widget.antrag.routerId : null;
  bool _arbeitet = false;
  bool _gesendet = false;
  String? _fehler;

  Future<void> _senden() async {
    setState(() {
      _arbeitet = true;
      _fehler = null;
    });
    try {
      await tkSenden(context, () => widget.api.tkNetzRouter(widget.antrag.id, _router));
      if (mounted) Navigator.of(context).pop(true);
    } on BestaetigungPerEmail catch (e) {
      if (!mounted) return;
      await zeigeEmailBestaetigung(context, e);
      if (mounted) Navigator.of(context).pop(false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _arbeitet = false;
          _gesendet = true;
          _fehler = tkFehlerText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.antrag;
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text('Router für Antrag #${a.id}'),
      content: SizedBox(
        width: 480,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${a.titel} · von ${a.antragsteller ?? '?'}', style: t.bodySmall),
          const SizedBox(height: 4),
          Text('Hier merken Sie nur vor, welcher Router es sein soll. Eingerichtet wird er erst beim Bewilligen oder über «Einrichten».', style: t.bodySmall),
          const SizedBox(height: 12),
          DropdownButtonFormField<int?>(
            key: const ValueKey('netz-router'),
            initialValue: _router,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Router für das eigene Netz (Usernetz-Router)', border: _rahmen),
            items: [
              const DropdownMenuItem<int?>(value: null, child: Text('— kein Router —')),
              for (final r in widget.router) DropdownMenuItem<int?>(value: r.id, child: Text(r.titel, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: _arbeitet ? null : (r) => setState(() => _router = r),
          ),
          if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        ]),
      ),
      actions: [
        TextButton(onPressed: _arbeitet ? null : () => Navigator.of(context).pop(_gesendet ? false : null), child: const Text(Tun.abbrechen)),
        FilledButton(onPressed: _arbeitet ? null : _senden, child: Text(_arbeitet ? 'Speichere …' : 'Zuweisen')),
      ],
    );
  }
}

/// «Provisionieren»: zeigt zuerst den Plan des Servers (was angelegt wuerde, was fehlt); erst der
/// ausdrueckliche Knopf richtet UniFi-Netz, WLAN-Passwort und Router ein. Das Ergebnis steht danach hier.
class _ProvDialog extends StatefulWidget {
  const _ProvDialog({required this.api, required this.antrag});
  final IspApi api;
  final TkNetzAntrag antrag;

  @override
  State<_ProvDialog> createState() => _ProvDialogState();
}

class _ProvDialogState extends State<_ProvDialog> {
  TkProvPlan? _plan;
  TkProvErgebnis? _ergebnis;
  bool _arbeitet = false;
  String? _fehler;

  @override
  void initState() {
    super.initState();
    _planLaden();
  }

  Future<void> _planLaden() async {
    try {
      final p = await widget.api.tkProvPlan(widget.antrag.id);
      if (mounted) setState(() => _plan = p);
    } catch (e) {
      if (mounted) setState(() => _fehler = 'Der Plan liess sich nicht laden (${tkFehlerText(e)}).');
    }
  }

  Future<void> _laufen() async {
    setState(() {
      _arbeitet = true;
      _fehler = null;
    });
    try {
      final r = await tkSenden(context, () => widget.api.tkProvisionieren(widget.antrag.id));
      if (mounted) {
        setState(() {
          _arbeitet = false;
          _ergebnis = r;
        });
      }
    } on BestaetigungPerEmail catch (e) {
      if (!mounted) return;
      await zeigeEmailBestaetigung(context, e);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _arbeitet = false;
          _fehler = tkFehlerText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.antrag;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final p = _plan;
    final e = _ergebnis;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      title: Text('Antrag #${a.id} einrichten'),
      content: SizedBox(
        width: 520,
        child: p == null
            ? (_fehler != null ? Text(_fehler!, style: TextStyle(color: f.error)) : const SizedBox(height: 120, child: LadeAnzeige()))
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${a.titel} · VLAN ${a.vlan ?? '?'}${a.subnetV4 != null ? ' · ${a.subnetV4}' : ''}', style: t.bodySmall),
                  const SizedBox(height: 8),
                  if (p.hindernisse.isEmpty)
                    const Hinweis('Alle Voraussetzungen erfüllt.', art: HinweisArt.gut)
                  else ...[
                    Text('Voraussetzungen fehlen:', style: t.labelLarge?.copyWith(color: f.error)),
                    for (final h in p.hindernisse) Text('• $h', style: t.bodySmall?.copyWith(color: f.error)),
                  ],
                  const SizedBox(height: 8),
                  Text('UniFi-Netz: ${p.unifiText}', style: t.bodySmall),
                  Text('WLAN-Passwort (PPSK): ${p.ppskText}', style: t.bodySmall),
                  Text('Router: ${p.router ?? '— kein Router zugewiesen'}', style: t.bodySmall?.copyWith(color: p.router == null ? RosenwegFarben.warnung : null)),
                  if (e != null) ...[
                    const Divider(height: 20),
                    Text(e.ok ? 'Eingerichtet' : 'Nur teilweise eingerichtet', style: t.labelLarge?.copyWith(color: e.ok ? RosenwegFarben.gut : RosenwegFarben.warnung)),
                    _ErgebnisBlock(ergebnis: e),
                  ] else if (p.script != null)
                    _Script(script: p.script!),
                  if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: f.error))),
                ]),
              ),
      ),
      actions: [
        TextButton(onPressed: _arbeitet ? null : () => Navigator.of(context).pop(), child: const Text(Tun.schliessen)),
        if (p != null && p.hindernisse.isEmpty)
          FilledButton(onPressed: _arbeitet ? null : _laufen, child: Text(_arbeitet ? 'Läuft …' : (e == null ? 'Jetzt einrichten' : 'Erneut laufen lassen'))),
      ],
    );
  }
}
