import '../app_text.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../fiu_campus/main.dart' as campus;
import '../fiu_indoor/indoor.dart';
import '../fiu_pilot/api.dart' show PilotApi;
import '../fiu_reports/report_api.dart';
import '../fiu_reports/reports.dart';
import '../fiu_reports/moderation.dart';
import '../fiu_reports/moderation_api.dart';
import 'account.dart';
import 'auth_api.dart';

void main() => runApp(
  MaterialApp(
    title: 'FIU Campus',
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
  int index = 0;
  bool visited = false;
  bool openedReports = false;
  bool reviewingReports = false;
  int reportRevision = 0;
  int? reportPoint;
  int selection = 0;
  late final pilot = PilotApi(client);

  void changeSession(Session? value) {
    setState(() {
      if (value == null) {
        reportPoint = null;
        openedReports = false;
      }
      if (value?.role != 'Administrator' || value?.email != session?.email) {
        reviewingReports = false;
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
  Widget build(BuildContext context) => Scaffold(
    resizeToAvoidBottomInset: false,
    body: IndexedStack(
      index: index,
      children: [
        MediaQuery.removeViewInsets(
          context: context,
          removeBottom: index != 0,
          child: campus.PilotPage(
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
            child: const IndoorPage(),
          )
        else
          const SizedBox.shrink(),
        MediaQuery.removeViewInsets(
          context: context,
          removeBottom: index != 2,
          child: AccountPage(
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
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: index,
      onDestinationSelected: navigate,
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
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: AppText.account,
        ),
        NavigationDestination(
          icon: Icon(Icons.report_outlined),
          selectedIcon: Icon(Icons.report),
          label: AppText.reports,
        ),
      ],
    ),
  );
}
