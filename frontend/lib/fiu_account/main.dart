import '../app_text.dart';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import '../fiu_campus/main.dart' as campus;
import '../fiu_indoor/indoor.dart';
import '../fiu_pilot/api.dart' show PilotApi, profiles;
import '../fiu_reports/report_api.dart';
import '../fiu_reports/reports.dart';
import '../fiu_reports/moderation.dart';
import '../fiu_reports/moderation_api.dart';
import 'account.dart';
import 'auth_api.dart';
import '../fiu_campus/places.dart' show pointName;
import 'navigation_profile.dart';
import 'profile_picker.dart';
import 'dashboard.dart';
import 'dashboard_api.dart';
import '../fiu_campus/assistance.dart' show HelpContact;

void main() => runApp(
  MaterialApp(
    title: AppText.appName,
    debugShowCheckedModeBanner: false,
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
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: campus.teal, width: 2),
        ),
      ),
    ),
    home: const AccountShell(),
  ),
);

class AccountShell extends StatefulWidget {
  const AccountShell({
    super.key,
    this.authClient,
    this.mapClient,
    this.showTiles = true,
  });
  final http.Client? authClient, mapClient;
  final bool showTiles;
  @override
  State<AccountShell> createState() => _AccountShellState();
}

class _AccountShellState extends State<AccountShell> {
  late final client = widget.authClient ?? http.Client();
  late final api = AuthApi(client);
  Session? session;
  String _mobility = 'standard';
  void _shareMobility(String value) {
    if (profiles.containsKey(value) && _mobility != value) {
      setState(() => _mobility = value);
    }
  }

  int index = 0;
  bool visited = false;
  bool openedReports = false;
  bool reviewingReports = false;
  int reportRevision = 0;
  int? reportPoint;
  int selection = 0;
  late final pilot = PilotApi(client);

  Future<void> _openDashboard() async {
    final user = session;
    if (user == null || user.role != 'Administrator') {
      return;
    }
    final action = await Navigator.of(context).push<DashboardAction>(
      MaterialPageRoute<DashboardAction>(
        builder: (_) => DashboardPage(api: DashboardApi(pilot, user.token)),
      ),
    );
    if (!mounted ||
        session?.token != user.token ||
        session?.role != 'Administrator') {
      return;
    }
    if (action == DashboardAction.expired) {
      expired();
      return;
    }
    if (action == DashboardAction.review) {
      reviewingReports = true;
      navigate(3);
    }
  }

  Future<HelpContact?> _contact() async {
    final owner = session;
    if (owner == null) {
      return null;
    }
    final saved = await NavigationStore(api, owner).request();
    if (!mounted || session?.token != owner.token || saved == null) {
      return null;
    }
    return (
      name: saved['emergency_name'] as String,
      phone: saved['emergency_phone'] as String,
    );
  }

