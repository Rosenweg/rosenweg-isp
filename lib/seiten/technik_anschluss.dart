// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_dose.dart';
import '../daten_technik_anschluss.dart';
import 'anschluss.dart';
import 'dose_netze.dart';
import 'technik_formular.dart';
import 'technik_liste.dart';
import 'technik_senden.dart';
import '../texte.dart';

const _rahmen = OutlineInputBorder();
const _fest = TextStyle(fontFamily: 'monospace');

/// Liste aller Anschluesse mit Soll-Status und Live-Zustand aus UniFi (wie die Tabelle im Web).
class TkAnschlussListe extends StatelessWidget {
  const TkAnschlussListe({super.key, required this.anschluesse, required this.bearbeiten, required this.loeschen});
  final List<TkAnschluss> anschluesse;
  final ValueChanged<TkAnschluss> bearbeiten;
  final ValueChanged<TkAnschluss> loeschen;

  /// Auffaellig: UniFi sieht am Port etwas anderes als das Soll (falsche MAC, keine IP, Switch oder Port fehlt).
  static bool _auffaellig(TkAnschluss s) => s.live != null && s.live!.state != 'ok' && s.live!.state != 'no_device';

  /// Ein Anschluss mit allen Angaben und Knoepfen – in der Liste (schmal) und neben der Tabelle.
  Widget _karte(BuildContext context, TkAnschluss s) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Card(
      key: ValueKey('anschluss-${s.id}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(s.wohnung ?? '?', style: t.titleSmall)),
            Tooltip(message: 'Soll-Status (von Hand)', child: StatusSchild(s.status, art: s.statusArt)),
          ]),
          Text('#${s.id} · STWEG ${s.stweg ?? '?'}', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
          if (s.live != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                StatusSchild(s.live!.text, art: s.live!.art),
                if (s.live!.details.isNotEmpty) Text(s.live!.details, style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
              ]),
            ),
          const SizedBox(height: 4),
          AngabeZeile('Typ', s.typ ?? '—'),
          AngabeZeile('Switch/Port', s.ort),
          AngabeZeile('VLAN', s.vlan?.toString() ?? '—'),
          if (s.bandbreite.isNotEmpty) AngabeZeile('Bandbreite', s.bandbreite),
          AngabeZeile('Eigenleistung', s.eigenleistung == null || s.eigenleistung == 0 ? '—' : 'CHF ${s.eigenleistung!.toStringAsFixed(2)}'),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(spacing: 4, alignment: WrapAlignment.end, children: [
              TextButton(onPressed: () => bearbeiten(s), child: const Text('Bearbeiten')),
              TextButton(onPressed: () => loeschen(s), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.loeschen)),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => TkListe<TkAnschluss>(
        name: 'anschluss',
        eintraege: anschluesse,
        schluessel: (s) => s.id ?? 0,
        leerText: 'Noch keine Anschlüsse erfasst.',
        suchText: (s) => '#${s.id} ${s.wohnung ?? ''} STWEG ${s.stweg ?? ''} ${s.typ ?? ''} ${s.ort} VLAN ${s.vlan ?? ''} ${s.mac ?? ''} ${s.fixeIp ?? ''} '
            '${s.live?.text ?? ''} ${s.live?.mac ?? ''} ${s.live?.ip ?? ''} ${s.notizen ?? ''} ${s.status} ${Stand.von(s.status)}',
        filter: [
          TkListenFilter(id: 'geplant', titel: 'Geplant', passt: (s) => s.status == 'geplant'),
          TkListenFilter(id: 'aktiv', titel: 'Aktiv', passt: (s) => s.status == 'aktiv'),
          TkListenFilter(id: 'auffaellig', titel: 'Auffällig', passt: _auffaellig),
        ],
        spalten: [
          ListenSpalte(id: 'nr', titel: 'Nr.', text: (s) => '${s.id ?? ''}', breite: 56, sortierbar: true),
          ListenSpalte(id: 'wohnung', titel: Wort.wohnung, text: (s) => s.wohnung ?? '?', flex: 5, sortierbar: true),
          ListenSpalte(id: 'stweg', titel: 'STWEG', text: (s) => s.stweg ?? '', flex: 2, sortierbar: true),
          ListenSpalte(id: 'ort', titel: 'Switch/Port', text: (s) => s.switchName == null ? '' : s.ort, flex: 3, sortierbar: true),
          ListenSpalte(id: 'vlan', titel: 'VLAN', text: (s) => s.vlan?.toString() ?? '', breite: 56, sortierbar: true),
          ListenSpalte(
              id: 'live',
              titel: 'Am Port',
              flex: 3,
              sortierbar: true,
              text: (s) => s.live?.text ?? '',
              zelle: (_, s) => Align(alignment: Alignment.centerLeft, child: s.live == null ? const Text('—') : StatusSchild(s.live!.text, art: s.live!.art))),
          ListenSpalte(
              id: 'stand',
              titel: 'Stand',
              breite: 96,
              sortierbar: true,
              // dasselbe Wort wie in der Karte
              text: (s) => s.status,
              zelle: (_, s) => Align(alignment: Alignment.centerLeft, child: StatusSchild(s.status, art: s.statusArt))),
        ],
        karte: _karte,
      );
}

/// Formular «Neuen Anschluss erfassen» / «Anschluss bearbeiten». [anschluss] ohne Nummer ist eine
/// Vorlage (leer oder aus einem Antrag auf Erschliessung). true = gespeichert.
Future<bool> zeigeTkAnschluss(BuildContext context, {required IspApi api, required TkAnschluss anschluss}) async =>
    await tkDialog<bool>(context: context, builder: (_) => _AnschlussDialog(api: api, anschluss: anschluss)) ?? false;

class _AnschlussDialog extends StatefulWidget {
  const _AnschlussDialog({required this.api, required this.anschluss});
  final IspApi api;
  final TkAnschluss anschluss;

