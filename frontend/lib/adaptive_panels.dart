import 'package:material_ui/material_ui.dart';

/// Keep the widget tree stable when a window is resized during an edit.
class AdaptivePanels extends StatelessWidget {
  const AdaptivePanels({
    super.key,
    required this.first,
    required this.second,
    this.firstShare = .5,
  });
  final Widget first, second;
  final double firstShare;

  Widget _group(Widget panel) => FocusTraversalGroup(
    child: Semantics(container: true, explicitChildNodes: true, child: panel),
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, bounds) {
        final width = bounds.maxWidth;
        final wide =
            width >= 920 && MediaQuery.textScalerOf(context).scale(16) <= 21;
        final left = wide ? ((width - 20) * firstShare).floorToDouble() : width;
        return Wrap(
          spacing: 20,
          runSpacing: 16,
          children: [
            SizedBox(width: left, child: _group(first)),
            SizedBox(
              width: wide ? width - left - 20 : width,
              child: _group(second),
            ),
          ],
        );
      },
    );
  }
}

class DetailPanel extends StatelessWidget {
  const DetailPanel({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xffd5e4e2)),
    ),
    padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 14 : 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

class PanelTitle extends StatelessWidget {
  const PanelTitle(this.icon, this.title, {super.key});
  final IconData icon;
  final String title;
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Row(
      children: [
        Icon(icon, color: const Color(0xff006d5f), size: 23),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: Color(0xff102e38),
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );
}

// Keep primary actions easy to select on touch screens and desktop.
const panelActionStyle = ButtonStyle(
  minimumSize: WidgetStatePropertyAll(Size(96, 48)),
  visualDensity: VisualDensity.standard,
);
