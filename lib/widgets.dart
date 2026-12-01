import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// iOS-Systemfarben (Apple HIG)
class Hig {
  static const blue = Color(0xFF0A84FF);
  static const green = Color(0xFF34C759);
  static const orange = Color(0xFFFF9F0A);
  static const red = Color(0xFFFF3B30);
  static const teal = Color(0xFF5AC8FA);
  static const indigo = Color(0xFF5E5CE6);
  static const grey = Color(0xFF8E8E93);

  static Color groupedBg(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);
  static Color card(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark ? const Color(0xFF1C1C1E) : Colors.white;
  static Color fill(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark ? const Color(0xFF2C2C2E) : const Color(0xFFE9E9EE);
  static Color secondary(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark ? const Color(0xFF98989F) : const Color(0xFF6C6C70);
  static Color separator(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark ? const Color(0xFF38383A) : const Color(0xFFD1D1D6);
}

/// Halbtransparente „Material“-Fläche mit Unschärfe (wie iOS-Leisten).
class Glass extends StatelessWidget {
  final Widget child;
  final BorderRadius radius;
  final EdgeInsetsGeometry? padding;
  const Glass({super.key, required this.child, this.radius = const BorderRadius.all(Radius.circular(16)), this.padding});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [BoxShadow(blurRadius: 14, offset: Offset(0, 3), color: Color(0x22000000))],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: dark ? const Color(0xCC1C1C1E) : const Color(0xD9FFFFFF),
              borderRadius: radius,
              border: Border.all(color: dark ? const Color(0x33FFFFFF) : const Color(0x14000000), width: 0.6),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class GlassCircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String tooltip;
  final bool active;
  final Widget? child;
  const GlassCircleButton({super.key, required this.icon, required this.onTap, required this.tooltip, this.active = false, this.child});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Glass(
        radius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Center(child: child ?? Icon(icon, size: 22, color: active ? Hig.blue : Theme.of(context).colorScheme.onSurface)),
          ),
        ),
      ),
    );
  }
}

/// Abschnitt mit Überschrift im Stil einer gruppierten iOS-Liste.
class Section extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  const Section({super.key, required this.title, required this.child, this.trailing, this.padding = const EdgeInsets.only(top: 22)});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8, right: 4),
          child: Row(children: [
            Expanded(
              child: Text(title,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
            ),
            if (trailing != null) trailing!,
          ]),
        ),
        child,
      ]),
    );
  }
}

class CardBox extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const CardBox({super.key, required this.child, this.padding = const EdgeInsets.all(14)});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(color: Hig.card(context), borderRadius: BorderRadius.circular(14)),
      child: child,
    );
  }
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  final bool filled;
  const Pill(this.text, {super.key, required this.color, this.icon, this.filled = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: filled ? color : color.withAlpha(36),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: filled ? Colors.white : color),
          const SizedBox(width: 4),
        ],
        Text(text,
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: filled ? Colors.white : color)),
      ]),
    );
  }
}

class ScoreBadge extends StatelessWidget {
  final double? score;
  final Color color;
  final double size;
  const ScoreBadge({super.key, required this.score, required this.color, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size * 0.3)),
      alignment: Alignment.center,
      child: Text(
        score == null ? '–' : score!.round().toString(),
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.4, letterSpacing: -0.5),
      ),
    );
  }
}

/// Großer runder Aktionsknopf wie in Apple Karten (Route, Website …).
class ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;
  const ActionTile({super.key, required this.icon, required this.label, required this.onTap, this.primary = false});

  @override
  Widget build(BuildContext context) {
    final bg = primary ? Hig.blue : Hig.card(context);
    final fg = primary ? Colors.white : Hig.blue;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: fg, size: 22),
            const SizedBox(height: 4),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final String? sub;
  final IconData icon;
  final Color color;
  final Widget? extra;
  const StatTile({super.key, required this.label, required this.value, this.sub, required this.icon, required this.color, this.extra});

  @override
  Widget build(BuildContext context) {
    return CardBox(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 5),
          Expanded(
            child: Text(label.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Hig.secondary(context), letterSpacing: 0.3)),
          ),
        ]),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
        ),
        if (sub != null)
          Text(sub!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: Hig.secondary(context))),
        if (extra != null) ...[const SizedBox(height: 8), extra!],
      ]),
    );
  }
}

/// Zwei Kacheln nebeneinander.
class TileGrid extends StatelessWidget {
  final List<Widget> children;
  const TileGrid({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += 2) {
      rows.add(Padding(
        padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: children[i]),
            const SizedBox(width: 10),
            Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox()),
          ]),
        ),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

class LinkRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final bool last;
  const LinkRow({super.key, required this.icon, required this.title, this.subtitle, required this.onTap, this.last = false});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: Hig.separator(context), width: 0.5)),
        ),
        child: Row(children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: Hig.blue.withAlpha(30), borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 17, color: Hig.blue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500)),
              if (subtitle != null)
                Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: Hig.secondary(context))),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: Hig.secondary(context)),
        ]),
      ),
    );
  }
}

class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.only(top: 7, bottom: 6),
        width: 38,
        height: 5,
        decoration: BoxDecoration(color: Hig.separator(context), borderRadius: BorderRadius.circular(3)),
      ),
    );
  }
}

class CircleIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final Color? color;
  const CircleIconButton({super.key, required this.icon, required this.onTap, required this.tooltip, this.color});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Hig.fill(context),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 32, height: 32, child: Icon(icon, size: 18, color: color ?? Hig.secondary(context))),
        ),
      ),
    );
  }
}

Future<void> openUrl(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Link konnte nicht geöffnet werden')));
  }
}

/// „Auf gut Glück“-Suche: öffnet direkt das erste Ergebnis.
String luckyUrl(String query) => 'https://duckduckgo.com/?q=${Uri.encodeQueryComponent('\\ $query')}';