  @override
  State<_AnschlussDialog> createState() => _AnschlussDialogState();
}

class _AnschlussDialogState extends State<_AnschlussDialog> {
  TkAnschluss get _alt => widget.anschluss;
  bool get _neu => _alt.id == null;

  List<TkWohnung>? _wohnungen;
  TkUnifiOptionen? _unifi;

  late int? _wohnung = _alt.wohnungId;
  late String _status = tkAnschlussStatus.contains(_alt.status) ? _alt.status : 'geplant';
  late String? _typ = tkAnschlussTypen.contains(_alt.typ) ? _alt.typ : null;
  late String? _switch = _alt.switchName;
  late String? _port = _alt.switchPort;
  late String? _vlan = _alt.portProfil != null ? 'profile:${_alt.portProfil}' : (_alt.vlan != null ? 'vlan:${_alt.vlan}' : null);
  late bool _gastnetz = _alt.gastnetz;
  late bool _doseFest = _alt.doseFest;
  late final _down = TextEditingController(text: _alt.down?.toString() ?? '');
  late final _up = TextEditingController(text: _alt.up?.toString() ?? '');
  late final _eigen = TextEditingController(text: _alt.eigenleistung == null || _alt.eigenleistung == 0 ? '' : _alt.eigenleistung!.toStringAsFixed(2));
  late final _datum = TextEditingController(text: _alt.eigenleistungDatum ?? '');
  late final _mac = TextEditingController(text: _alt.mac ?? '');
  late final _fixIp = TextEditingController(text: _alt.fixeIp ?? '');
  late final _notiz = TextEditingController(text: _alt.notizen ?? '');

  /// Adressblock des bestehenden Anschlusses; null solange er laedt oder wenn es keinen gibt.
  Anschluss? _adressen;
  bool _adressenGeladen = false;
  String? _adressenFehler;

  bool _arbeitet = false;
  bool _geaendert = false;
  String? _fehler;

  /// Die alten Felder MAC und fixe IP: beim Erfassen und bei Anschluessen ohne Adressblock.
  bool get _altFelder => _neu || (_adressenGeladen && _adressenFehler == null && _adressen?.adressblock == null);

  @override
  void initState() {
    super.initState();
    _optionenLaden();
    if (!_neu) _adressenLaden();
  }

