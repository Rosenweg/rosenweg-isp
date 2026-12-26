// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../daten_dose.dart';
import '../modus.dart';
import '../texte.dart';
import 'dose_netze.dart';
import 'weg_geraet.dart';

/// Der Anschluss (Titel: Name der Erschliessung): die Netzwerkdose der Wohnung. Zustand, Angaben, Gastnetz an der Dose
/// und der Adressblock der Einheit (Adresse fuer ein Geraet reservieren oder loesen).
/// Die Regeln prueft der Server (Block, MAC, frei, eigene Dose); die Karte zeigt seine Antwort.
class AnschlussKarte extends StatefulWidget {
  const AnschlussKarte({super.key, required this.anschluss, required this.api, required this.geaendert});
  final Anschluss anschluss;
  final IspApi api;
  final Future<void> Function() geaendert;

  @override
  State<AnschlussKarte> createState() => _AnschlussKarteState();
}

class _AnschlussKarteState extends State<AnschlussKarte> {
  bool _arbeitet = false;

  Future<void> _tun(Future<void> Function() was, {String? danach}) async {
    setState(() => _arbeitet = true);
    try {
      await was();
      if (mounted && danach != null) zeigeMeldung(context, danach);
      await widget.geaendert();
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    } finally {
      if (mounted) setState(() => _arbeitet = false);
    }
  }

  Future<void> _macAendern() async {
    final mac = await showDialog<String>(context: context, builder: (_) => _MacDialog(alt: widget.anschluss.mac));
    if (mac == null || !mounted) return;
    await _tun(() => widget.api.macSetzen(widget.anschluss.id, mac), danach: 'Die MAC ist geändert. Der Anschluss braucht kurz, bis er das neue Gerät kennt.');
  }

  Future<void> _gastnetz(bool an) async {
    if (an) {
      final ja = await frage(context, 'Gast-WLAN über Ihren eigenen WLAN-Sender ausstrahlen?',
          'Das Gast-WLAN „Rosenweg-Guest“ kommt dann zusätzlich an Ihrer Netzwerkdose an. '
              'Ihr eigener WLAN-Sender (Router oder Access Point) muss es ausstrahlen können (Fachwort: VLAN 8, getaggt).',
          ja: 'Einschalten');
      if (!ja || !mounted) return;
    }
    await _tun(() => widget.api.gastnetzSetzen(widget.anschluss.id, an), danach: an ? 'Das Gast-WLAN liegt jetzt an Ihrer Dose an.' : 'Das Gast-WLAN ist an Ihrer Dose ausgeschaltet.');
  }

  Future<void> _reservieren({BlockAdresse? adresse, String? mac}) async {
    // Einfach: der geführte Weg (Gerät aus der Liste an der Dose antippen). Experte und die Zeilen
    // des Adressblocks: gleich der Dialog mit allen Feldern.
    if (adresse == null && mac == null && !experte.value) {
      if (await GeraetWegSeite.oeffnen(context, api: widget.api, anschluss: widget.anschluss.id)) await widget.geaendert();
      return;
    }
    final m = await showDialog<DoseMeldung>(
      context: context,
      builder: (_) => ReservierenDialog(api: widget.api, anschluss: widget.anschluss, adresse: adresse, mac: mac),
    );
    if (m == null || !mounted) return;
    await zeigeDoseMeldung(context, 'Das Gerät ist eingetragen. Es bekommt immer diese Adresse und darf an Ihre Netzwerkdose.', m);
    await widget.geaendert();
  }

