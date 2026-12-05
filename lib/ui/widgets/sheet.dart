/// One kind of window for the whole app: a sheet that comes up from the
/// bottom, with the same header, spacing and buttons everywhere.
library;

import 'package:flutter/material.dart';

import '../../app/settings.dart';
import '../../app/theme.dart';

/// Space around the content of every sheet.
const kSheetPad = EdgeInsets.fromLTRB(18, 0, 18, 16);

/// Shows a sheet built by [builder]. [wide] sheets (lists, forms with a lot of
/// text) get more room on a computer.
Future<T?> showSheet<T>(BuildContext context, {required WidgetBuilder builder, bool wide = false}) {
  return showModalBottomSheet<T>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: BoxConstraints(maxWidth: wide ? 720 : 600),
    builder: (c) => Padding(
      // Keeps fields above the on-screen keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * .9),
        child: builder(c),
      ),
    ),
  );
}

/// The standard body of a sheet: header, scrolling content, buttons.
class SheetBody extends StatelessWidget {
  const SheetBody({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    required this.children,
    this.actions,
    this.upper = true,
  });

  /// False for names the user typed, shown as they are.
  final bool upper;
  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final List<Widget> children;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: kSheetPad,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SheetHeader(title: title, subtitle: subtitle, leading: leading, trailing: trailing, upper: upper),
          const SizedBox(height: 14),
          Flexible(
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children),
            ),
          ),
          if (actions != null) ...[const SizedBox(height: 16), actions!],
        ]),
      ),
    );
  }
}

/// Title row of a sheet: an icon (or the ">" prompt) and the title.
class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.title, this.subtitle, this.leading, this.trailing, this.upper = true});
  final bool upper;
  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Row(children: [
      SizedBox(
        width: 36,
        child: Center(child: leading ?? Text('>', style: pixelStyle(size: 14, color: cs.primary))),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          upper
              ? Text(title.toUpperCase(), style: pixelStyle(size: 12.5, color: cs.onSurface), maxLines: 2)
              : Text(title,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: cs.onSurface),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(subtitle!,
                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant), maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
        ]),
      ),
      ?trailing,
    ]);
  }
}

/// Cancel and confirm, side by side, the same in every sheet.
class SheetActions extends StatelessWidget {
  const SheetActions({super.key, required this.ok, required this.onOk, this.danger = false, this.cancel});
  final String ok;
  final VoidCallback? onOk;
  final bool danger;
  final String? cancel;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Row(children: [
      Expanded(
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
          onPressed: () => Navigator.pop(context),
          child: Text(cancel ?? tr('Annulla', 'Cancel')),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
            backgroundColor: danger ? cs.error : null,
            foregroundColor: danger ? cs.onError : null,
          ),
          onPressed: onOk,
          child: Text(ok),
        ),
      ),
    ]);
  }
}

/// A plain paragraph in a sheet.
class SheetText extends StatelessWidget {
  const SheetText(this.text, {super.key, this.small = false});
  final String text;
  final bool small;
  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(
          height: 1.45,
          fontSize: small ? 12.5 : 14,
          color: small ? context.cs.onSurfaceVariant : null,
        ),
      );
}

/// Asks to confirm something. True only if confirmed.
Future<bool> confirmSheet(
  BuildContext context, {
  required String title,
  required String body,
  required String ok,
  IconData icon = Icons.help_outline,
  bool danger = false,
}) async {
  final yes = await showSheet<bool>(
    context,
    builder: (c) => SheetBody(
      title: title,
      leading: Icon(icon, color: danger ? c.cs.error : c.cs.primary),
      actions: SheetActions(ok: ok, danger: danger, onOk: () => Navigator.pop(c, true)),
      children: [SheetText(body)],
    ),
  );
  return yes == true;
}

/// Asks for a short text, such as a file name. Null if cancelled.
Future<String?> askTextSheet(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
  String? hint,
  String? suffix,
  String? note,
  required String ok,
  IconData icon = Icons.edit_outlined,
}) {
  final c = TextEditingController(text: initial);
  return showSheet<String>(
    context,
    builder: (ctx) => SheetBody(
      title: title,
      leading: Icon(icon, color: ctx.cs.primary),
      actions: SheetActions(ok: ok, onOk: () => Navigator.pop(ctx, c.text)),
      children: [
        TextField(
          controller: c,
          autofocus: true,
          autocorrect: false,
          decoration: InputDecoration(labelText: label, hintText: hint, suffixText: suffix),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        if (note != null) ...[const SizedBox(height: 10), SheetText(note, small: true)],
      ],
    ),
  );
}

/// A row in a sheet that leads somewhere (icon, title, optional subtitle).
class SheetRow extends StatelessWidget {
  const SheetRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.color,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final c = color ?? cs.onSurface;
    return ListTile(
      enabled: onTap != null,
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      minLeadingWidth: 36,
      horizontalTitleGap: 10,
      shape: RoundedRectangleBorder(borderRadius: appLook.br(10)),
      leading: SizedBox(width: 36, child: Center(child: Icon(icon, color: color ?? cs.onSurfaceVariant))),
      title: Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: c)),
      subtitle: subtitle == null ? null : Text(subtitle!, style: const TextStyle(fontSize: 12.5, height: 1.3)),
      trailing: trailing ?? const Icon(Icons.chevron_right, size: 20),
      onTap: onTap,
    );
  }
}
