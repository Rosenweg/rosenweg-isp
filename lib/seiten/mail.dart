// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../dienste.dart';
import '../modus.dart';
import 'anschluss.dart' show AngabeZeile;
import '../texte.dart';

const webmailAdresse = 'https://webmail.rosenweg9.ch';

/// Was der Mailfilter als Spam zurueckhaelt; den Anmelde-Link schickt die Seite per Mail.
const quarantaeneAdresse = 'https://quarantine.rosenweg9.ch/quarantine';

/// Meine Mailboxen (nur eigene, auch fuer Technik und Praesident): ansehen, beantragen,
/// Anfangspasswort einmal zeigen, Passwort neu setzen. Entscheid Stefan 28.11.2026.
class MailSeite extends StatefulWidget {
  const MailSeite({super.key, required this.api, required this.dienste, this.name, this.eingebettet = false});

  /// true: ohne eigenes Rollen und ohne eigenen Rahmen, als Abschnitt einer anderen Seite
  /// (Reiter «VPN & Mail», Welle C).
  final bool eingebettet;
  final IspApi api;
  final Dienste dienste;

  /// Name der angemeldeten Person: Vorgabe fuer Anzeigename und Adresse im Antrag (wie im Web).
  final String? name;

  @override
  State<MailSeite> createState() => _MailSeiteState();
}