  @override
  void dispose() {
    for (final c in [_down, _up, _eigen, _datum, _mac, _fixIp, _notiz]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Wie im Web: fehlt eine Liste (UniFi nicht erreichbar), bleibt die Auswahl leer; Gespeichertes bleibt waehlbar.
  Future<void> _optionenLaden() async {
    final w = await widget.api.tkWohnungen().catchError((Object _) => const <TkWohnung>[]);
    final u = await widget.api.tkUnifiOptionen().catchError((Object _) => const TkUnifiOptionen());
    if (!mounted) return;
    setState(() {
      _wohnungen = w;
      _unifi = u;
    });
  }

  Future<void> _adressenLaden() async {
    try {
      final a = await widget.api.tkAdressblock(_alt.id!);
      if (!mounted) return;
      setState(() {
        _adressen = a;
        _adressenGeladen = true;
        _adressenFehler = null;
      });
    } catch (e) {
      if (mounted) setState(() => _adressenFehler = 'Die Adressen liessen sich nicht laden (${fehlerText(e)}).');
    }
  }

  Future<void> _reservieren(BlockAdresse adresse, {String? mac}) async {
    final a = _adressen;
    if (a == null) return;
    final m = await tkDialog<DoseMeldung>(
      context: context,
      builder: (_) => ReservierenDialog(
        api: widget.api,
        anschluss: a,
        adresse: adresse,
        mac: mac,
        senden: (ip, m, bez) => tkSenden(context, () => widget.api.tkReservieren(_alt.id!, ip: ip, mac: m, bezeichnung: bez)),
        hinweis: 'Sobald Geräte eingetragen sind, lässt die Dose nur noch diese Geräte durch (alle anderen MACs kommen nicht durch).',
      ),
    );
    if (m != null) {
      _geaendert = true;
      await _adressenLaden();
      if (mounted && !m.leer) await zeigeDoseMeldung(context, 'Das Gerät ist eingetragen.', m);
    }
  }

  Future<void> _loesen(BlockAdresse adresse) async {
    try {
      final r = await heikleAktion<DoseMeldung>(context,
          titel: 'Gerät entfernen?',
          zusammenfassung: '${adresse.ip}${adresse.mac != null ? ' · ${adresse.mac}' : ''}${adresse.name != null ? ' · ${adresse.name}' : ''}',
          folgen: const [
            'Das Gerät verliert seine feste Adresse (UniFi).',
            'Die Dose lässt danach nur noch die übrigen eingetragenen Geräte durch.',
          ],
          ja: Tun.geraetEntfernen,
          aktion: (_) => widget.api.tkReservierungLoesen(_alt.id!, adresse.eigeneReservierung!));
      if (r.erledigt) {
        _geaendert = true;
        await _adressenLaden();
        final m = r.wert;
        if (mounted && m != null && !m.leer) await zeigeDoseMeldung(context, 'Das Gerät ist entfernt.', m);
      }
    } catch (e) {
      if (mounted) setState(() => _fehler = fehlerSatz(e).satz);
    }
  }

  Future<void> _datumWaehlen() async {
    final jetzt = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: DateTime.tryParse(_datum.text) ?? jetzt, firstDate: DateTime(2000), lastDate: DateTime(jetzt.year + 5));
    if (d != null) _datum.text = '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Future<void> _speichern() async {
    final wohnung = _wohnung;
    if (wohnung == null) return setState(() => _fehler = 'Bitte die Wohnung wählen.');
    final datum = _datum.text.trim();
    if (datum.isNotEmpty && !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(datum)) return setState(() => _fehler = 'Datum bitte als JJJJ-MM-TT.');
    final macRoh = _mac.text.trim();
    final mac = macRoh.isEmpty ? null : macNormal(macRoh);
    if (_altFelder && macRoh.isNotEmpty && mac == null) return setState(() => _fehler = 'Keine gültige MAC-Adresse.');
    final fixIp = _fixIp.text.trim();
    final vlan = _vlan;
    int? zahl(TextEditingController c) {
      final n = int.tryParse(c.text.trim());
      return n == null || n == 0 ? null : n;
    }

    final eigen = double.tryParse(_eigen.text.trim().replaceAll(',', '.'));
    final felder = <String, dynamic>{
      'wohnung_id': wohnung,
      'status': _status,
      'anschluss_typ': _typ,
      'switch_name': _switch,
      'switch_port': _port,
      'vlan': vlan != null && vlan.startsWith('vlan:') ? int.tryParse(vlan.substring(5)) : null,
      'port_profile_id': vlan != null && vlan.startsWith('profile:') ? vlan.substring(8) : null,
      // Die alten Felder nur fuer Anschluesse ohne Adressblock (sonst unveraendert lassen)
      if (_altFelder) ...{'fixed_ip': fixIp.isEmpty ? null : fixIp, 'mac_dot1x': mac},
      'bandbreite_down_mbps': zahl(_down),
      'bandbreite_up_mbps': zahl(_up),
      'eigenleistung_chf': eigen == null || eigen == 0 ? null : eigen,
      'eigenleistung_datum': datum.isEmpty ? null : datum,
      'gastnetz': _gastnetz,
      if (!_neu) 'dose_fest': _doseFest,
      'notizen': _notiz.text.isEmpty ? null : _notiz.text,
    };
    final neuerPort = _switch != null && _port != null;
    final alterPort = _alt.switchName != null && _alt.switchPort != null;
    final umgezogen = alterPort && (_alt.switchName != _switch || _alt.switchPort != _port);
    final ja = await frageHeikel(context,
        titel: _neu ? 'Anschluss anlegen?' : 'Anschluss speichern?',
        zusammenfassung: '${_wohnungen?.where((w) => w.id == wohnung).firstOrNull?.titel ?? _alt.wohnung ?? 'Wohnung #$wohnung'} · Status $_status',
        folgen: [
          if (neuerPort) 'Der Switch-Port $_switch :$_port wird sofort umgestellt (VLAN oder Port-Profil, Gastnetz, Sperre auf die hinterlegten MACs).',
          if (umgezogen) 'Der bisherige Port ${_alt.ort} wird zurückgestellt.',
          if (!neuerPort && !umgezogen) 'Ohne Switch und Port wird am Netz nichts umgestellt.',
          if (_altFelder && mac != null && fixIp.isNotEmpty) 'UniFi reserviert $fixIp fest für $mac.',
          'Geht der Abgleich mit UniFi bei Status «aktiv» nicht, setzt der Server den Anschluss auf «geplant» zurück.',
        ],
        ja: _neu ? 'Anlegen' : 'Speichern',
        gefaehrlich: false);
    if (ja == null || !mounted) return;
    setState(() {
      _arbeitet = true;
      _fehler = null;
    });
    try {
      final sync = await tkSenden(context, () => widget.api.tkAnschlussSpeichern(_alt.id, felder));
      if (!mounted) return;
      if (!sync.ok) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Gespeichert, aber der Abgleich mit UniFi ist nicht vollständig'),
            content: SingleChildScrollView(child: Text(['Der Status wurde auf «geplant» zurückgesetzt.', '', for (final f in sync.fehler) '• $f'].join('\n'))),
            actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Verstanden'))],
          ),
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on BestaetigungPerEmail catch (e) {
      // Anmeldung mit der Karte: gespeichert wird erst nach dem Link in der E-Mail.
      if (!mounted) return;
      await zeigeEmailBestaetigung(context, e);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _arbeitet = false;
          _fehler = fehlerSatz(e).satz;
        });
      }
    }
  }

  /// Eintraege einer Auswahl; der gespeicherte Wert bleibt waehlbar, auch wenn die Liste ihn (gerade) nicht nennt.
  List<DropdownMenuItem<T?>> _eintraege<T>(T? gespeichert, List<(T, String)> liste, {String leer = '— wählen —', Set<T>? gesperrt}) => [
        DropdownMenuItem<T?>(value: null, child: Text(leer)),
        for (final (wert, titel) in liste) DropdownMenuItem<T?>(value: wert, enabled: gesperrt?.contains(wert) != true, child: Text(titel, overflow: TextOverflow.ellipsis)),
        if (gespeichert != null && !liste.any((e) => e.$1 == gespeichert)) DropdownMenuItem<T?>(value: gespeichert, child: Text('$gespeichert (gespeichert)', overflow: TextOverflow.ellipsis)),
      ];

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final wohnungen = _wohnungen, unifi = _unifi;
    final sw = unifi?.switches.where((x) => x.name == _switch).firstOrNull;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      title: Text(_neu ? 'Neuen Anschluss erfassen' : 'Anschluss bearbeiten'),
      content: SizedBox(
        width: 560,
        child: wohnungen == null || unifi == null
            ? const SizedBox(height: 120, child: LadeAnzeige())
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const SizedBox(height: 4),
                  DropdownButtonFormField<int?>(
                    key: const ValueKey('tk-wohnung'),
                    initialValue: _wohnung,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Wohnung *',
                      border: _rahmen,
                      helperText: _neu ? null : 'Die Wohnung eines bestehenden Anschlusses bleibt, wie sie ist.',
                    ),
                    items: _eintraege<int>(_wohnung, [for (final w in wohnungen) (w.id, w.titel)]),
                    onChanged: _neu && !_arbeitet ? (v) => setState(() => _wohnung = v) : null,
                  ),
                  const SizedBox(height: 12),
                  FormularRaster(spalten: 2, children: [
                    DropdownButtonFormField<String>(
                      key: const ValueKey('tk-status'),
                      initialValue: _status,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Status', border: _rahmen),
                      items: [for (final s in tkAnschlussStatus) DropdownMenuItem(value: s, child: Text(s))],
                      onChanged: _arbeitet ? null : (v) => setState(() => _status = v ?? 'geplant'),
                    ),
                    DropdownButtonFormField<String?>(
                      key: const ValueKey('tk-typ'),
                      initialValue: _typ,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Typ', border: _rahmen),
                      items: _eintraege<String>(_typ, [for (final x in tkAnschlussTypen) (x, x)], leer: '—'),
                      onChanged: _arbeitet ? null : (v) => setState(() => _typ = v),
                    ),
                    DropdownButtonFormField<String?>(
                      key: const ValueKey('tk-switch'),
                      initialValue: _switch,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Switch', border: _rahmen),
                      items: _eintraege<String>(_switch, [for (final x in unifi.switches) (x.name, x.titel)]),
                      onChanged: _arbeitet
                          ? null
                          : (v) => setState(() {
                                // Der Port gehoert zum Switch: beim Wechsel neu waehlen (der gespeicherte bleibt beim gespeicherten Switch)
                                _switch = v;
                                _port = v == _alt.switchName ? _alt.switchPort : null;
                              }),
                    ),
                    DropdownButtonFormField<String?>(
                      // je Switch eine eigene Auswahl
                      key: ValueKey('tk-port-$_switch'),
                      initialValue: _port,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Port', border: _rahmen),
                      items: _eintraege<String>(_port, [for (final p in sw?.ports ?? const <TkSwitchPort>[]) (p.idx, p.titel)],
                          gesperrt: {for (final p in sw?.ports ?? const <TkSwitchPort>[]) if (p.uplink) p.idx}),
                      onChanged: _arbeitet ? null : (v) => setState(() => _port = v),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  FormularRaster(spalten: 3, children: [
                    DropdownButtonFormField<String?>(
                      key: const ValueKey('tk-vlan'),
                      initialValue: _vlan,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'VLAN', border: _rahmen),
                      items: _eintraege<String>(_vlan, [for (final v in unifi.vlans) (v.wert, v.titel)]),
                      onChanged: _arbeitet ? null : (v) => setState(() => _vlan = v),
                    ),
                    TextField(controller: _down, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Down (Mbps)', border: _rahmen)),
                    TextField(controller: _up, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Up (Mbps)', border: _rahmen)),
                  ]),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: f.surfaceContainerHigh, borderRadius: BorderRadius.circular(8)),
                    child: _adressTeil(context),
                  ),
                  if (!_neu && _alt.switchName != null && _alt.switchPort != null) ...[
                    DoseNetzeTeil(api: widget.api, anschluss: _alt.id!, technik: true),
                    DoseGeraeteTeil(api: widget.api, anschluss: _alt.id!, technik: true, stand: _adressen),
                  ],
                  const SizedBox(height: 4),
                  // Selten gebraucht: zugeklappt, ausser es steht schon etwas drin
                  TkWeitereAngaben(
                    offen: _eigen.text.isNotEmpty || _datum.text.isNotEmpty || _mac.text.isNotEmpty || _fixIp.text.isNotEmpty || _gastnetz || _doseFest || _notiz.text.isNotEmpty,
                    hinweis: 'Eigenleistung, Datum, Gast-WLAN, Dose, Notizen',
                    kinder: [
                  FormularRaster(spalten: 2, children: [
                    TextField(
                      controller: _eigen,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Eigenleistung CHF', border: _rahmen),
                    ),
                    TextField(
                      controller: _datum,
                      keyboardType: TextInputType.datetime,
                      decoration: InputDecoration(
                        labelText: 'Datum',
                        hintText: 'JJJJ-MM-TT',
                        border: _rahmen,
                        suffixIcon: IconButton(tooltip: 'Datum wählen', icon: const Icon(Icons.event), onPressed: _arbeitet ? null : _datumWaehlen),
                      ),
                    ),
                  ]),
                  if (_altFelder) ...[
                    const SizedBox(height: 12),
                    FormularRaster(spalten: 2, children: [
                      TextField(
                        controller: _mac,
                        autocorrect: false,
                        style: _fest,
                        decoration: const InputDecoration(
                          labelText: 'MAC (alt, sperrt die Dose)',
                          hintText: 'aa:bb:cc:dd:ee:ff',
                          helperText: 'Nur für Anschlüsse ohne Adressblock (z. B. Gemeinschaftsräume).',
                          helperMaxLines: 3,
                          border: _rahmen,
                        ),
                      ),
                      TextField(
                        controller: _fixIp,
                        autocorrect: false,
                        style: _fest,
                        decoration: const InputDecoration(
                          labelText: 'Feste Adresse (optional)',
                          hintText: 'z. B. 100.64.99.50',
                          helperText: 'Zusammen mit der MAC merkt sich UniFi diese Adresse fest für das Gerät.',
                          helperMaxLines: 3,
                          border: _rahmen,
                        ),
                      ),
                    ]),
                  ],
                  SwitchListTile(
                    key: const ValueKey('tk-gastnetz'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(mitFachImmer('Gast-WLAN an der Dose für einen eigenen WLAN-Sender', Wort.gastUeberEigenenSenderFach), style: t.bodyMedium),
                    value: _gastnetz,
                    onChanged: _arbeitet ? null : (v) => setState(() => _gastnetz = v),
                  ),
                  if (!_neu)
                    SwitchListTile(
                      key: const ValueKey('tk-dose-fest'),
                      contentPadding: EdgeInsets.zero,
                      title: Text('Dose fest eingestellt', style: t.bodyMedium),
                      subtitle: const Text('Die Netze an dieser Dose lassen sich dann nicht umstellen, auch nicht von der Technik. Gilt nach dem Speichern.'),
                      value: _doseFest,
                      onChanged: _arbeitet ? null : (v) => setState(() => _doseFest = v),
                    ),
                  TextField(controller: _notiz, maxLines: 2, decoration: const InputDecoration(labelText: 'Notizen', border: _rahmen)),
                    ],
                  ),
                  if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: f.error))),
                ]),
              ),
      ),
      actions: [
        TextButton(onPressed: _arbeitet ? null : () => Navigator.of(context).pop(_geaendert), child: Text(_geaendert ? 'Schliessen' : 'Abbrechen')),
        FilledButton(onPressed: _arbeitet || wohnungen == null || unifi == null ? null : _speichern, child: Text(_arbeitet ? 'Speichere …' : Tun.speichern)),
      ],
    );
  }

  /// Adressen des Anschlusses wie in «Mein Zugang»: Adressblock der Einheit, reservieren und loesen
  /// ueber den Weg der Technik. Anschluesse ohne Adressblock behalten die alten Felder.
  Widget _adressTeil(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    if (_neu) return Text('Adressen: erst nach dem Anlegen des Anschlusses.', style: t.bodySmall);
    if (_adressenFehler != null) return Text(_adressenFehler!, style: t.bodySmall?.copyWith(color: f.error));
    if (!_adressenGeladen) return Text('Adressen werden geladen …', style: t.bodySmall);
    final blk = _adressen?.adressblock;
    if (blk == null) {
      return Text('${_adressen?.adressblockHinweis ?? 'Kein Adressblock'} — feste Adresse unten (alt).', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant));
    }
    final schonReserviert = {for (final x in blk.adressen) if (x.reserviert && x.mac != null) x.mac!};
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Adressen · ${blk.netz ?? ''} (VLAN ${blk.vlan ?? '?'})', style: t.labelLarge),
      for (final x in blk.adressen)
        Row(key: ValueKey('tk-adresse-${x.ip}'), children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: x.ip, style: _fest),
                  TextSpan(text: '  ${x.technik ? 'Technik' : x.reserviert ? 'eingetragen' : x.belegt ? 'belegt' : 'frei'}'),
                  if (x.mac != null) TextSpan(text: '  ${x.mac}', style: _fest),
                  if ((x.name ?? x.zweck) != null) TextSpan(text: '  ${x.name ?? x.zweck}'),
                ]),
                style: t.bodySmall,
              ),
            ),
          ),
          if (x.eigeneReservierung != null)
            TextButton(onPressed: _arbeitet ? null : () => _loesen(x), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text('entfernen'))
          else if (!x.belegt && !x.technik)
            TextButton(onPressed: _arbeitet ? null : () => _reservieren(x), child: const Text('eintragen'))
          // Ein Geraet benutzt die Adresse ohne Reservierung: dieses Geraet festhalten
          else if (!x.technik && x.quelle == 'client' && !x.reserviert && macNormal(x.mac ?? '') != null && !schonReserviert.contains(x.mac))
            Tooltip(
              message: 'Das Gerät eintragen, das die Adresse gerade benutzt',
              child: TextButton(onPressed: _arbeitet ? null : () => _reservieren(x, mac: x.mac), child: const Text('eintragen')),
            ),
        ]),
      const SizedBox(height: 4),
      Text('Sobald Geräte eingetragen sind, lässt die Dose nur noch diese Geräte durch (alle anderen MACs kommen nicht durch).',
          style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
    ]);
  }
}

