/// Settings and personalisation, in the same style as Basil.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../app/config.dart';
import '../app/settings.dart';
import '../app/theme.dart';
import '../content/legal.dart';
import '../model/program.dart';
import '../platform/io.dart';
import 'diagram.dart';
import 'widgets/logo.dart';
import 'widgets/sheet.dart';
import 'widgets/theme_reveal.dart';

Widget _section(BuildContext context, String t) => Padding(
  padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
  child: Text(t.toUpperCase(), style: pixelStyle(size: 11, color: context.cs.primary)),
);

Widget _label(String t) => Padding(
  padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
  child: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
);

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final cs = context.cs;
        return Scaffold(
          appBar: AppBar(title: Text(tr('Impostazioni', 'Settings'))),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 32),
                children: [
                  _section(context, tr('Aspetto', 'Appearance')),
                  SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: const Icon(Icons.dark_mode_outlined, size: 18),
                        label: Text(tr('Scuro', 'Dark')),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: const Icon(Icons.light_mode_outlined, size: 18),
                        label: Text(tr('Chiaro', 'Light')),
                      ),
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: const Icon(Icons.brightness_auto_outlined, size: 18),
                        label: Text(tr('Auto', 'Auto')),
                      ),
                    ],
                    selected: {s.themeMode},
                    onSelectionChanged: (v) => switchTheme(context, v.first),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'it', label: Text('Italiano')),
                      ButtonSegment(value: 'en', label: Text('English')),
                    ],
                    selected: {s.lang},
                    onSelectionChanged: (v) => switchLang(context, v.first),
                  ),
                  const SizedBox(height: 6),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    leading: Icon(Icons.palette_outlined, color: cs.primary),
                    title: Text(tr('Personalizza', 'Personalise'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(tr('Colori, blocchi, frecce, caratteri, forme', 'Colours, blocks, arrows, fonts, shapes')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PersonalizeScreen())),
                  ),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: Text(tr('Animazioni', 'Animations')),
                    subtitle: Text(tr('Transizioni ed effetti', 'Transitions and effects')),
                    value: s.animations,
                    onChanged: s.setAnimations,
                  ),
                  _section(context, tr('Privacy e informazioni', 'Privacy & info')),
                  _tile(
                    context,
                    Icons.shield_outlined,
                    tr('Informativa sulla privacy', 'Privacy Policy'),
                    () => openLegal(context, privacyDoc),
                  ),
                  _tile(
                    context,
                    Icons.gavel_outlined,
                    tr('Termini di utilizzo', 'Terms of Use'),
                    () => openLegal(context, termsDoc),
                  ),
                  if (kDonateUrl.isNotEmpty)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: Icon(Icons.coffee_outlined, color: context.bc.accent),
                      title: Text(tr('Offrimi un caffè', 'Buy me a coffee'), style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(
                        tr(
                          'Facoltativo, mai obbligatorio. $kAppName resta gratis e completo per tutti, la donazione non sblocca nulla.',
                          'Optional, never required. $kAppName stays free and complete for everyone, a donation unlocks nothing.',
                        ),
                      ),
                      trailing: const Icon(Icons.open_in_new, size: 18),
                      onTap: () => openExternal(kDonateUrl),
                    ),
                  _linkTile(
                    context,
                    Icons.bug_report_outlined,
                    tr('Segnala un problema o un’idea', 'Report a problem or an idea'),
                    kIssuesUrl,
                  ),
                  _linkTile(context, Icons.code, tr('Codice sorgente su GitHub', 'Source code on GitHub'), kRepoUrl),
                  _tile(
                    context,
                    Icons.description_outlined,
                    tr('Licenze', 'Licences'),
                    () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LicencesScreen())),
                  ),
                  _tile(context, Icons.delete_forever_outlined, tr('Cancella tutti i dati', 'Delete all data'), () async {
                    final ok = await confirmSheet(
                      context,
                      title: tr('Cancellare tutti i dati?', 'Delete all data?'),
                      body: tr(
                        'Impostazioni e programmi salvati in questo browser verranno eliminati, anche il diagramma aperto. Non si può annullare. I file .fprg scaricati restano.',
                        'Settings and programs saved in this browser will be removed, the open diagram too. This cannot be undone. Downloaded .fprg files stay.',
                      ),
                      ok: tr('Cancella', 'Delete'),
                      icon: Icons.delete_forever_outlined,
                      danger: true,
                    );
                    if (ok) {
                      s.clearAll();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              tr(
                                'Dati cancellati. Ricaricare la pagina per ripartire da zero.',
                                'Data deleted. Reload the page to start from scratch.',
                              ),
                            ),
                          ),
                        );
                      }
                    }
                  }, danger: true),
                  const SizedBox(height: 26),
                  Center(
                    child: Column(
                      children: [
                        const AlgoryLogo(size: 28),
                        const SizedBox(height: 8),
                        Text(
                          'v$kAppVersion · ${tr('nessun tracciamento, nessun dato raccolto', 'no tracking, no data collected')}',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Opens an outside page in a new tab.
  Widget _linkTile(BuildContext context, IconData icon, String title, String url) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
    leading: Icon(icon),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(url.replaceFirst('https://', ''), style: const TextStyle(fontSize: 11)),
    trailing: const Icon(Icons.open_in_new, size: 18),
    onTap: () => openExternal(url),
  );

  Widget _tile(BuildContext context, IconData icon, String title, VoidCallback onTap, {bool danger = false}) {
    final c = danger ? context.bc.bad : context.cs.onSurface;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(icon, color: c),
      title: Text(
        title,
        style: TextStyle(color: c, fontWeight: FontWeight.w600),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

/// Colours, diagram, blocks, fonts and shapes. Every change applies at once.
class PersonalizeScreen extends StatelessWidget {
  const PersonalizeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final look = s.look;
        final cs = context.cs;
        void set(Look l) => s.setLook(l);
        return Scaffold(
          appBar: AppBar(
            title: Text(tr('Personalizza', 'Personalise')),
            actions: [
              TextButton.icon(
                onPressed: look == const Look() ? null : () => set(const Look()),
                icon: const Icon(Icons.restart_alt, size: 18),
                label: Text(tr('Ripristina', 'Reset')),
              ),
              const SizedBox(width: 6),
            ],
          ),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              // The preview stays in view while the options scroll.
              child: Column(
                children: [
                  const Padding(padding: EdgeInsets.fromLTRB(14, 4, 14, 0), child: _Preview()),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 40),
                      children: [
                        _section(context, tr('Colori', 'Colours')),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final p in kPalettes)
                              _Swatch(
                                name: tr(p.it, p.en),
                                look: look.copyWith(palette: p.id),
                                selected: look.palette == p.id,
                                onTap: () => set(look.copyWith(palette: p.id)),
                              ),
                            _Swatch(
                              name: tr('Su misura', 'Custom'),
                              look: look.copyWith(palette: 'custom'),
                              selected: look.palette == 'custom',
                              rainbow: true,
                              onTap: () => set(look.copyWith(palette: 'custom')),
                            ),
                          ],
                        ),
                        if (look.palette == 'custom') ...[
                          _label(tr('Tonalità', 'Hue')),
                          _HueSlider(
                            value: look.customHue,
                            onChanged: (v) => set(look.copyWith(customHue: v.roundToDouble())),
                          ),
                        ],
                        _switch(
                          tr('Nero assoluto', 'Pure black'),
                          tr(
                            'Sfondo nero pieno nel tema scuro, ottimo sugli schermi OLED',
                            'Solid black background in dark mode, great on OLED screens',
                          ),
                          look.pureBlack,
                          (v) => set(look.copyWith(pureBlack: v)),
                        ),
                        _switch(
                          tr('Bagliore', 'Glow'),
                          tr(
                            'Alone luminoso sul logo e sul blocco in esecuzione',
                            'Soft light around the logo and the running block',
                          ),
                          look.glow,
                          (v) => set(look.copyWith(glow: v)),
                        ),
                        _section(context, tr('Diagramma', 'Diagram')),
                        _label(tr('Sfondo', 'Background')),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final (id, icon, it, en) in const [
                              ('dots', Icons.more_horiz, 'Puntini', 'Dots'),
                              ('grid', Icons.grid_on, 'Quadretti', 'Grid'),
                              ('none', Icons.crop_square, 'Nessuno', 'None'),
                            ])
                              ChoiceChip(
                                avatar: Icon(icon, size: 18),
                                label: Text(tr(it, en)),
                                selected: look.canvas == id,
                                showCheckmark: false,
                                onSelected: (_) => set(look.copyWith(canvas: id)),
                              ),
                          ],
                        ),
                        _label(tr('Colore dei blocchi', 'Block colours')),
                        _seg<String>(
                          {
                            'classic': tr('Classici', 'Classic'),
                            'color': tr('Vivaci', 'Bright'),
                            'tone': tr('Del tema', 'Theme'),
                          },
                          look.blocks,
                          (v) => set(look.copyWith(blocks: v)),
                        ),
                        _label(tr('Carattere dei blocchi', 'Block font')),
                        _fontSeg(look.diagramFont, (v) => set(look.copyWith(diagramFont: v)), 'x = x + 1', const [
                          ('sans', 'Normale', 'Normal'),
                          ('mono', 'Mono', 'Mono'),
                          ('term', 'Terminale', 'Terminal'),
                        ]),
                        _label(tr('Dimensione dei blocchi', 'Block size')),
                        _seg<String>(
                          {'s': tr('Piccoli', 'Small'), 'm': tr('Medi', 'Medium'), 'l': tr('Grandi', 'Large')},
                          look.blockSize,
                          (v) => set(look.copyWith(blockSize: v)),
                        ),
                        _label(tr('Spazio tra i blocchi', 'Space between blocks')),
                        _seg<String>(
                          {
                            'compact': tr('Compatto', 'Compact'),
                            'normal': tr('Normale', 'Normal'),
                            'wide': tr('Arioso', 'Roomy'),
                          },
                          look.spacing,
                          (v) => set(look.copyWith(spacing: v)),
                        ),
                        _label(tr('Frecce', 'Arrows')),
                        _seg<String>(
                          {'solid': tr('Piene', 'Solid'), 'open': tr('Aperte', 'Open'), 'small': tr('Piccole', 'Small')},
                          look.arrow,
                          (v) => set(look.copyWith(arrow: v)),
                        ),
                        _label(tr('Spessore delle linee', 'Line thickness')),
                        _seg<String>(
                          {'thin': tr('Sottili', 'Thin'), 'normal': tr('Normali', 'Normal'), 'thick': tr('Spesse', 'Thick')},
                          look.lineWidth,
                          (v) => set(look.copyWith(lineWidth: v)),
                        ),
                        _section(context, tr('Caratteri', 'Fonts')),
                        _label(tr('Titoli', 'Headings')),
                        _fontSeg(look.titleFont, (v) => set(look.copyWith(titleFont: v)), 'Algory', const [
                          ('pixel', 'Pixel', 'Pixel'),
                          ('term', 'Terminale', 'Terminal'),
                          ('mono', 'Mono', 'Mono'),
                          ('sans', 'Normale', 'Normal'),
                        ]),
                        _label(tr('Testo dell\'app', 'App text')),
                        _seg<String>(
                          {'sans': tr('Normale', 'Normal'), 'mono': 'Mono'},
                          look.bodyFont,
                          (v) => set(look.copyWith(bodyFont: v)),
                        ),
                        _label(tr('Dimensione testo', 'Text size')),
                        _seg<double>(
                          {.9: 'S', 1.0: 'M', 1.15: 'L', 1.3: 'XL'},
                          look.textScale,
                          (v) => set(look.copyWith(textScale: v)),
                        ),
                        _section(context, tr('Forme', 'Shapes')),
                        _label(tr('Angoli', 'Corners')),
                        _seg<int>(
                          {0: tr('Squadrati', 'Square'), 1: tr('Morbidi', 'Soft'), 2: tr('Tondi', 'Round')},
                          look.corners,
                          (v) => set(look.copyWith(corners: v)),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          tr('Le scelte restano solo su questo dispositivo.', 'Your choices stay on this device only.'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _switch(String title, String sub, bool v, ValueChanged<bool> f) => SwitchListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
    title: Text(title),
    subtitle: Text(sub),
    value: v,
    onChanged: f,
  );

  Widget _seg<T>(Map<T, String> items, T value, ValueChanged<T> f) => SizedBox(
    width: double.infinity,
    child: SegmentedButton<T>(
      showSelectedIcon: false,
      segments: [for (final e in items.entries) ButtonSegment(value: e.key, label: Text(e.value, maxLines: 1))],
      selected: {value},
      onSelectionChanged: (v) => f(v.first),
    ),
  );

  Widget _fontSeg(String value, ValueChanged<String> f, String sample, List<(String, String, String)> ids) {
    TextStyle st(String id) => TextStyle(
      fontFamily: fontFor(id),
      fontSize: 13 * titleScale(id),
      fontWeight: id == 'mono' ? FontWeight.w800 : null,
      fontFeatures: const [FontFeature.disable('calt'), FontFeature.disable('liga')],
    );
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        segments: [
          for (final (id, it, en) in ids)
            ButtonSegment(
              value: id,
              label: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(sample, style: st(id), maxLines: 1, overflow: TextOverflow.fade, softWrap: false),
                  Text(tr(it, en), style: const TextStyle(fontSize: 10)),
                ],
              ),
            ),
        ],
        selected: {value},
        onSelectionChanged: (v) => f(v.first),
      ),
    );
  }
}

