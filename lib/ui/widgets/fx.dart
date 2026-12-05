import 'package:flutter/material.dart';

import '../../app/settings.dart';
import '../../app/theme.dart';

bool animationsOn(BuildContext context) =>
    AppSettings.instance.animations && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

/// Fades and slides its child in when first built.
class Appear extends StatelessWidget {
  const Appear({super.key, required this.child, this.delay = 0});
  final Widget child;
  final int delay;

  @override
  Widget build(BuildContext context) {
    if (!animationsOn(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 320 + delay),
      curve: Interval(delay / (320 + delay), 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 14), child: child),
      ),
    );
  }
}

/// Bordered panel with an optional terminal-style header ("> TITLE").
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.title, this.trailing, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final String? title;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Container(
      decoration: BoxDecoration(
        color: context.bc.panel.withAlpha(context.isDark ? 235 : 245),
        borderRadius: appLook.br(6),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (title != null) SectionHeader(title!, trailing: trailing),
        Padding(padding: padding, child: child),
      ]),
    );
  }
}

/// "> TITLE" header used by panels and sheets.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing, this.border = true});
  final String title;
  final Widget? trailing;
  final bool border;
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
      decoration: border ? BoxDecoration(border: Border(bottom: BorderSide(color: cs.outlineVariant))) : null,
      child: Row(children: [
        Text('>', style: pixelStyle(size: 12, color: cs.primary)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(title.toUpperCase(),
              overflow: TextOverflow.ellipsis, style: pixelStyle(size: 11, color: cs.onSurfaceVariant)),
        ),
        ?trailing,
      ]),
    );
  }
}
