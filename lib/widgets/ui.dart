import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../config/theme.dart';

/// The app's shared building blocks.
///
/// Kept in one file so the visual language stays consistent: if a card's
/// corner radius or a pill's padding needs to change, it changes once rather
/// than in nine screens that have slowly drifted apart.

/// A surface. Soft shadow instead of a border — lighter and more modern,
/// and it still reads at large accessibility text sizes where a 1px line
/// starts to look mean.
class RCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? tint;

  const RCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    final body = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: tint ?? context.surface,
        borderRadius: BorderRadius.circular(RydaTheme.radius),
        boxShadow: context.isDark ? null : RydaTheme.shadow(),
        border: context.isDark ? Border.all(color: context.hairline) : null,
      ),
      child: child,
    );
    if (onTap == null) return body;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap!();
        },
        borderRadius: BorderRadius.circular(RydaTheme.radius),
        child: body,
      ),
    );
  }
}

/// The one loud surface per screen. Used for the thing that matters most --
/// the current job, the online state — and nothing else.
///
/// Flat brand fill, no ramp: it has to sit next to the app icon on a home
/// screen and read as the same colour.
class RBrandCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;

  const RBrandCard({super.key, required this.child, this.onTap});

  @override
  Widget build(BuildContext context) {
    final body = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: RydaTheme.brand,
        borderRadius: BorderRadius.circular(RydaTheme.radius),
        boxShadow: [
          BoxShadow(
            color: RydaTheme.brand.withValues(alpha: .32),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
    if (onTap == null) return body;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap!();
        },
        borderRadius: BorderRadius.circular(RydaTheme.radius),
        child: body,
      ),
    );
  }
}

/// A small status chip.
class RPill extends StatelessWidget {
  final String text;
  final Color colour;
  final IconData? icon;
  final bool solid;

  const RPill(this.text,
      {super.key, this.colour = RydaTheme.brand, this.icon, this.solid = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: solid ? colour : colour.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: solid ? Colors.white : colour),
            const SizedBox(width: 5),
          ],
          Text(
            text.toUpperCase(),
            style: RydaTheme.label
                .copyWith(color: solid ? Colors.white : colour),
          ),
        ],
      ),
    );
  }
}

/// A labelled row inside a card.
class RDetail extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColour;

  const RDetail(
      {super.key,
      required this.icon,
      required this.label,
      required this.value,
      this.valueColour});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 32,
            width: 32,
            decoration: BoxDecoration(
              color: context.isDark
                  ? RydaTheme.darkCanvas
                  : RydaTheme.canvas,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 16, color: context.subtle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: RydaTheme.caption.copyWith(color: context.subtle)),
                const SizedBox(height: 2),
                Text(value,
                    style: RydaTheme.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: valueColour ?? context.foreground)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Loading placeholder. A shimmering block of roughly the right shape tells
/// a rider "your list is coming"; a centred spinner tells them nothing.
class RSkeleton extends StatefulWidget {
  final double height;
  final double? width;
  final double radius;

  const RSkeleton(
      {super.key, this.height = 16, this.width, this.radius = 8});

  @override
  State<RSkeleton> createState() => _RSkeletonState();
}

class _RSkeletonState extends State<RSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Container(
        height: widget.height,
        width: widget.width,
        decoration: BoxDecoration(
          color: (context.isDark ? RydaTheme.darkLine : RydaTheme.line)
              .withValues(alpha: .45 + (_controller.value * .45)),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// Card-shaped skeleton used while the pool loads.
class RSkeletonCard extends StatelessWidget {
  const RSkeletonCard({super.key});

  @override
  Widget build(BuildContext context) => RCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            RSkeleton(height: 20, width: 140),
            SizedBox(height: 16),
            RSkeleton(height: 12, width: 200),
            SizedBox(height: 10),
            RSkeleton(height: 12, width: 160),
            SizedBox(height: 20),
            RSkeleton(height: 48, radius: 12),
          ],
        ),
      );
}

/// Empty and success states.
///
/// The illustrations are authored here as inline SVG rather than downloaded:
/// it keeps the licensing clean, adds no binary assets to the repo, and lets
/// each drawing take its colours from the live theme so they never clash
/// after a palette change.
class RIllustration extends StatelessWidget {
  final String svg;
  final double size;

  const RIllustration(this.svg, {super.key, this.size = 150});

  @override
  Widget build(BuildContext context) =>
      SvgPicture.string(svg, width: size, height: size);

  static String emptyPool(Color accent, Color faint) => '''
<svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">
  <circle cx="100" cy="100" r="82" fill="${_hex(faint)}"
          fill-opacity="${_opacity(faint)}"/>
  <rect x="56" y="74" width="88" height="62" rx="10"
        fill="none" stroke="${_hex(accent)}" stroke-width="5"/>
  <path d="M56 94h88" stroke="${_hex(accent)}" stroke-width="5"
        stroke-linecap="round"/>
  <path d="M86 74V60a14 14 0 0 1 28 0v14" fill="none"
        stroke="${_hex(accent)}" stroke-width="5" stroke-linecap="round"/>
  <circle cx="100" cy="114" r="7" fill="${_hex(accent)}" opacity=".45"/>
</svg>''';

  static String delivered(Color accent, Color faint) => '''
<svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">
  <circle cx="100" cy="100" r="82" fill="${_hex(faint)}"
          fill-opacity="${_opacity(faint)}"/>
  <path d="M66 102l22 23 46-50" fill="none" stroke="${_hex(accent)}"
        stroke-width="12" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''';

  static String offline(Color accent, Color faint) => '''
<svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">
  <circle cx="100" cy="100" r="82" fill="${_hex(faint)}"
          fill-opacity="${_opacity(faint)}"/>
  <path d="M62 112a40 40 0 0 1 76 0" fill="none" stroke="${_hex(accent)}"
        stroke-width="6" stroke-linecap="round" opacity=".45"/>
  <path d="M78 126a24 24 0 0 1 44 0" fill="none" stroke="${_hex(accent)}"
        stroke-width="6" stroke-linecap="round" opacity=".7"/>
  <circle cx="100" cy="140" r="6" fill="${_hex(accent)}"/>
  <path d="M60 60l80 80" stroke="${_hex(accent)}" stroke-width="7"
        stroke-linecap="round"/>
</svg>''';

  static String _hex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  /// Alpha, as a separate SVG attribute.
  ///
  /// _hex() emits RGB only, so a translucent colour silently rendered
  /// SOLID -- and because these backdrops are a faint tint of the very
  /// colour drawn on top of them, the artwork vanished into its own
  /// background. The completion screen showed a plain green disc where a
  /// tick should have been. Opacity has to travel separately or not at
  /// all.
  static String _opacity(Color c) => c.a.toStringAsFixed(3);
}

/// A full empty state: picture, headline, explanation, optional action.
class REmptyState extends StatelessWidget {
  final String svg;
  final String title;
  final String message;
  final Widget? action;

  const REmptyState({
    super.key,
    required this.svg,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RIllustration(svg),
              const SizedBox(height: 26),
              Text(title,
                  textAlign: TextAlign.center,
                  style: RydaTheme.title.copyWith(color: context.foreground)),
              const SizedBox(height: 8),
              Text(message,
                  textAlign: TextAlign.center,
                  style: RydaTheme.body.copyWith(color: context.subtle)),
              if (action != null) ...[
                const SizedBox(height: 26),
                action!,
              ],
            ],
          ),
        ),
      );
}