/// A small live diagram drawn with the current look.
class _Preview extends StatelessWidget {
  const _Preview();

  static final _sample = Program(
    body: [
      DeclareNode(names: 'n', type: VType.integer),
      AssignNode(variable: 'n', expression: '1'),
      WhileNode(
        expression: 'n <= 3',
        body: [
          OutputNode(expression: 'n'),
          AssignNode(variable: 'n', expression: 'n + 1'),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final layout = DiagramLayout(_sample, textColor: BlockColors.text(cs), labelColor: cs.onSurface);
    return Container(
      height: MediaQuery.sizeOf(context).height < 700 ? 170 : 220,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: appLook.br(10),
        border: Border.all(color: cs.outline),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, c) {
                // Close enough to see blocks, arrows and lines: centred on the loop.
            const s = .85;
            final loop = layout.rects[_sample.body[2]]!;
            final o = Offset(c.maxWidth / 2 + 30, c.maxHeight / 2) - loop.center * s;
            return CustomPaint(
                  painter: DiagramPainter(
                    layout: layout,
                    cs: cs,
                    xf: ValueNotifier((s, o)),
                    showHots: false,
                    current: _sample.body[2],
                    pattern: appLook.canvas,
                  ),
                );
              },
            ),
          ),
          const Positioned(left: 14, top: 12, child: AlgoryLogo(size: 24)),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.name, required this.look, required this.selected, required this.onTap, this.rainbow = false});
  final String name;
  final Look look;
  final bool selected;
  final VoidCallback onTap;
  final bool rainbow;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = buildTheme(Theme.of(context).brightness, look);
    final main = t.colorScheme.primary;
    return Semantics(
      selected: selected,
      button: true,
      label: name,
      child: InkWell(
        onTap: onTap,
        borderRadius: appLook.br(6),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 92,
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
          decoration: BoxDecoration(
            color: t.extension<AppColors>()!.panel,
            borderRadius: appLook.br(6),
            border: Border.all(color: selected ? cs.primary : cs.outlineVariant, width: selected ? 2 : 1),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (rainbow)
                    Container(
                      width: 46,
                      height: 22,
                      decoration: BoxDecoration(
                        borderRadius: appLook.br(4),
                        gradient: LinearGradient(
                          colors: [for (var h = 0; h <= 360; h += 60) HSLColor.fromAHSL(1, h.toDouble(), .9, .55).toColor()],
                        ),
                      ),
                    )
                  else ...[
                    _dot(main),
                    _dot(t.colorScheme.secondary),
                    _dot(t.extension<AppColors>()!.accent),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: t.colorScheme.onSurface),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(Color c) => Container(
    width: 14,
    height: 22,
    margin: const EdgeInsets.symmetric(horizontal: 1.5),
    decoration: BoxDecoration(color: c, borderRadius: appLook.br(3)),
  );
}

class _HueSlider extends StatelessWidget {
  const _HueSlider({required this.value, required this.onChanged});
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned(
          left: 24,
          right: 24,
          child: Container(
            height: 10,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(5),
              gradient: LinearGradient(
                colors: [for (var h = 0; h <= 360; h += 30) HSLColor.fromAHSL(1, h.toDouble(), .85, .55).toColor()],
              ),
            ),
          ),
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: Colors.transparent,
            inactiveTrackColor: Colors.transparent,
            thumbColor: HSLColor.fromAHSL(1, value, .85, .55).toColor(),
          ),
          child: Slider(value: value, min: 0, max: 359, onChanged: onChanged),
        ),
      ],
    );
  }
}

