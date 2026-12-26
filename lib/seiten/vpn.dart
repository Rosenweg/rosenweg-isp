// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../dienste.dart';
import '../modus.dart';
import '../qr_bild.dart';
import '../wireguard.dart';
import '../texte.dart';

/// VPN: die VPN-Konten (WireGuard) der Person. Vorgabe: der Schluessel entsteht auf diesem Geraet, an die
/// API geht nur der oeffentliche (Entscheid Stefan 28.11.2026). Zusaetzlich wie im Web (Entscheid Stefan
/// 23.12.2026): eigener oeffentlicher Schluessel oder Schluessel vom Server, dessen Konfiguration spaeter
/// wieder abrufbar ist. Die App zeigt QR und Datei zum Import in die WireGuard-App; den Tunnel schaltet die WireGuard-App.
class VpnSeite extends StatefulWidget {
  const VpnSeite({super.key, required this.api, required this.dienste, this.eingebettet = false});

  /// true: ohne eigenes Rollen und ohne eigenen Rahmen, als Abschnitt einer anderen Seite
  /// (Reiter «VPN & Mail», Welle C).
  final bool eingebettet;
  final IspApi api;
  final Dienste dienste;

  /// Geführter Weg «Von unterwegs ins Heimnetz» (Welle C2): legt ein VPN-Konto an und zeigt gleich
  /// QR-Code und Datei. Liefert true, wenn ein Konto angelegt wurde.
  static Future<bool> neuAnlegen(BuildContext context, {required IspApi api, required Dienste dienste}) async {
    final nav = Navigator.of(context);
    final neu = await nav.push<VpnNeu>(MaterialPageRoute(builder: (_) => VpnNeuSeite(api: api, dienste: dienste)));
    if (neu == null) return false;
    try {
      final k = (await api.vpnKonten()).where((k) => k.id == neu.id).firstOrNull;
      if (k != null && nav.mounted) await nav.push(MaterialPageRoute(builder: (_) => VpnKontoSeite(konto: k, api: api, dienste: dienste, sofort: neu.konfig)));
    } on Object catch (e) {
      if (nav.mounted) zeigeFehler(nav.context, e);
    }
    return true;
  }

  @override
  State<VpnSeite> createState() => _VpnSeiteState();
}

class _VpnSeiteState extends State<VpnSeite> {
  List<VpnKonto>? _konten;
  Set<int> _lokal = {};
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final k = await widget.api.vpnKonten();
      final lokal = <int>{};
      for (final v in k) {
        if (await widget.dienste.vpn.konfiguration(v.id) != null) lokal.add(v.id);
      }
      if (mounted) {
        setState(() {
          _konten = k;
          _lokal = lokal;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _neu() async {
    await VpnSeite.neuAnlegen(context, api: widget.api, dienste: widget.dienste);
    if (mounted) await _laden();
  }

  Future<void> _oeffnen(VpnKonto? k, {String? sofort}) async {
    if (k == null) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => VpnKontoSeite(konto: k, api: widget.api, dienste: widget.dienste, sofort: sofort)));
    await _laden();
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden);
    final konten = _konten;
    if (konten == null) return const LadeAnzeige();
    final f = Theme.of(context).colorScheme;
    final kinder = <Widget>[
            const Erklaerung('Mit dem VPN sind Sie unterwegs im Netz Ihres Hauses, als wären Sie zuhause. '
                'Sie brauchen dafür die WireGuard-App. Ein VPN-Konto gilt für ein Gerät: Legen Sie für jedes Gerät ein eigenes an.'),
            const SizedBox(height: 12),
            // Der Knopf steht im Kopf der Liste (wie im Web) – kein schwebender Knopf, der eine Karte verdeckt
            Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
              Text('Meine VPN-Konten', style: Theme.of(context).textTheme.titleMedium),
              FilledButton.tonalIcon(onPressed: _neu, icon: const Icon(Icons.add), label: const Text('Neues VPN-Konto')),
            ]),
            const SizedBox(height: 8),
            if (konten.isEmpty)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Noch kein VPN-Konto. Oben können Sie eines anlegen.'))),
            for (final k in konten)
              Card(
                child: ListTile(
                  leading: Icon(k.gesperrt ? Icons.lock_outline : Icons.vpn_key_outlined, color: k.gesperrt ? f.error : null),
                  title: Text(k.bezeichnung),
                  subtitle: Text([
                    if (k.gesperrt) 'Gesperrt${k.gesperrtGrund != null ? ': ${k.gesperrtGrund}' : ''}' else if (!k.aktiv) 'Ausgeschaltet',
                    if (k.backend != null) k.backend == 'wireguard' ? 'WireGuard' : k.backend!,
                    if (k.benutzer != null) k.benutzer!,
                    if (k.ip != null) k.ip!,
                    _lokal.contains(k.id)
                        ? 'Schlüssel auf diesem Gerät'
                        : k.schluessel == 'server'
                            ? 'Schlüssel auf dem Server (Rückfall)'
                            : widget.dienste.vpn.dauerhaft
                                ? 'Schlüssel nicht auf diesem Gerät'
                                : 'Schlüssel beim Gerät, nicht im Browser',
                    if (k.letzterKontakt != null) 'zuletzt verbunden ${_vor(k.letzterKontakt!)}',
                  ].join(' · ')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _oeffnen(k),
                ),
              ),
    ];
    if (widget.eingebettet) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: kinder);
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _laden,
        child: ListView(padding: const EdgeInsets.all(16), children: kinder),
      ),
    );
  }
}