  Future<void> _loesen(BlockAdresse a) async {
    final ja = await frage(context, 'Gerät entfernen?',
        '${a.ip}${a.name != null ? ' (${a.name})' : ''}: Das Gerät bekommt danach wieder eine beliebige Adresse '
            'und darf nicht mehr an Ihre Netzwerkdose.',
        ja: Tun.geraetEntfernen, gefaehrlich: true);
    if (!ja || !mounted) return;
    await _tun(() async {
      final m = await widget.api.reservierungLoesen(widget.anschluss.id, a.eigeneReservierung!);
      if (mounted) await zeigeDoseMeldung(context, 'Das Gerät ist entfernt.', m);
    });
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.anschluss;
    final f = Theme.of(context).colorScheme;
    final farbe = switch (a.zustand) { 'aktiv' => Colors.green.shade700, 'fehler' => f.error, _ => f.onSurfaceVariant };
    final s = a.statisch;
    final block = a.adressblock;
    // Die Geraete-MAC am Anschluss ist der alte Weg; mit Adressblock schaltet eine
    // Reservierung das Geraet an der Dose frei (wie im Web). Eine noch hinterlegte MAC bleibt sichtbar.
    final mitMac = a.mac != null || block == null;
    return Abschnitt(
      // Stefan 24.12.2026: nie «Mein Anschluss», immer der Name der Erschliessung (z. B. «RW9-3.OG»)
      titel: a.name == 'Anschluss' ? 'Anschluss' : 'Anschluss ${a.name}',
      symbol: Icons.router_outlined,
      erklaerung: 'Die Netzwerkdose Ihrer Wohnung und die Geräte, die daran hängen.',
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_arbeitet) const LinearProgressIndicator(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.circle, size: 14, color: farbe),
          title: Text(a.zustandText),
          subtitle: a.grund == null ? null : Text(a.grund!),
        ),
        AngabeZeile('Wohnung', a.name),
        if (a.stweg != null) AngabeZeile('Gemeinschaft (STWEG)', a.stweg!),
        if (a.typ != null) AngabeZeile('Art', a.typ!),
        if (a.bandbreite != null) AngabeZeile('Geschwindigkeit', a.bandbreite!),
        if (a.netz != null || a.vlan != null) AngabeZeile('Netz', [?a.netz, if (a.vlan != null) 'VLAN ${a.vlan}'].join(' · ')),
        if (a.schalter != null) AngabeZeile('Anschlusspunkt', '${a.schalter}${a.port != null ? ', Port ${a.port}' : ''}'),
        if (mitMac) AngabeZeile('Geräte-MAC', a.mac ?? 'nicht hinterlegt'),
        if (a.reserviertIp != null) AngabeZeile('Zugewiesene Adresse', a.reserviertIp!),
        if (s != null)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Angaben für eine feste Adresse'),
            children: [
              AngabeZeile('IP-Adresse', '${s['ip'] ?? a.reserviertIp ?? '–'}'),
              AngabeZeile('Maske', '${s['maske'] ?? '–'}${s['praefix'] != null ? ' (/${s['praefix']})' : ''}'),
              AngabeZeile('Gateway', '${s['gateway'] ?? '–'}'),
              AngabeZeile('DNS', (s['dns'] as List?)?.join(', ') ?? '–'),
              if (s['domain'] != null) AngabeZeile('Domäne', '${s['domain']}'),
              for (final (name, wert) in v6Zeilen(s['ipv6'])) AngabeZeile(name, wert),
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Text(
                    [
                      'Per DHCP bekommen Sie dieselbe Adresse von selbst. Von Hand ist nur nötig, wenn das Gerät kein DHCP kann.',
                      if (v6Zeilen(s['ipv6']).isNotEmpty) v6Hinweis,
                    ].join('\n'),
                    style: Theme.of(context).textTheme.bodySmall),
              ),
            ],
          ),
        if (mitMac)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _arbeitet ? null : _macAendern,
              icon: const Icon(Icons.edit_outlined),
              label: Text(a.mac == null ? 'Geräte-MAC eintragen' : 'Router gewechselt? MAC ändern'),
            ),
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(Wort.gastUeberEigenenSender),
          subtitle: Text(!a.hatPort
              ? 'Ihr Anschluss ist noch nicht fertig eingerichtet. Bitte bei der Technik melden.'
              : a.gastnetz
                  ? 'Ein. „Rosenweg-Guest“ liegt an Ihrer Dose an (VLAN 8, getaggt).'
                  : 'Aus. Einschalten, wenn Ihr eigener WLAN-Sender das Gast-WLAN ausstrahlen soll.'),
          value: a.gastnetz,
          onChanged: a.hatPort && !_arbeitet ? _gastnetz : null,
        ),
        if (a.hatPort) DoseNetzeTeil(api: widget.api, anschluss: a.id, stand: a),
        if (block == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('${a.adressblockHinweis ?? 'Ihre Wohnung hat noch keine festen Adressen'}. Geräte eintragen geht erst danach.',
                style: TextStyle(color: f.onSurfaceVariant)),
          )
        else
          _BlockTeil(
            block: block,
            gesperrt: _arbeitet,
            reservieren: _reservieren,
            loesen: _loesen,
          ),
        if (a.hatPort) DoseGeraeteTeil(api: widget.api, anschluss: a.id, stand: a),
      ]),
    );
  }
}