/// Opens the privacy policy or the terms as a page.
void openLegal(BuildContext context, LegalDoc Function() doc) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LegalScreen(doc: doc)));
}

class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.doc});
  final LegalDoc Function() doc;

  @override
  Widget build(BuildContext context) {
    final d = doc();
    final cs = context.cs;
    return Scaffold(
      appBar: AppBar(title: Text(d.title)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: SelectionArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.bc.panelHi,
                    borderRadius: appLook.br(10),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Text(d.intro, style: const TextStyle(height: 1.5)),
                ),
                for (final s in d.sections) ...[
                  const SizedBox(height: 20),
                  Text(
                    s.heading,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(color: cs.primary, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  for (final p in s.paragraphs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(p, style: const TextStyle(height: 1.55, fontSize: 14)),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Algory's own licences, with the full component list one tap away.
class LicencesScreen extends StatelessWidget {
  const LicencesScreen({super.key});

  static const _mit =
      'MIT License\n\nCopyright (c) 2026 biagio11\n\n'
      'Permission is hereby granted, free of charge, to any person obtaining a copy of this software '
      'and associated documentation files (the "Software"), to deal in the Software without restriction, '
      'including without limitation the rights to use, copy, modify, merge, publish, distribute, '
      'sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is '
      'furnished to do so, subject to the following conditions:\n\n'
      'The above copyright notice and this permission notice shall be included in all copies or '
      'substantial portions of the Software.\n\n'
      'THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT '
      'NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND '
      'NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, '
      'DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT '
      'OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.';

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    Widget item(String title, String sub, Future<String> Function() text) => Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        shape: const Border(),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(sub, style: const TextStyle(fontSize: 12)),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        children: [
          FutureBuilder<String>(
            future: text(),
            builder: (context, s) => SelectableText(s.data ?? '...', style: monoStyle(size: 11, color: cs.onSurfaceVariant)),
          ),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(tr('Licenze', 'Licences'))),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              const Center(child: AlgoryLogo(size: 28)),
              const SizedBox(height: 6),
              Center(child: Text('v$kAppVersion', style: Theme.of(context).textTheme.bodySmall)),
              const SizedBox(height: 16),
              item(kAppName, 'MIT', () async => _mit),
              item('Roboto', 'Apache License 2.0', () => rootBundle.loadString('assets/fonts/roboto_license.txt')),
              item(
                'JetBrains Mono',
                'SIL Open Font License 1.1',
                () => rootBundle.loadString('assets/fonts/OFL-JetBrainsMono.txt'),
              ),
              item('VT323', 'SIL Open Font License 1.1', () => rootBundle.loadString('assets/fonts/OFL-VT323.txt')),
              item('Silkscreen', 'SIL Open Font License 1.1', () => rootBundle.loadString('assets/fonts/OFL-Silkscreen.txt')),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                onPressed: () => showLicensePage(
                  context: context,
                  applicationName: kAppName,
                  applicationVersion: kAppVersion,
                  applicationIcon: const Padding(padding: EdgeInsets.all(12), child: PixelLogo(size: 48)),
                ),
                icon: const Icon(Icons.list_alt),
                label: Text(tr('Tutti i componenti (Flutter e pacchetti)', 'All components (Flutter and packages)')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