String _vor(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 2) return 'gerade eben';
  if (d.inHours < 1) return 'vor ${d.inMinutes} Minuten';
  if (d.inDays < 1) return 'vor ${d.inHours} Stunden';
  return 'vor ${d.inDays} Tagen';
}

/// Ergebnis von [VpnNeuSeite]: das neue Konto; [konfig] beim Schluessel vom Server und im Browser
/// (dort speichert nichts, [VpnSpeicher.dauerhaft]): wird gleich gezeigt, nicht gespeichert.
typedef VpnNeu = ({int id, String? konfig});

/// Woher der Schluessel eines neuen Kontos kommt (wie im Web, Vorgabe: dieses Geraet).
enum VpnSchluesselWeg { geraet, eigener, server }

/// Neues Konto: Name, wohin, Schluessel (Vorgabe: auf dem Geraet erzeugen, an die API nur den oeffentlichen).
class VpnNeuSeite extends StatefulWidget {
  const VpnNeuSeite({super.key, required this.api, required this.dienste, this.erzeugen});
  final IspApi api;
  final Dienste dienste;

  /// Fuer Tests: fester Schluessel statt Zufall.
  final WgSchluessel Function()? erzeugen;

  @override
  State<VpnNeuSeite> createState() => _VpnNeuSeiteState();
}