class _MailSeiteState extends State<MailSeite> {
  List<Mailbox>? _boxen;
  bool? _mailLaeuft;
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final b = await widget.api.mailboxen();
      if (mounted) setState(() => _boxen = b);
      final l = await widget.api.diensteLage();
      if (mounted) setState(() => _mailLaeuft = l.mail);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _neu() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => MailNeuSeite(api: widget.api, schutz: widget.dienste.schutz, name: widget.name)));
    if (ok == true) await _laden();
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden);
    final boxen = _boxen;
    if (boxen == null) return const LadeAnzeige();
    final kinder = <Widget>[
            // Wie im Web: zuerst der Mail-Stack (isp.html), dann die Mailboxen mit dem Knopf im Kopf –
            // kein schwebender Knopf, der eine Karte verdeckt
            _MailStackKarte(laeuft: _mailLaeuft, oeffnen: widget.dienste.oeffnen),
            const SizedBox(height: 12),
            Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
              Text('Meine Mailboxen', style: Theme.of(context).textTheme.titleMedium),
              FilledButton.tonalIcon(onPressed: _neu, icon: const Icon(Icons.add), label: const Text('Mailbox beantragen')),
            ]),
            const SizedBox(height: 8),
            if (boxen.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Sie haben noch keine Mailbox bei Rosenweg. Oben können Sie eine beantragen.'))),
            for (final b in boxen) ...[
              _MailKarte(box: b, api: widget.api, dienste: widget.dienste, geaendert: _laden),
              const SizedBox(height: 8),
            ],
            Abschnitt(
              titel: 'Spam-Quarantäne',
              symbol: Icons.shield_outlined,
              erklaerung: 'Mails, die der Filter als Spam zurückhält, liegen in der Quarantäne. Dort können Sie sie ansehen, freigeben oder löschen. '
                  'Die Seite fragt nach Ihrer Mail-Adresse und schickt Ihnen den Anmelde-Link per Mail.',
              kind: Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  onPressed: () => widget.dienste.oeffnen(Uri.parse(quarantaeneAdresse)),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Spam-Quarantäne öffnen'),
                ),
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

class _MailKarte extends StatefulWidget {
  const _MailKarte({required this.box, required this.api, required this.dienste, required this.geaendert});
  final Mailbox box;
  final IspApi api;
  final Dienste dienste;
  final Future<void> Function() geaendert;

  @override
  State<_MailKarte> createState() => _MailKarteState();
}

class _MailKarteState extends State<_MailKarte> {
  bool _zeigen = false;

  Future<void> _neuesPasswort() async {
    final ja = await frage(context, 'Neues Passwort?',
        'Das alte Passwort gilt danach nicht mehr. Alle Programme, die diese Mailbox abholen, brauchen das neue.',
        ja: 'Neu setzen');
    if (!ja || !mounted) return;
    try {
      final pw = await widget.api.mailboxPasswortNeu(widget.box.id);
      if (!mounted) return;
      if (pw != null) await _passwortAnzeigen(context, widget.dienste.schutz, widget.box.adresse, pw);
      await widget.geaendert();
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
  }

  Future<void> _vergessen() async {
    try {
      await widget.api.mailboxPasswortVergessen(widget.box.id);
      if (mounted) zeigeMeldung(context, 'Das Anfangspasswort ist beim Server gelöscht.');
      await widget.geaendert();
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
  }

  Future<void> _zurueck() async {
    if (!await frage(context, 'Antrag zurückziehen?', 'Der Antrag für ${widget.box.adresse} wird gelöscht. Die Adresse ist danach wieder frei.', ja: Tun.zurueckziehen, gefaehrlich: true)) return;
    try {
      await widget.api.mailboxAntragZurueck(widget.box.id);
    } catch (e) {
      if (mounted) zeigeFehler(context, e);
    }
    await widget.geaendert();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.box;
    final f = Theme.of(context).colorScheme;
    return Abschnitt(
      titel: b.adresse,
      symbol: Icons.mail_outline,
      erklaerung: b.statusText,
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text([
          if (b.name != null) b.name!,
          if (b.auto) 'sofort eingerichtet',
          'Platz ${b.quotaMb ?? 1024} MB',
          if (b.grund != null) b.grund!,
        ].join(' · '), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: f.onSurfaceVariant)),
        if (b.status == 'approved') ...[
          if (b.anfangspasswort != null) ...[
            Text('Login: ${b.adresse}'),
            Row(children: [
              Expanded(
                child: _zeigen
                    ? Geheim(schutz: widget.dienste.schutz, kind: SelectableText(b.anfangspasswort!, style: const TextStyle(fontFamily: 'monospace')))
                    : const Text('Anfangspasswort: ••••••••••••'),
              ),
              TextButton(onPressed: () => setState(() => _zeigen = !_zeigen), child: Text(_zeigen ? 'Verbergen' : 'Zeigen')),
            ]),
            Text('Notieren Sie es in Ihrem Passwortmanager und löschen Sie es dann beim Server.', style: TextStyle(color: f.onSurfaceVariant)),
          ],
          Wrap(spacing: 8, children: [
            FilledButton.tonalIcon(onPressed: () => widget.dienste.oeffnen(Uri.parse(webmailAdresse)), icon: const Icon(Icons.open_in_new), label: const Text('Webmail')),
            if (b.anfangspasswort != null)
              OutlinedButton.icon(onPressed: _vergessen, icon: const Icon(Icons.delete_sweep_outlined), label: const Text('Anfangspasswort löschen')),
            TextButton.icon(onPressed: _neuesPasswort, icon: const Icon(Icons.password), label: const Text('Neues Passwort')),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Mailbox nicht mehr gebraucht? Löschen kann sie nur die Technik – bitte dort melden.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: f.onSurfaceVariant)),
          ),
        ],
        if (b.status == 'approved')
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('Einrichtung im Mailprogramm', style: Theme.of(context).textTheme.bodyMedium),
            childrenPadding: const EdgeInsets.only(bottom: 8),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Der einfache Weg: In Thunderbird, Apple Mail oder Outlook nur Name, Adresse ${b.adresse} und Passwort eingeben. '
                  'Die Einstellungen holt sich das Programm selbst. Ganz ohne Einrichtung geht es im Webmail.'),
              const SizedBox(height: 8),
              const Text('Findet das Programm nichts, tragen Sie das von Hand ein:'),
              AngabeZeile('Benutzername', b.adresse),
              AngabeZeile('Posteingang', '${b.imapHost ?? '–'} · Port ${b.imapPort} · SSL/TLS'),
              AngabeZeile('Postausgang', '${b.smtpHost ?? '–'} · Port ${b.smtpPort} · SSL/TLS'),
              const AngabeZeile('Anmeldung', 'Passwort – für Eingang und Ausgang dasselbe'),
              const SizedBox(height: 8),
              const Text('Am Telefon: iPhone unter Einstellungen › Apps › Mail › Accounts › Hinzufügen › Andere, '
                  'Android in der Mail-App unter Konto hinzufügen › Sonstige. Beide fragen dieselben vier Angaben.'),
              const SizedBox(height: 8),
              Text('Von unterwegs geht nur die verschlüsselte Variante (Port ${b.imapPort} und ${b.smtpPort}). '
                  'Die unverschlüsselten Ports sind von aussen bewusst gesperrt.'),
            ],
          ),
        if (b.status == 'pending') TextButton.icon(onPressed: _zurueck, icon: const Icon(Icons.delete_outline), label: const Text(Tun.antragZurueckziehen)),
      ]),
    );
  }
}