  Future<void> _navigationProfile() async {
    final user = session;
    if (user == null) {
      navigate(2);
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => NavigationProfilePage(
          store: NavigationStore(api, user),
          area: pilot.area,
          onExpired: expired,
          places: () async {
            final points = await pilot.load();
            return {
              for (final point in points.values) point.id: pointName(point),
            };
          },
        ),
      ),
    );
  }

  Future<RouteChoice?> _pickProfile(Map<int, String> places) async {
    final user = session;
    if (user == null) {
      navigate(2);
      return null;
    }
    final store = NavigationStore(api, user);
    final choice = await showProfilePicker(
      context: context,
      name: user.name,
      preferred: user.profile,
      places: places,
      readFavourite: () => store.favourite(pilot.area),
      onExpired: () {
        if (mounted && session?.token == user.token) {
          expired();
        }
      },
    );
    if (!mounted || session?.token != user.token) {
      return null;
    }
    return choice;
  }

  void changeSession(Session? value) {
    setState(() {
      if (value == null) {
        reportPoint = null;
        openedReports = false;
      }
      if (value?.role != 'Administrator' || value?.email != session?.email) {
        reviewingReports = false;
      }
      if (value?.email != session?.email ||
          value?.profile != session?.profile ||
          value == null) {
        _mobility = profiles.containsKey(value?.profile)
            ? value!.profile!
            : 'standard';
      }
      session = value;
    });
  }

  void expired() {
    changeSession(null);
    navigate(2);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Session expired. Please sign in again.')),
    );
  }

  void report(int? point) {
    reviewingReports = false;
    reportPoint = point;
    selection++;
    navigate(3);
  }

  @override
  void dispose() {
    client.close();
    super.dispose();
  }

  void navigate(int next) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (next == 0 && index != 0) {
        reportRevision++;
      }
      index = next;
      if (next == 1) {
        visited = true;
      }
      if (next == 3) {
        openedReports = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = IndexedStack(
      index: index,
      children: [
        MediaQuery.removeViewInsets(
          context: context,
          removeBottom: index != 0,
          child: campus.PilotPage(
            onNavigationProfile: _pickProfile,
            readContact: session == null ? null : _contact,
            sharedMobility: _mobility,
            onMobilityChanged: _shareMobility,
            transport: widget.mapClient,
            showTiles: widget.showTiles,
            onReport: report,
            showReports: true,
            reportRevision: reportRevision,
            accountProfile: session == null
                ? null
                : session!.profile ?? 'unknown',
          ),
        ),
        if (visited)
          MediaQuery.removeViewInsets(
            context: context,
            removeBottom: index != 1,
            child: IndoorPage(
              mobility: _mobility,
              onMobilityChanged: _shareMobility,
            ),
          )
        else
          const SizedBox.shrink(),
        MediaQuery.removeViewInsets(
          context: context,
          removeBottom: index != 2,
          child: AccountPage(
            onDashboard: session?.role == 'Administrator'
                ? _openDashboard
                : null,
            onNavigationProfile: () {
              _navigationProfile();
            },
            api: api,
            session: session,
            onSession: changeSession,
            onMap: () => navigate(0),
          ),
        ),
        if (openedReports)
          MediaQuery.removeViewInsets(
            context: context,
            removeBottom: index != 3,
            child: reviewingReports && session?.role == 'Administrator'
                ? ModerationPage(
                    key: ValueKey(session!.email),
                    api: ModerationApi(pilot, session!.token),
                    onBack: () => setState(() => reviewingReports = false),
                    onChanged: () => setState(() => reportRevision++),
                    onExpired: expired,
                  )
                : ReportsPage(
                    key: ValueKey(session?.email),
                    api: session == null
                        ? null
                        : ReportApi(pilot, session!.token),
                    initialPoint: reportPoint,
                    selection: selection,
                    onLogin: () => navigate(2),
                    onExpired: expired,
                    onReview: session?.role == 'Administrator'
                        ? () => setState(() => reviewingReports = true)
                        : null,
                  ),
          )
        else
          const SizedBox.shrink(),
      ],
    );
    final viewport = MediaQuery.sizeOf(context);
    final rail =
        viewport.width >= 1080 &&
        viewport.height >= 570 &&
        MediaQuery.textScalerOf(context).scale(13) <= 17;
    const items = [
      (Icons.map_outlined, Icons.map, AppText.campus),
      (Icons.business_outlined, Icons.business, AppText.indoors),
      (Icons.person_outline, Icons.person, AppText.account),
      (Icons.report_outlined, Icons.report, AppText.reports),
    ];
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Row(
        children: [
          if (rail)
            NavigationRail(
              key: const ValueKey('wideNavigation'),
              selectedIndex: index,
              onDestinationSelected: navigate,
              backgroundColor: const Color(0xFF0A252F),
              minWidth: 96,
              labelType: NavigationRailLabelType.all,
              groupAlignment: -0.65,
              useIndicator: true,
              indicatorColor: const Color(0xFF90E3C9),
              selectedIconTheme: const IconThemeData(color: campus.navy),
              unselectedIconTheme: const IconThemeData(
                color: Color(0xFFB7CDCF),
              ),
              selectedLabelTextStyle: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
              unselectedLabelTextStyle: const TextStyle(
                color: Color(0xFFC7DBDB),
                fontSize: 13,
              ),
              destinations: [
                for (final item in items)
                  NavigationRailDestination(
                    icon: Icon(item.$1),
                    selectedIcon: Icon(item.$2),
                    label: Text(item.$3),
                  ),
              ],
            ),
          Expanded(key: const ValueKey('sectionBody'), child: pages),
        ],
      ),
      bottomNavigationBar: rail
          ? null
          : NavigationBar(
              selectedIndex: index,
              onDestinationSelected: navigate,
              backgroundColor: Colors.white,
              indicatorColor: const Color(0xFFD8F4EA),
              destinations: [
                for (final item in items)
                  NavigationDestination(
                    icon: Icon(item.$1),
                    selectedIcon: Icon(item.$2),
                    label: item.$3,
                  ),
              ],
            ),
    );
  }
}