class _VpnNeuSeiteState extends State<VpnNeuSeite> {
  final _name = TextEditingController(text: 'Mein Gerät');
  final _eigener = TextEditingController();
  var _weg = VpnSchluesselWeg.geraet;
  String? _eigenerFehler;
  List<VpnOption>? _optionen;
  int? _vlan;
  Object? _fehler;
  bool _arbeitet = false;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  @override
  void dispose() {
    _name.dispose();
    _eigener.dispose();
    super.dispose();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final o = await widget.api.vpnOptionen();
      if (mounted) {
        setState(() {
          _optionen = o;
          _vlan = o.isEmpty ? null : o.first.vlan;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _anlegen() async {
    final bez = _name.text.trim();
    if (bez.isEmpty || _vlan == null) return;
    final eigener = _eigener.text.trim();
    if (_weg == VpnSchluesselWeg.eigener && !wgOeffentlichGueltig(eigener)) {
      return setState(() => _eigenerFehler = '44 Zeichen, endet auf =. Den privaten Schlüssel nie hier eintragen.');
    }
    if (_weg == VpnSchluesselWeg.server &&
        !await frage(context, 'Schlüssel vom Server?',
            'Der Server erzeugt den Schlüssel und liefert Konfiguration und QR-Code. Der private Schlüssel liegt dann auch auf dem Server. '
                'Das ist der Rückfall für ältere Geräte; sicherer ist ein Schlüssel, der auf dem Gerät entsteht.',
            ja: 'Trotzdem anlegen')) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _eigenerFehler = null;
      _arbeitet = true;
    });
    try {
      switch (_weg) {
        case VpnSchluesselWeg.geraet:
          final schluessel = (widget.erzeugen ?? wgSchluesselErzeugen)();
          final r = await widget.api.vpnAnlegen(bezeichnung: bez, vlan: _vlan!, oeffentlich: schluessel.oeffentlich);
          final konfig = wgKonfiguration(r.vorlage!, schluessel.privat);
          if (!widget.dienste.vpn.dauerhaft) {
            // Browser: nichts speichern. Die Konfiguration geht nur an die naechste Seite und wird dort einmal gezeigt.
            if (mounted) Navigator.of(context).pop<VpnNeu>((id: r.id, konfig: konfig));
            return;
          }
          try {
            await widget.dienste.vpn.merken(r.id, konfig);
          } catch (e) {
            Protokoll.schreiben('VPN merken', e);
            if (mounted) zeigeMeldung(context, 'Das VPN-Konto ist angelegt, aber der Schlüssel liess sich auf diesem Gerät nicht speichern. Bitte jetzt gleich importieren.', fehler: true);
          }
          if (mounted) Navigator.of(context).pop<VpnNeu>((id: r.id, konfig: null));
        case VpnSchluesselWeg.eigener:
          final r = await widget.api.vpnAnlegen(bezeichnung: bez, vlan: _vlan!, oeffentlich: eigener);
          if (!mounted) return;
          // Angelegt: der Knopf dahinter dreht nicht weiter, waehrend die Angaben offen sind.
          setState(() => _arbeitet = false);
          await _vorlageZeigen(context, r.vorlage!);
          if (mounted) Navigator.of(context).pop<VpnNeu>((id: r.id, konfig: null));
        case VpnSchluesselWeg.server:
          final r = await widget.api.vpnAnlegen(bezeichnung: bez, vlan: _vlan!);
          if (mounted) Navigator.of(context).pop<VpnNeu>((id: r.id, konfig: r.konfig));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _arbeitet = false);
        zeigeFehler(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = _optionen;
    return Scaffold(
      appBar: AppBar(title: const Text('Neues VPN-Konto')),
      body: _fehler != null
          ? FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden)
          : o == null
              ? const LadeAnzeige()
              : RosenwegInhalt(
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    if (o.isEmpty)
                      const Erklaerung('Ein VPN-Konto ins Hausnetz gibt es für Bewohner mit einer Wohnung im Rosenweg, ab dem Einzug.')
                    else ...[
                      TextField(
                        controller: _name,
                        maxLength: 60,
                        decoration: const InputDecoration(labelText: 'Name des Geräts', helperText: 'z. B. Handy von Erika, Laptop', border: OutlineInputBorder()),
                      ),
                      const SizedBox(height: 8),
                      if (o.length > 1)
                        DropdownButtonFormField<int>(
                          initialValue: _vlan,
                          decoration: const InputDecoration(labelText: 'Wohin', border: OutlineInputBorder()),
                          items: [for (final x in o) DropdownMenuItem(value: x.vlan, child: Text(x.name))],
                          onChanged: (v) => setState(() => _vlan = v),
                        )
                      else
                        Text('Ziel: ${o.first.name}'),
                      const SizedBox(height: 12),
                      // Einfach: ein Knopf, der Schlüssel entsteht hier. Die zwei anderen Wege (eigener
                      // Schlüssel, Schlüssel vom Server) gibt es im Experten-Modus.
                      if (experte.value)
                      DropdownButtonFormField<VpnSchluesselWeg>(
                        initialValue: _weg,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Schlüssel', border: OutlineInputBorder()),
                        items: [
                          DropdownMenuItem(
                              value: VpnSchluesselWeg.geraet,
                              child: Text(widget.dienste.vpn.dauerhaft ? 'Auf diesem Gerät erzeugen (empfohlen)' : 'Hier im Browser erzeugen (empfohlen)', overflow: TextOverflow.ellipsis)),
                          const DropdownMenuItem(value: VpnSchluesselWeg.eigener, child: Text('Eigener öffentlicher Schlüssel', overflow: TextOverflow.ellipsis)),
                          const DropdownMenuItem(value: VpnSchluesselWeg.server, child: Text('Schlüssel vom Server (Rückfall)', overflow: TextOverflow.ellipsis)),
                        ],
                        onChanged: _arbeitet ? null : (v) => setState(() => _weg = v ?? VpnSchluesselWeg.geraet),
                      ),
                      if (experte.value) const SizedBox(height: 12),
                      if (_weg == VpnSchluesselWeg.eigener) ...[
                        TextField(
                          controller: _eigener,
                          autocorrect: false,
                          enableSuggestions: false,
                          maxLines: 2,
                          style: const TextStyle(fontFamily: 'monospace'),
                          decoration: InputDecoration(
                            labelText: 'Öffentlicher Schlüssel des Geräts',
                            helperText: 'Aus der WireGuard-App („+“, „Leer erstellen“). Nie den privaten Schlüssel.',
                            errorText: _eigenerFehler,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      Erklaerung(switch (_weg) {
                        VpnSchluesselWeg.geraet when !widget.dienste.vpn.dauerhaft => 'Der Schlüssel entsteht hier im Browser und wird nirgends gespeichert. '
                            'Rosenweg bekommt nur den öffentlichen Teil, mit dem niemand etwas anfangen kann. '
                            'Sie bekommen QR-Code und Datei für die WireGuard-App genau einmal, gleich nach dem Anlegen: Halten Sie das Gerät bereit, das ins VPN soll.',
                        VpnSchluesselWeg.geraet => 'Der Schlüssel entsteht auf diesem Gerät und bleibt hier. '
                            'Rosenweg bekommt nur den öffentlichen Teil, mit dem niemand etwas anfangen kann.',
                        VpnSchluesselWeg.eigener => 'Für ein anderes Gerät: Dort in der WireGuard-App ein Schlüsselpaar erzeugen und hier nur den öffentlichen Schlüssel eintragen. '
                            'Sie bekommen danach die Angaben für die WireGuard-App angezeigt, nur dieses eine Mal.',
                        VpnSchluesselWeg.server => 'Rückfall für ältere Geräte: Der Server erzeugt den Schlüssel und liefert Konfiguration und QR-Code. '
                            'Der private Schlüssel liegt dann auch auf dem Server; die Konfiguration können Sie später wieder abrufen.',
                      }),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _arbeitet ? null : _anlegen,
                        icon: _arbeitet ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.vpn_key),
                        label: const Text('VPN-Konto anlegen'),
                      ),
                    ],
                  ]),
                ),
    );
  }
}

/// Nach dem Anlegen mit eigenem Schluessel: die Vorlage fuer die WireGuard-App (wie im Web, nur dieses eine Mal).
Future<void> _vorlageZeigen(BuildContext context, String vorlage) => showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Angaben für die WireGuard-App'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Der private Schlüssel bleibt auf Ihrem Gerät. Übernehmen Sie in der WireGuard-App die Angaben unten (Adresse, DNS, Gegenstelle); '
                'die Zeile PrivateKey hat Ihr Gerät schon. Diese Angaben kommen nur jetzt: später gibt es hier keine Konfiguration, '
                'weil der Server Ihren Schlüssel nicht kennt.'),
            const SizedBox(height: 12),
            SelectableText(vorlage.replaceAll(wgPlatzhalter, '<privater Schlüssel Ihres Geräts>'), style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: vorlage.replaceAll(wgPlatzhalter, '<privater Schlüssel Ihres Geräts>')));
              if (ctx.mounted) zeigeMeldung(ctx, 'Kopiert.');
            },
            child: const Text('Kopieren'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Schliessen')),
        ],
      ),
    );

