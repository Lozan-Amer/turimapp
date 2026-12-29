// AI-assisted (Claude). Needs human review.
import 'dart:math' show pi;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The top of every page: the awning of a shop, with the title on it. The
/// title stays above the content, also on a wide screen.
class PageBar extends StatelessWidget implements PreferredSizeWidget {
  const PageBar({this.title, this.actions, super.key});

  static const _titleHeight = 56.0;
  static const _edgeHeight = 20.0;

  final String? title;
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(_titleHeight + _edgeHeight);

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _Awning(Theme.of(context).colorScheme.tertiary, _edgeHeight),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: contentWidth),
        child: AppBar(
          toolbarHeight: _titleHeight,
          title: title == null ? null : Text(title!),
          actions: actions,
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(_edgeHeight),
            child: SizedBox(height: _edgeHeight),
          ),
        ),
      ),
    ),
  );
}

/// Red cloth that ends in half circles, one red and one light.
class _Awning extends CustomPainter {
  const _Awning(this.red, this.edge);

  final Color red;
  final double edge;

  @override
  void paint(Canvas canvas, Size size) {
    final top = size.height - edge;
    // As many whole half circles as fit, so that none is cut at the side.
    final count = (size.width / (edge * 2)).round();
    final width = size.width / count;
    for (var i = 0; i < count; i++) {
      canvas.drawArc(
        Rect.fromLTWH(i * width, top - edge, width, edge * 2),
        0,
        pi,
        true,
        Paint()..color = i.isEven ? red : awningLight,
      );
    }
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, top), Paint()..color = red);
  }

  @override
  bool shouldRepaint(_Awning old) => old.red != red || old.edge != edge;
}

/// An appointment: a colored part with the time, and the details next to it.
class TimeCard extends StatelessWidget {
  const TimeCard({
    required this.time,
    required this.child,
    this.highlighted = false,
    super.key,
  });

  final Widget time;
  final Widget child;

  /// Yellow and not green, so that it is easy to tell apart the cards.
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // Wider when the person asked for bigger letters, so that the time fits.
    final width = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: 1.6)
        .scale(100);
    return Card(
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: width,
              color: highlighted ? colors.secondary : colors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 16),
              alignment: Alignment.topCenter,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    color: highlighted ? colors.onSecondary : colors.onPrimary,
                  ),
                  child: time,
                ),
              ),
            ),
            Expanded(
              child: Padding(padding: const EdgeInsets.all(16), child: child),
            ),
          ],
        ),
      ),
    );
  }
}

/// The big hour on a [TimeCard].
class BigTime extends StatelessWidget {
  const BigTime(this.time, {super.key});

  final String time;

  @override
  Widget build(BuildContext context) => Text(
    time,
    style: const TextStyle(
      fontSize: 27,
      fontWeight: FontWeight.w700,
      height: 1.3,
    ),
  );
}

/// The name on a card, such as a business or a customer.
const cardTitle = TextStyle(fontSize: 18, fontWeight: FontWeight.w700);

/// Says that a list has nothing in it.
class EmptyList extends StatelessWidget {
  const EmptyList(this.icon, this.message, {super.key});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 16,
      children: [
        Icon(icon, size: 48, color: Theme.of(context).colorScheme.primary),
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ],
    ),
  );
}
