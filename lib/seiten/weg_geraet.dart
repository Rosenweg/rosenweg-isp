// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_dose.dart';
import '../texte.dart';
import 'anschluss.dart';
import 'dose_netze.dart';

/// Geführter Weg «Gerät anschliessen» (Welle C2, Entscheid Stefan 25.12.2026): Anschluss wählen (nur
/// bei mehreren), das Gerät aus der Liste der gerade an der Dose gesehenen Geräte antippen, Namen
/// geben, fertig. Kennt der Server die Liste nicht oder ist die Anlage nicht erreichbar, bleibt die
/// MAC von Hand. Die Regeln prüft der Server (eigener Anschluss, Block, MAC, frei).
class GeraetWegSeite extends StatefulWidget {
  const GeraetWegSeite({super.key, required this.api, this.anschluss});
  final IspApi api;

  /// Von der Karte eines Anschlusses aus: dieser ist vorgewählt.
  final int? anschluss;

  /// Öffnet den Weg als eigene Seite; true, wenn ein Gerät eingetragen wurde.
  static Future<bool> oeffnen(BuildContext context, {required IspApi api, int? anschluss}) async =>
      await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => GeraetWegSeite(api: api, anschluss: anschluss))) ?? false;

  @override
  State<GeraetWegSeite> createState() => _GeraetWegSeiteState();
}

class _GeraetWegSeiteState extends State<GeraetWegSeite> {
  List<Anschluss>? _anschluesse;
  late int? _gewaehlt = widget.anschluss;
  GesehenDaten? _gesehen;
  bool _sucht = false;
  bool _eingetragen = false;
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Anschluss? get _anschluss => _anschluesse?.where((a) => a.id == _gewaehlt).firstOrNull;

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final a = await widget.api.anschluesse();
      if (!mounted) return;
      setState(() {
        _anschluesse = a;
        if (_anschluss == null) _gewaehlt = (a.where((x) => x.adressblock != null).firstOrNull ?? a.firstOrNull)?.id;
      });
      await _suchen();
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  /// Fragt die Dose des gewählten Anschlusses ab.
  Future<void> _suchen() async {
    final a = _anschluss;
    if (a == null || a.adressblock == null) return setState(() => _gesehen = null);
    setState(() => _sucht = true);
    final g = await widget.api.gesehen(a.id);
    if (!mounted || _gewaehlt != a.id) return;
    setState(() {
      _gesehen = g;
      _sucht = false;
    });
  }