/// Ein Konto: QR und Datei zum Import in die WireGuard-App, umbenennen, loeschen.
class VpnKontoSeite extends StatefulWidget {
  const VpnKontoSeite({super.key, required this.konto, required this.api, required this.dienste, this.sofort});
  final VpnKonto konto;

  /// Konfiguration eines eben angelegten Kontos mit Schluessel vom Server oder (im Browser) mit eben
  /// erzeugtem Schluessel: gleich zeigen, nie speichern.
  final String? sofort;
  final IspApi api;
  final Dienste dienste;

  @override
  State<VpnKontoSeite> createState() => _VpnKontoSeiteState();
}

class _VpnKontoSeiteState extends State<VpnKontoSeite> {
  String? _konfig;
  bool _geladen = false;
  bool _text = false;
  bool _holt = false;
  late String _name = widget.konto.bezeichnung;

  /// Browser, Schluessel eben hier erzeugt: die Konfiguration gibt es nur jetzt (nichts ist gespeichert,
  /// der Server kennt den Schluessel nicht). Beim Verlassen wird darum nachgefragt.
  bool get _nurJetzt => widget.sofort != null && !widget.dienste.vpn.dauerhaft && !widget.konto.vomServerAbrufbar;
  bool _verlassenErlaubt = false;

  Future<void> _verlassen() async {
    final ja = await frage(context, 'Konfiguration übernommen?',
        'QR-Code und Datei gibt es nur jetzt: der Browser speichert den Schlüssel nicht, und Rosenweg kennt ihn nicht. '
            'Haben Sie den QR-Code gescannt oder die Datei gesichert? Sonst müssen Sie dieses VPN-Konto löschen und ein neues anlegen.',
        ja: 'Ja, schliessen');
    if (!ja || !mounted) return;
    setState(() => _verlassenErlaubt = true);
    Navigator.of(context).pop();
  }