/// Adressblock der Einheit: je Adresse frei/belegt, wer sie nutzt, reservieren oder loesen.
class _BlockTeil extends StatelessWidget {
  const _BlockTeil({required this.block, required this.gesperrt, required this.reservieren, required this.loesen});
  final Adressblock block;
  final bool gesperrt;
  final Future<void> Function({BlockAdresse? adresse, String? mac}) reservieren;
  final Future<void> Function(BlockAdresse) loesen;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final eigene = block.adressen.any((a) => a.eigeneReservierung != null);
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      initiallyExpanded: eigene,
      title: Text(mitFach(Wort.meineGeraete, Wort.meineGeraeteFach)),
      subtitle: Text([
        block.bereich,
        if (block.einheitNr != null) 'Wohnung ${block.einheitNr}',
        ?block.netz,
      ].join(' · ')),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
            'Hier tragen Sie Geräte ein, die immer dieselbe Adresse haben sollen, zum Beispiel einen Drucker. '
            'Ein eingetragenes Gerät darf auch an Ihre Netzwerkdose. '
            '«Gerät entfernen» nimmt beides zurück. Die erste Adresse gibt die Technik vor.',
            style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
        const SizedBox(height: 8),
        for (final a in block.adressen) _AdressZeile(block: block, adresse: a, gesperrt: gesperrt, reservieren: reservieren, loesen: loesen),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          onPressed: gesperrt || block.freie.isEmpty ? null : () => reservieren(),
          icon: const Icon(Icons.add),
          label: const Text(Tun.geraetEintragen),
        ),
        if (block.freie.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Es ist keine Adresse mehr frei.', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
          ),
      ],
    );
  }
}

class _AdressZeile extends StatelessWidget {
  const _AdressZeile({required this.block, required this.adresse, required this.gesperrt, required this.reservieren, required this.loesen});
  final Adressblock block;
  final BlockAdresse adresse;
  final bool gesperrt;
  final Future<void> Function({BlockAdresse? adresse, String? mac}) reservieren;
  final Future<void> Function(BlockAdresse) loesen;

  void _angaben(BuildContext context) => zeigeEinrichtungsAngaben(context, adresse.ip, block.angaben);

  @override
  Widget build(BuildContext context) {
    final a = adresse;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final farbe = a.technik ? f.onSurfaceVariant : (a.belegt ? f.error : Colors.green.shade700);
    final wer = [?a.zweck, ?a.name].join(' · ');
    final fest = block.festhaltbar(a);
    Widget? aktion;
    if (a.eigeneReservierung != null) {
      aktion = TextButton(onPressed: gesperrt ? null : () => loesen(a), child: const Text(Tun.geraetEntfernen));
    } else if (a.frei) {
      aktion = TextButton(onPressed: gesperrt ? null : () => reservieren(adresse: a), child: const Text('Eintragen'));
    } else if (fest != null) {
      aktion = Tooltip(
        message: 'Das Gerät, das die Adresse gerade benutzt, fest eintragen',
        child: TextButton(onPressed: gesperrt ? null : () => reservieren(adresse: a, mac: fest), child: const Text('Eintragen')),
      );
    }
    return Container(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: f.outlineVariant))),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(a.ip, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600)),
              Text(a.statusText, style: TextStyle(color: farbe)),
            ]),
            if (wer.isNotEmpty || a.mac != null)
              Text.rich(
                TextSpan(children: [
                  if (wer.isNotEmpty) TextSpan(text: wer),
                  if (wer.isNotEmpty && a.mac != null) const TextSpan(text: '  '),
                  if (a.mac != null) TextSpan(text: a.mac, style: TextStyle(fontFamily: 'monospace', color: f.onSurfaceVariant)),
                ]),
                style: t.bodySmall,
              ),
          ]),
        ),
        if (a.eigeneReservierung != null && block.angaben != null)
          IconButton(tooltip: 'Angaben für eine feste Einrichtung', onPressed: () => _angaben(context), icon: const Icon(Icons.info_outline)),
        ?aktion,
      ]),
    );
  }
}

/// Dialog "Adresse reservieren". [adresse] fest (Zeile im Block) oder zur Wahl aus den freien;
/// [mac] fest, wenn das Geraet die Adresse schon benutzt. Schickt selbst ab und zeigt die
/// Fehler des Servers im Dialog; Ergebnis: was der Server dazu sagt, null = abgebrochen.
class ReservierenDialog extends StatefulWidget {
  const ReservierenDialog({super.key, required this.api, required this.anschluss, this.adresse, this.mac, this.senden, this.hinweis, this.bezeichnung, this.macHinweis});
  final IspApi api;
  final Anschluss anschluss;
  final BlockAdresse? adresse;
  final String? mac;