/// IPv4 nach Zahlen sortieren (100.64.2.9 vor 100.64.2.50), IPv6 danach.
String _ipSortierWert(String ip) => ip.contains(':') ? 'z${ip.toLowerCase()}' : [for (final teil in ip.split('.')) teil.padLeft(3, '0')].join('.');

/// Reiter «Fix-IPs»: fest vergebene Adressen (Wohnung oder Dienst) ansehen, erfassen, loeschen.
class TkFixIpSeite extends StatefulWidget {
  const TkFixIpSeite({super.key, required this.api, required this.fehlerAnzeige});
  final IspApi api;

  /// Anzeige fuer Fehler beim Laden (403 als ruhiger Hinweis), von der Technik-Seite gestellt.
  final Widget Function(Object fehler, VoidCallback nochmals) fehlerAnzeige;

  @override
  State<TkFixIpSeite> createState() => _TkFixIpSeiteState();
}

class _TkFixIpSeiteState extends State<TkFixIpSeite> {
  List<TkFixIp>? _liste;
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final l = await widget.api.tkFixIps();
      if (mounted) setState(() => _liste = l);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _erfassen() async {
    final formular = GlobalKey<_FixIpFormularState>();
    final ok = await zeigeFormularDialog(
      context,
      titel: 'Feste Adresse erfassen',
      onSpeichern: () async {
        try {
          await tkSenden(context, () => widget.api.tkFixIpAnlegen(formular.currentState!.felder));
        } on BestaetigungPerEmail catch (e) {
          if (mounted) await zeigeEmailBestaetigung(context, e);
        }
      },
      child: _FixIpFormular(key: formular, api: widget.api),
    );
    if (ok == true) await _laden();
  }