  @override
  void initState() {
    super.initState();
    () async {
      final k = widget.sofort ?? await widget.dienste.vpn.konfiguration(widget.konto.id);
      if (mounted) {
        setState(() {
          _konfig = k;
          _geladen = true;
        });
      }
    }();
  }

  /// Schluessel auf dem Server: Konfiguration abrufen und nur im Speicher halten (wie «.conf» und «QR» im Web).
  Future<void> _abrufen() async {
    setState(() => _holt = true);
    try {
      final k = await widget.api.vpnKonfiguration(widget.konto.id);
      if (mounted) setState(() => _konfig = k);
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    } finally {
      if (mounted) setState(() => _holt = false);
    }
  }

  String get _dateiName => 'rosenweg-${_name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '')}.conf';

  Future<void> _umbenennen() async {
    final c = TextEditingController(text: _name);
    final neu = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Umbenennen'),
        content: TextField(controller: c, autofocus: true, maxLength: 60, decoration: const InputDecoration(labelText: 'Name des Geräts')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Speichern')),
        ],
      ),
    );
    c.dispose();
    if (neu == null || neu.isEmpty || neu == _name || !mounted) return;
    try {
      await widget.api.vpnUmbenennen(widget.konto.id, neu);
      if (mounted) setState(() => _name = neu);
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
  }

  Future<void> _loeschen() async {
    final ja = await frage(context, 'VPN-Konto löschen?',
        'Das VPN-Konto „$_name“ wird bei Rosenweg gelöscht und der Schlüssel auf diesem Gerät gelöscht. Das Gerät kommt danach nicht mehr ins Hausnetz.',
        ja: 'Löschen', gefaehrlich: true);
    if (!ja || !mounted) return;
    try {
      await widget.api.vpnLoeschen(widget.konto.id);
      await widget.dienste.vpn.vergessen(widget.konto.id);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.konto;
    final konfig = _konfig;
    final t = Theme.of(context).textTheme;
    return PopScope(
      canPop: !_nurJetzt || _verlassenErlaubt,
      onPopInvokedWithResult: (weg, _) {
        if (!weg) unawaited(_verlassen());
      },
      child: _seite(context, k, konfig, t),
    );
  }

  Widget _seite(BuildContext context, VpnKonto k, String? konfig, TextTheme t) {
    return Scaffold(
      appBar: AppBar(title: Text(_name), actions: [
        IconButton(tooltip: 'Umbenennen', onPressed: _umbenennen, icon: const Icon(Icons.edit_outlined)),
        IconButton(tooltip: 'Löschen', onPressed: _loeschen, icon: const Icon(Icons.delete_outline)),
      ]),
      body: !_geladen
          ? const LadeAnzeige()
          : RosenwegInhalt(
              child: ListView(padding: const EdgeInsets.all(16), children: [
                if (k.gesperrt)
                  Hinweis('Dieses VPN-Konto ist gesperrt${k.gesperrtGrund != null ? ' (${k.gesperrtGrund})' : ''}. Es kommt nicht mehr ins Hausnetz.', art: HinweisArt.warnung)
                else if (konfig == null && k.vomServerAbrufbar) ...[
                  const Erklaerung('Der Schlüssel dieses VPN-Kontos liegt auf dem Server (Rückfall für ältere Geräte). '
                      'Sie können die Konfiguration und den QR-Code jederzeit wieder abrufen. Beides enthält den privaten Schlüssel.'),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.tonalIcon(
                      onPressed: _holt ? null : _abrufen,
                      icon: _holt ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.qr_code_2),
                      label: const Text('Konfiguration und QR-Code abrufen'),
                    ),
                  ),
                ] else if (konfig == null && !widget.dienste.vpn.dauerhaft)
                  const Erklaerung('Im Browser wird kein Schlüssel gespeichert: QR-Code und Datei gab es einmal, gleich nach dem Anlegen. '
                      'Der Schlüssel ist nur auf dem Gerät, das sie damals übernommen hat. '
                      'Für ein weiteres Gerät (oder wenn die Datei verloren ist) legen Sie ein neues VPN-Konto an und löschen Sie dieses.')
                else if (konfig == null)
                  const Erklaerung('Der Schlüssel dieses VPN-Kontos liegt nicht auf diesem Gerät. Er bleibt dort, wo das Konto angelegt wurde. '
                      'Legen Sie hier ein neues VPN-Konto an, wenn Sie dieses Gerät verbinden wollen.')
                else
                  Geheim(
                    schutz: widget.dienste.schutz,
                    kind: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (_nurJetzt) ...[
                        const WarnKarte(
                          key: Key('vpn-nur-jetzt'),
                          titel: 'Nur jetzt sichtbar',
                          text: 'Der Browser speichert den Schlüssel nicht. Scannen Sie jetzt den QR-Code oder sichern Sie die Datei – '
                              'nach dem Schliessen dieser Seite gibt es beides nicht mehr.',
                        ),
                        const SizedBox(height: 12),
                      ],
                      Center(
                        child: QrBild(data: konfig, groesse: 260, beschreibung: 'QR-Code des VPN-Kontos'),
                      ),
                      const SizedBox(height: 12),
                      Text('Auf dem Handy oder Tablet', style: t.titleSmall),
                      const Text('WireGuard-App öffnen, „+“ antippen, „QR-Code scannen“ und diesen Code scannen.'),
                      const SizedBox(height: 8),
                      Text('Auf dem Computer', style: t.titleSmall),
                      const Text('Die Datei sichern und in der WireGuard-App „Tunnel aus Datei importieren“ wählen. '
                          'Unter Linux: nmcli connection import type wireguard file <Datei>.'),
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, children: [
                        FilledButton.tonalIcon(
                          onPressed: () => dateiSpeichern(context, DateiDaten(name: _dateiName, bytes: Uint8List.fromList(utf8.encode(konfig)), typ: 'text/plain')),
                          icon: const Icon(Icons.save_alt),
                          label: const Text('Als Datei sichern'),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: konfig));
                            if (context.mounted) zeigeMeldung(context, 'Konfiguration kopiert. Sie enthält Ihren privaten Schlüssel.');
                          },
                          icon: const Icon(Icons.copy_outlined),
                          label: const Text('In Zwischenablage'),
                        ),
                        TextButton.icon(
                          onPressed: () => setState(() => _text = !_text),
                          icon: Icon(_text ? Icons.visibility_off_outlined : Icons.article_outlined),
                          label: Text(_text ? 'Text verbergen' : 'Text zeigen'),
                        ),
                      ]),
                      if (_text) Padding(padding: const EdgeInsets.only(top: 8), child: SelectableText(konfig, style: const TextStyle(fontFamily: 'monospace', fontSize: 12))),
                      const SizedBox(height: 8),
                      Text('Der QR-Code und die Datei enthalten Ihren privaten Schlüssel. Geben Sie sie nicht weiter.', style: t.bodySmall),
                    ]),
                  ),
                const SizedBox(height: 16),
                if (k.ip != null) Text('Adresse im Netz: ${k.ip}', style: t.bodySmall),
                if (k.backend != null) Text('Art: ${k.backend == 'wireguard' ? 'WireGuard' : k.backend}', style: t.bodySmall),
                if (k.benutzer != null) Text('Name auf dem VPN-Server: ${k.benutzer}', style: t.bodySmall),
                Text(
                    switch (k.schluessel) {
                      'geraet' => 'Schlüssel auf dem Gerät: der private Schlüssel ist nur dort.',
                      'server' => 'Schlüssel auf dem Server (Rückfall): der private Schlüssel liegt auch auf dem Server.',
                      _ => 'Schlüssel: nicht bekannt, wo er liegt.',
                    },
                    style: t.bodySmall),
                Text('Zuletzt verbunden: ${k.letzterKontakt != null ? _vor(k.letzterKontakt!) : 'noch nie'}', style: t.bodySmall),
                if (k.oeffentlich != null)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text('Öffentlichen Schlüssel anzeigen', style: t.bodyMedium),
                    children: [Align(alignment: Alignment.centerLeft, child: SelectableText(k.oeffentlich!, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)))],
                  ),
              ]),
            ),
    );
  }
}