  /// Anderer Weg zum Server (Technik-Sicht: Reservierung fuer einen fremden Anschluss); sonst der eigene Anschluss.
  final Future<DoseMeldung> Function(String ip, String mac, String bezeichnung)? senden;

  /// Satz unter den Feldern; sonst der Hinweis fuer Bewohner.
  final String? hinweis;

  /// Vorschlag für die Bezeichnung (Weg «Gerät anschliessen»: der Name, den das Gerät im Netz nennt).
  final String? bezeichnung;

  /// Satz unter der festen MAC; sonst «Das Gerät, das die Adresse gerade benutzt.»
  final String? macHinweis;

  @override
  State<ReservierenDialog> createState() => _ReservierenDialogState();
}

class _ReservierenDialogState extends State<ReservierenDialog> {
  late final _mac = TextEditingController(text: widget.mac ?? '');
  late final _bez = TextEditingController(text: widget.bezeichnung ?? '');
  late String? _ip = widget.adresse?.ip ?? widget.anschluss.adressblock?.freie.firstOrNull?.ip;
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

  Future<void> _senden() async {
    final mf = macFehler(_mac.text);
    final bez = _bez.text.trim();
    final bf = bezeichnungFehler(bez);
    setState(() {
      _macFehler = mf;
      _bezFehler = bf;
      _fehler = null;
    });
    if (mf != null || bf != null || _ip == null) return;
    setState(() => _arbeitet = true);
    try {
      final senden = widget.senden;
      final m = senden != null
          ? await senden(_ip!, macNormal(_mac.text)!, bez)
          : await widget.api.adresseReservieren(widget.anschluss.id, ip: _ip!, mac: macNormal(_mac.text)!, bezeichnung: bez);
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
    final freie = widget.anschluss.adressblock?.freie ?? const <BlockAdresse>[];
    return AlertDialog(
      title: const Text(Tun.geraetEintragen),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (widget.adresse != null)
            Text(widget.adresse!.ip, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600))
          else if (!experte.value && _ip != null)
            // Einfach: die nächste freie Adresse; die Wahl gibt es im Experten-Modus
            Text('Feste Adresse: $_ip', key: const Key('reservieren-adresse'))
          else
            DropdownButtonFormField<String>(
              initialValue: _ip,
              decoration: const InputDecoration(labelText: 'Adresse', border: OutlineInputBorder()),
              items: [for (final x in freie) DropdownMenuItem(value: x.ip, child: Text(x.ip))],
              onChanged: _arbeitet ? null : (v) => setState(() => _ip = v),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _mac,
            readOnly: widget.mac != null,
            autofocus: widget.mac == null,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'MAC-Adresse des Geräts',
              hintText: '94:2a:6f:1c:3b:af',
              helperText: widget.mac != null ? (widget.macHinweis ?? 'Das Gerät, das die Adresse gerade benutzt.') : 'Steht auf dem Gerät (Aufkleber) oder in seinen Netzwerk-Einstellungen.',
              helperMaxLines: 2,
              errorText: _macFehler,
              errorMaxLines: 3,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _bez,
            autofocus: widget.mac != null,
            maxLength: 80,
            decoration: InputDecoration(labelText: 'Bezeichnung', hintText: 'z. B. Drucker Büro', errorText: _bezFehler, border: const OutlineInputBorder()),
            onSubmitted: (_) => _senden(),
          ),
          Text(widget.hinweis ?? 'Das Gerät muss zu Ihrer Wohnung gehören: am Kabel an Ihrer Netzwerkdose oder im WLAN Ihres Hauses.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: f.onSurfaceVariant)),
          if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: f.error))),
        ]),
      ),
      actions: [
        TextButton(onPressed: _arbeitet ? null : () => Navigator.pop(context), child: const Text('Abbrechen')),
        FilledButton(onPressed: _arbeitet || _ip == null ? null : _senden, child: Text(_arbeitet ? 'Trage ein …' : 'Eintragen')),
      ],
    );
  }
}