  Future<void> _loeschen(TkFixIp ip) async {
    try {
      final r = await heikleAktion<bool>(context,
          titel: 'Feste Adresse löschen?',
          zusammenfassung: '${ip.ip} (${ip.typ}) · ${ip.zugeordnet}',
          folgen: const ['Gelöscht wird nur der Eintrag in dieser Liste; an UniFi und am DHCP ändert sich dadurch nichts.'],
          ja: Tun.loeschen,
          aktion: (_) async {
            await widget.api.tkFixIpLoeschen(ip.id);
            return true;
          });
      if (r.erledigt) await _laden();
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
  }

  /// Eine feste Adresse mit allen Angaben und dem Knopf – in der Liste (schmal) und neben der Tabelle.
  Widget _karte(TkFixIp ip) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Card(
      key: ValueKey('fixip-${ip.id}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: SelectableText(ip.ip, style: _fest.merge(t.titleSmall))),
            StatusSchild(ip.typ),
          ]),
          AngabeZeile('Zugeordnet', ip.zugeordnet),
          AngabeZeile('Hostname', ip.hostname ?? '—'),
          AngabeZeile('Zweck', ip.zweck ?? '—'),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: () => _loeschen(ip), style: TextButton.styleFrom(foregroundColor: f.error), child: const Text(Tun.loeschen)),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return widget.fehlerAnzeige(_fehler!, _laden);
    final liste = _liste;
    if (liste == null) return const LadeAnzeige();
    final t = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(child: Text('Fix-IPs', style: t.titleSmall)),
          FilledButton.icon(onPressed: _erfassen, icon: const Icon(Icons.add), label: const Text('Feste Adresse erfassen')),
        ]),
        const SizedBox(height: 8),
        TkListe<TkFixIp>(
          name: 'fixip',
          eintraege: liste,
          schluessel: (ip) => ip.id,
          leerText: 'Noch keine festen Adressen erfasst.',
          suchText: (ip) => '#${ip.id} ${ip.ip} ${ip.typ} ${tkFixIpTypen[ip.typ] ?? ''} ${ip.zugeordnet} ${ip.hostname ?? ''} ${ip.zweck ?? ''}',
          filter: [
            TkListenFilter(id: 'wohnung', titel: 'Wohnungen', passt: (ip) => ip.wohnung != null),
            TkListenFilter(id: 'dienst', titel: 'Dienste', passt: (ip) => ip.wohnung == null && ip.service != null),
            TkListenFilter(id: 'oeffentlich', titel: 'Öffentliche Adressen', passt: (ip) => ip.typ.startsWith('public')),
          ],
          sortWert: {'ip': (ip) => _ipSortierWert(ip.ip)},
          spalten: [
            ListenSpalte(id: 'nr', titel: 'Nr.', text: (ip) => '${ip.id}', breite: 56, sortierbar: true),
            ListenSpalte(id: 'ip', titel: 'Adresse', flex: 3, sortierbar: true, text: (ip) => ip.ip, zelle: (context, ip) => Text(ip.ip, style: _fest.merge(Theme.of(context).textTheme.bodyMedium), maxLines: 2, overflow: TextOverflow.ellipsis)),
            ListenSpalte(id: 'typ', titel: 'Typ', flex: 2, sortierbar: true, text: (ip) => ip.typ, zelle: (_, ip) => Align(alignment: Alignment.centerLeft, child: StatusSchild(ip.typ))),
            ListenSpalte(id: 'zugeordnet', titel: 'Zugeordnet', text: (ip) => ip.zugeordnet, flex: 3, sortierbar: true),
            ListenSpalte(id: 'hostname', titel: 'Hostname', text: (ip) => ip.hostname ?? '', flex: 3, sortierbar: true),
            ListenSpalte(id: 'zweck', titel: 'Zweck', text: (ip) => ip.zweck ?? '', flex: 3, sortierbar: true),
          ],
          karte: (context, ip) => _karte(ip),
        ),
      ]),
    );
  }
}