  Future<void> _eintragen({GesehenesGeraet? geraet}) async {
    final a = _anschluss;
    if (a == null) return;
    final m = await showDialog<DoseMeldung>(
      context: context,
      builder: (_) => ReservierenDialog(
        api: widget.api,
        anschluss: a,
        mac: geraet?.mac,
        bezeichnung: geraet?.vorschlag,
        macHinweis: 'Das Gerät, das Sie gewählt haben.',
      ),
    );
    if (m == null || !mounted) return;
    _eingetragen = true;
    await zeigeDoseMeldung(context, 'Das Gerät ist eingetragen. Es bekommt immer dieselbe Adresse und darf an Ihre Netzwerkdose.', m);
    if (!mounted) return;
    await _laden();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (weg, _) {
        if (!weg) Navigator.of(context).pop(_eingetragen);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Gerät anschliessen')),
        body: RosenwegInhalt(child: _inhalt(context)),
      ),
    );
  }

  Widget _inhalt(BuildContext context) {
    if (_fehler != null) return FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden);
    final alle = _anschluesse;
    if (alle == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final a = _anschluss;
    if (a == null) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Erklaerung('Für Sie ist kein Anschluss im Rosenweg erfasst. Ein Gerät eintragen geht erst mit einem Anschluss.'),
      );
    }
    final block = a.adressblock;
    final g = _gesehen;
    final neue = [for (final x in g?.geraete ?? const <GesehenesGeraet>[]) if (!x.eingetragen) x];
    final schon = [for (final x in g?.geraete ?? const <GesehenesGeraet>[]) if (x.eingetragen) x];
    final voll = block != null && block.freie.isEmpty;
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Erklaerung('Ein eingetragenes Gerät bekommt immer dieselbe Adresse und darf an Ihre Netzwerkdose. '
          'Stecken Sie es an und schalten Sie es ein, dann erscheint es hier.'),
      const SizedBox(height: 12),
      if (alle.length > 1) ...[
        DropdownButtonFormField<int>(
          key: const Key('weg-geraet-anschluss'),
          initialValue: _gewaehlt,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'An welchem Anschluss?', border: OutlineInputBorder()),
          items: [for (final x in alle) DropdownMenuItem(value: x.id, child: Text(x.name, overflow: TextOverflow.ellipsis))],
          onChanged: (v) {
            setState(() {
              _gewaehlt = v;
              _gesehen = null;
            });
            _suchen();
          },
        ),
        const SizedBox(height: 12),
      ] else
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('Anschluss ${a.name}', style: t.titleMedium)),
      if (block == null)
        Erklaerung('${a.adressblockHinweis ?? 'Ihre Wohnung hat noch keine festen Adressen'}. Geräte eintragen geht erst danach.')
      else if (voll)
        const Erklaerung('Es ist keine Adresse mehr frei. Entfernen Sie im Reiter «Anschluss» ein Gerät, das Sie nicht mehr brauchen.')
      else ...[
        Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
          Text('Gerade an Ihrer Dose', style: t.titleSmall),
          TextButton.icon(
            onPressed: _sucht ? null : _suchen,
            icon: _sucht ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.refresh),
            label: const Text('Nochmals suchen'),
          ),
        ]),
        if (g == null && _sucht) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
        if (g != null && g.geraete == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(g.text ?? 'Die Liste der Geräte an Ihrer Dose ist gerade nicht zu haben. Tragen Sie die MAC-Adresse bitte von Hand ein.',
                key: const Key('weg-geraet-keine-liste'), style: TextStyle(color: f.onSurfaceVariant)),
          ),
        if (g != null && g.geraete != null && neue.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
                schon.isNotEmpty
                    ? 'Alle Geräte, die gerade an Ihrer Dose hängen, sind schon eingetragen.'
                    : (g.text ?? 'An Ihrer Dose ist gerade kein Gerät am Kabel zu sehen.'),
                style: TextStyle(color: f.onSurfaceVariant)),
          ),
        for (final x in neue)
          Card(
            child: ListTile(
              key: Key('weg-geraet-${x.mac}'),
              leading: const Icon(Icons.devices_other_outlined),
              title: Text(x.titel),
              subtitle: Text([if (x.name != null && x.hersteller != null) x.hersteller!, x.mac, if (x.zuletzt != null) 'gesehen ${_vor(x.zuletzt!)}'].join(' · ')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _eintragen(geraet: x),
            ),
          ),
        for (final x in schon)
          ListTile(
            dense: true,
            leading: Icon(Icons.check_circle_outline, color: Colors.green.shade700),
            title: Text(x.titel),
            subtitle: Text('${x.mac} · schon eingetragen'),
          ),
        const SizedBox(height: 12),
        Text('Steht Ihr Gerät nicht in der Liste?', style: t.titleSmall),
        const SizedBox(height: 4),
        Text('Die Liste zeigt nur Geräte am Kabel an Ihrer Dose. Für ein Gerät im WLAN oder hinter einem eigenen Router tragen Sie die MAC-Adresse von Hand ein.',
            style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const Key('weg-geraet-von-hand'),
            onPressed: () => _eintragen(),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('MAC-Adresse von Hand eintragen'),
          ),
        ),
      ],
    ]);
  }
}

String _vor(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 2) return 'gerade eben';
  if (d.inHours < 1) return 'vor ${d.inMinutes} Minuten';
  if (d.inDays < 1) return 'vor ${d.inHours} Stunden';
  return 'vor ${d.inDays} Tagen';
}