/// Der Mail-Dienst im Rosenweg: Lampen (wie die Karte «Mail-Stack» im Web), feste Server-Angaben, Webmail.
class _MailStackKarte extends StatelessWidget {
  const _MailStackKarte({required this.laeuft, required this.oeffnen});

  /// aus GET /api/isp/status-summary (Feld mail: Spam-Filter und Postfach-Server laufen); null = nicht bekannt
  final bool? laeuft;
  final Future<bool> Function(Uri) oeffnen;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    Widget lampe(String text, bool? ok, {String? zusatz}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Icon(Icons.circle, size: 10, color: ok == null ? f.outline : ok ? Colors.green.shade700 : f.error),
            const SizedBox(width: 8),
            Expanded(child: Text('$text: ${zusatz ?? (ok == null ? 'nicht bekannt' : ok ? 'läuft' : 'gestört')}')),
          ]),
        );
    return Abschnitt(
      titel: 'Mail im Rosenweg',
      symbol: Icons.mark_email_read_outlined,
      erklaerung: 'Eingehende Mails gehen durch unseren Spam-Filter (PMG), die Postfächer liegen auf Mailcow, '
          'ausgehende Mails laufen über SMTP2GO mit DKIM. Testwert bei mail-tester.com zuletzt 10/10.',
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        lampe('PMG (Spam-Filter)', laeuft),
        lampe('Mailcow (Postfächer)', laeuft),
        lampe('SMTP2GO (Ausgang)', null, zusatz: 'fremder Anbieter, wird hier nicht überwacht'),
        const SizedBox(height: 8),
        const AngabeZeile('MX-Hostname', 'pmg.rosenweg4303.ch'),
        const AngabeZeile('Submission', 'smtp.rosenweg9.ch:587'),
        const AngabeZeile('IMAPS', 'imap.rosenweg9.ch:993'),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: () => oeffnen(Uri.parse(webmailAdresse)),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Webmail öffnen'),
          ),
        ),
      ]),
    );
  }
}

/// Passwort einmal gross zeigen, mit "Kopieren".
Future<void> _passwortAnzeigen(BuildContext context, SchirmSchutz schutz, String adresse, String passwort) => showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(adresse),
        content: Geheim(
          schutz: schutz,
          kind: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Ihr Passwort. Es wird nur jetzt angezeigt; speichern Sie es in Ihrem Passwortmanager.'),
            const SizedBox(height: 12),
            SelectableText(passwort, style: const TextStyle(fontFamily: 'monospace', fontSize: 18)),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: passwort));
              if (ctx.mounted) zeigeMeldung(ctx, 'Kopiert.');
            },
            child: const Text('Kopieren'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fertig')),
        ],
      ),
    );

/// Mailbox beantragen. Standardantrag: sofort eingerichtet, Passwort einmal angezeigt;
/// Funktionsadressen und mehr als drei sofort eingerichtete gehen an die Technik (Regel des Servers).
class MailNeuSeite extends StatefulWidget {
  const MailNeuSeite({super.key, required this.api, required this.schutz, this.name});
  final IspApi api;
  final SchirmSchutz schutz;
  final String? name;

  @override
  State<MailNeuSeite> createState() => _MailNeuSeiteState();
}

