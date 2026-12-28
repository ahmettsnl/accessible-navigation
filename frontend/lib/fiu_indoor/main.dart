import '../app_text.dart';
import 'package:material_ui/material_ui.dart';
import '../fiu_campus/main.dart' as campus;
import 'indoor.dart';

void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    title: AppText.appName,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: campus.teal,
        primary: campus.teal,
      ),
      scaffoldBackgroundColor: Colors.white,
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: Color(0xFFD8F4EA),
        height: 68,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF2F6F6),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    ),
    home: const Shell(),
  ),
);

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int index = 0;
  bool visited = false;
  String _mobility = 'standard';
  void _shareMobility(String value) => setState(() => _mobility = value);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: index,
      children: [
        campus.PilotPage(
          sharedMobility: _mobility,
          onMobilityChanged: _shareMobility,
        ),
        if (visited)
          IndoorPage(mobility: _mobility, onMobilityChanged: _shareMobility)
        else
          const SizedBox.shrink(),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: index,
      onDestinationSelected: (i) => setState(() {
        index = i;
        if (i == 1) {
          visited = true;
        }
      }),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.map_outlined),
          selectedIcon: Icon(Icons.map),
          label: AppText.campus,
        ),
        NavigationDestination(
          icon: Icon(Icons.business_outlined),
          selectedIcon: Icon(Icons.business),
          label: AppText.indoors,
        ),
      ],
    ),
  );
}