/// Felder einer Fix-IP wie im Web: entweder eine Wohnung oder ein Dienst.
class _FixIpFormular extends StatefulWidget {
  const _FixIpFormular({super.key, required this.api});
  final IspApi api;

  @override
  State<_FixIpFormular> createState() => _FixIpFormularState();
}

class _FixIpFormularState extends State<_FixIpFormular> {
  final _ip = TextEditingController();
  final _service = TextEditingController();
  final _host = TextEditingController();
  final _mac = TextEditingController();
  final _zweck = TextEditingController();
  String _typ = tkFixIpTypen.keys.first;
  int? _wohnung;
  List<TkWohnung>? _wohnungen;

  String? _leer(TextEditingController c) => c.text.isEmpty ? null : c.text;

  Map<String, dynamic> get felder => {
        'ip_address': _ip.text,
        'ip_typ': _typ,
        'wohnung_id': _wohnung,
        'service_name': _leer(_service),
        'hostname': _leer(_host),
        'mac_address': _leer(_mac),
        'zweck': _leer(_zweck),
      };

  @override
  void initState() {
    super.initState();
    widget.api.tkWohnungen().catchError((Object _) => const <TkWohnung>[]).then((w) {
      if (mounted) setState(() => _wohnungen = w);
    });
  }

  @override
  void dispose() {
    for (final c in [_ip, _service, _host, _mac, _zweck]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final wohnungen = _wohnungen;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: _ip,
        autocorrect: false,
        style: _fest,
        decoration: const InputDecoration(labelText: 'IP-Adresse *', hintText: 'z. B. 100.64.2.50 oder 2a02:1234::1', border: _rahmen),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        key: const ValueKey('fixip-typ'),
        initialValue: _typ,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Typ *', border: _rahmen),
        items: [for (final e in tkFixIpTypen.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (v) => setState(() => _typ = v ?? _typ),
      ),
      const SizedBox(height: 12),
      if (wohnungen == null)
        const LinearProgressIndicator()
      else
        DropdownButtonFormField<int?>(
          key: const ValueKey('fixip-wohnung'),
          initialValue: _wohnung,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Wohnung *', border: _rahmen),
          items: [
            const DropdownMenuItem<int?>(value: null, child: Text('— keine (Dienst unten) —')),
            for (final w in wohnungen) DropdownMenuItem<int?>(value: w.id, child: Text(w.titel, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => _wohnung = v),
        ),
      const SizedBox(height: 8),
      TextField(controller: _service, autocorrect: false, decoration: const InputDecoration(labelText: 'ODER Name des Dienstes (pmg, traefik …)', border: _rahmen)),
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 12),
        child: Text('Eines von beiden: Wohnung wählen oder den Namen des Dienstes eintragen.', style: t.bodySmall),
      ),
      TextField(controller: _host, autocorrect: false, decoration: const InputDecoration(labelText: 'Hostname', border: _rahmen)),
      const SizedBox(height: 12),
      TextField(controller: _mac, autocorrect: false, style: _fest, decoration: const InputDecoration(labelText: 'MAC (für die feste Adresse im DHCP)', border: _rahmen)),
      const SizedBox(height: 12),
      TextField(controller: _zweck, decoration: const InputDecoration(labelText: 'Zweck', border: _rahmen)),
    ]);
  }
}