class _MailNeuSeiteState extends State<MailNeuSeite> {
  late final _lokal = TextEditingController(text: mailLokalVorschlag(widget.name));
  late final _name = TextEditingController(text: widget.name ?? '');
  final _quota = TextEditingController(text: '1024');
  final _notizen = TextEditingController();
  List<MailDomain>? _domains;
  int? _domain;
  Object? _fehler;
  String? _lokalFehler;
  bool _arbeitet = false;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  @override
  void dispose() {
    _lokal.dispose();
    _name.dispose();
    _quota.dispose();
    _notizen.dispose();
    super.dispose();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final d = await widget.api.mailDomains();
      if (mounted) {
        setState(() {
          _domains = d;
          _domain = d.isEmpty ? null : d.first.id;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _senden() async {
    final l = _lokal.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9]([a-z0-9._-]{0,62}[a-z0-9])?$').hasMatch(l) || l.contains('..')) {
      return setState(() => _lokalFehler = 'Nur Buchstaben a–z, Ziffern und . _ -; am Anfang und Ende ein Buchstabe oder eine Ziffer.');
    }
    setState(() {
      _lokalFehler = null;
      _arbeitet = true;
    });
    try {
      final b = await widget.api.mailboxBeantragen(
          domain: _domain!, lokal: l, name: _name.text.trim(), quotaMb: int.tryParse(_quota.text.trim()) ?? 1024, notizen: _notizen.text.trim());
      if (!mounted) return;
      if (b.anfangspasswort != null) {
        await _passwortAnzeigen(context, widget.schutz, b.adresse, b.anfangspasswort!);
      } else if (mounted) {
        final domain = _domains?.where((x) => x.id == _domain).firstOrNull?.domain;
        zeigeMeldung(context, 'Die Adresse ${domain == null ? l : '$l@$domain'} prüft zuerst die Technik. Die Mailbox steht in der Liste als „Wartet auf die Technik“, bis sie entschieden hat.');
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _arbeitet = false);
        zeigeFehler(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _domains;
    return Scaffold(
      appBar: AppBar(title: const Text('Mailbox beantragen')),
      body: _fehler != null
          ? FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden)
          : d == null
              ? const LadeAnzeige()
              : RosenwegInhalt(
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    if (d.isEmpty)
                      const Erklaerung('Für Sie gibt es keine Mail-Adresse zum Beantragen. Das gibt es für Bewohner mit einer Wohnung im Rosenweg.')
                    else ...[
                      TextField(
                        controller: _lokal,
                        autocorrect: false,
                        decoration: InputDecoration(labelText: 'Adresse vor dem @', errorText: _lokalFehler, border: const OutlineInputBorder()),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        initialValue: _domain,
                        decoration: const InputDecoration(labelText: 'Domain', border: OutlineInputBorder()),
                        items: [for (final x in d) DropdownMenuItem(value: x.id, child: Text('@${x.domain}'))],
                        onChanged: (v) => setState(() => _domain = v),
                      ),
                      const SizedBox(height: 12),
                      TextField(controller: _name, decoration: const InputDecoration(labelText: 'Anzeigename (freiwillig)', border: OutlineInputBorder())),
                      // Einfach: Platz und Notiz bleiben bei der Vorgabe – dann wird sofort eingerichtet
                      if (experte.value) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _quota,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(labelText: 'Platz in MB (Quota)', helperText: 'Vorgabe 1024. Mehr prüft zuerst die Technik.', border: OutlineInputBorder()),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _notizen,
                        maxLines: 2,
                        decoration: const InputDecoration(
                            labelText: 'Notizen (nur bei Sonderwunsch)', helperText: 'Leer lassen, dann wird sofort eingerichtet.', border: OutlineInputBorder()),
                      ),
                      ],
                      const SizedBox(height: 8),
                      Erklaerung(
                          titel: 'Sofort oder nach Prüfung',
                          '${experte.value ? 'Sofort eingerichtet wird eine gewöhnliche Adresse (1024 MB, ohne Notiz)' : 'Sofort eingerichtet wird eine gewöhnliche Adresse, zum Beispiel Ihr Name'}: '
                          'Sie bekommen das Passwort einmal angezeigt.\n'
                          'Die Technik prüft zuerst Funktionsadressen wie info@ oder technik@ '
                          'und jede weitere Mailbox, wenn Sie schon drei haben. Solche Anträge stehen in der Liste als „Wartet auf die Technik“.'),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: _arbeitet ? null : _senden, child: const Text('Beantragen')),
                    ],
                  ]),
                ),
    );
  }
}