/// Dieselbe Regel wie der Server: nicht leer, hoechstens 80 Zeichen, ohne < > und Steuerzeichen.
String? bezeichnungFehler(String bez) {
  if (bez.isEmpty) return 'Bitte eine Bezeichnung eintragen, z. B. Drucker Büro.';
  if (bez.length > 80) return 'Höchstens 80 Zeichen.';
  if (RegExp(r'[<>\u0000-\u001F\u007F]').hasMatch(bez)) return 'Ohne die Zeichen < und >.';
  return null;
}

/// 12 Hex-Zeichen, auch mit : - . oder Leerzeichen; Ergebnis `94:2a:6f:1c:3b:af`, sonst null.
String? macNormal(String eingabe) {
  final h = eingabe.toLowerCase().replaceAll(RegExp(r'[\s:.\-]'), '');
  if (!RegExp(r'^[0-9a-f]{12}$').hasMatch(h)) return null;
  return [for (var i = 0; i < 12; i += 2) h.substring(i, i + 2)].join(':');
}

/// Fehlertext zur Eingabe oder null, wenn sie passt (dieselben Regeln wie die API).
String? macFehler(String eingabe) {
  final m = macNormal(eingabe);
  if (m == null) return 'Das sind keine 12 Zeichen 0–9 und a–f. Beispiel: 94:2a:6f:1c:3b:af';
  if (m == '00:00:00:00:00:00' || m == 'ff:ff:ff:ff:ff:ff') return 'Das ist keine Geräte-Adresse.';
  if (int.parse(m.substring(0, 2), radix: 16) & 1 == 1) return 'Das ist eine Gruppen-Adresse (zweites Zeichen ungerade), keine Geräte-MAC.';
  return null;
}

class _MacDialog extends StatefulWidget {
  const _MacDialog({this.alt});
  final String? alt;

  @override
  State<_MacDialog> createState() => _MacDialogState();
}

class _MacDialogState extends State<_MacDialog> {
  late final _c = TextEditingController(text: widget.alt ?? '');
  String? _fehler;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _weiter() {
    final f = macFehler(_c.text);
    if (f != null) return setState(() => _fehler = f);
    Navigator.pop(context, macNormal(_c.text));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Geräte-MAC'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Die MAC-Adresse ist die Kennung Ihres Geräts. '
              'Sie steht auf dem Router (Aufkleber) oder in seinen Einstellungen. '
              'Mit einem neuen Router tragen Sie hier die neue ein.'),
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            autofocus: true,
            autocorrect: false,
            decoration: InputDecoration(labelText: 'MAC-Adresse', hintText: '94:2a:6f:1c:3b:af', errorText: _fehler, border: const OutlineInputBorder()),
            onSubmitted: (_) => _weiter(),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
          FilledButton(onPressed: _weiter, child: const Text('Speichern')),
        ],
      );
}

/// "Name   Wert" in zwei Spalten, Wert markierbar.
/// Dialog «Angaben für eine feste Einrichtung»: IP, Maske, Gateway, DNS (IPv4 und IPv6) eines Netzes,
/// wie sie der Server liefert (`adressblock.angaben` bzw. `antraege[].angaben` der allgemeinen Anschluesse).
void zeigeEinrichtungsAngaben(BuildContext context, String ip, Map<String, dynamic>? angaben) {
  final g = angaben ?? const <String, dynamic>{};
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Angaben für eine feste Einrichtung'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Per DHCP bekommt das Gerät diese Adresse automatisch. Von Hand ist nur nötig, wenn das Gerät kein DHCP kann:'),
          const SizedBox(height: 12),
          AngabeZeile('IP-Adresse', ip),
          AngabeZeile('Subnetzmaske', g['maske'] == null ? '–' : '${g['maske']}${g['praefix'] != null ? ' (/${g['praefix']})' : ''}'),
          AngabeZeile('Gateway', '${g['gateway'] ?? '–'}'),
          AngabeZeile('DNS', (g['dns'] as List?)?.join(', ') ?? '–'),
          for (final (name, wert) in v6Zeilen(g['ipv6'])) AngabeZeile(name, wert),
          if (v6Zeilen(g['ipv6']).isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(v6Hinweis, style: Theme.of(ctx).textTheme.bodySmall),
          ],
        ]),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Schliessen'))],
    ),
  );
}

class AngabeZeile extends StatelessWidget {
  const AngabeZeile(this.name, this.wert, {super.key});
  final String name;
  final String wert;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 130, child: Text(name, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
          Expanded(child: SelectableText(wert)),
        ]),
      );
}
