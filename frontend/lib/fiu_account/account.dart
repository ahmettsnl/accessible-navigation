import '../app_text.dart';

import 'package:material_ui/material_ui.dart';

import '../fiu_pilot/api.dart' show profiles;
import 'auth_api.dart';

const _ink = Color(0xFF102E38);
const _teal = Color(0xFF006D5F);
const _hint = TextStyle(color: Color(0xFF466267), height: 1.45);

class AccountPage extends StatefulWidget {
  final AuthApi api;
  final Session? session;
  final ValueChanged<Session?> onSession;
  final VoidCallback onMap;
  final VoidCallback? onNavigationProfile;
  final VoidCallback? onDashboard;
  const AccountPage({
    super.key,
    required this.api,
    required this.session,
    required this.onSession,
    required this.onMap,
    this.onNavigationProfile,
    this.onDashboard,
  });
  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final editName = TextEditingController();
  String? editProfile;
  bool editing = false;
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final confirm = TextEditingController();
  final scroll = ScrollController();
  final form = GlobalKey<FormState>();
  bool creating = false, hidden = true, busy = false;
  String profile = 'standard';
  String? error, notice;

  @override
  void dispose() {
    for (final c in [editName, name, email, password, confirm]) {
      c.dispose();
    }
    scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(AccountPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session?.token != widget.session?.token) {
      editing = false;
      editName.clear();
      editProfile = null;
      notice = null;
      if (widget.session != null) {
        error = null;
      }
    }
  }

  void reset({bool register = false, bool keepEmail = false}) {
    FocusManager.instance.primaryFocus?.unfocus();
    final address = keepEmail ? email.text.trim() : '';
    form.currentState?.reset();
    name.clear();
    email.text = address;
    password.clear();
    confirm.clear();
    profile = 'standard';
    hidden = true;
    creating = register;
    notice = error = null;
    if (scroll.hasClients) {
      scroll.jumpTo(0);
    }
  }

  Future<void> submit() async {
    if (busy) {
      return;
    }
    final session = widget.session;
    if (session == null && form.currentState?.validate() != true) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      busy = true;
      hidden = true;
      error = notice = null;
    });
    try {
      if (session == null && creating) {
        await widget.api.register(
          name.text,
          email.text,
          password.text,
          profile,
        );
        if (!mounted) {
          return;
        }
        setState(() {
          reset(keepEmail: true);
          notice = 'Account created. Sign in with your password.';
        });
      } else {
        final next = session == null
            ? await widget.api.login(email.text, password.text)
            : await widget.api.me(session.token);
        if (!mounted || widget.session?.token != session?.token) {
          return;
        }
        reset();
        widget.onSession(next);
        if (session != null) {
          notice = 'Profile refreshed.';
        }
      }
    } on AuthFailure catch (failure) {
      if (!mounted) {
        return;
      }
      if (failure.expired) {
        reset();
        widget.onSession(null);
      }
      setState(() => error = failure.message);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Check your connection and try again.');
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Widget get message {
    final failed = error != null;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: failed ? const Color(0xFFFFEFE8) : const Color(0xFFE0F5EF),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          error ?? notice ?? '',
          style: TextStyle(
            color: failed ? const Color(0xFF8A3011) : _teal,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget heading(String text) => Semantics(
    header: true,
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w800,
        color: _ink,
      ),
    ),
  );

  Widget action(String label, IconData icon, VoidCallback onTap) =>
      FilledButton.icon(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        onPressed: busy ? null : onTap,
        icon: Icon(icon),
        label: Text(label),
      );

  Widget credentials() => Form(
    key: form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(creating ? 'Create an account' : AppText.signIn),
        const SizedBox(height: 6),
        Text(
          creating ? 'Your mobility profile will be saved for campus routes.' : 'General routes work without signing in. Sign in to save a personal profile and a destination.',
          style: _hint,
        ),
        const SizedBox(height: 20),
        if (notice != null) message,
        if (creating) ...[
          TextFormField(
            key: const ValueKey('fullName'),
            controller: name,
            enabled: !busy,
            keyboardType: TextInputType.name,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Full name',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
            validator: (v) =>
                (v ?? '').trim().isEmpty ? 'Enter your full name.' : null,
          ),
          const SizedBox(height: 14),
        ],
        TextFormField(
          key: const ValueKey('email'),
          controller: email,
          enabled: !busy,
          autocorrect: false,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Email',
            prefixIcon: Icon(Icons.mail_outline),
          ),
          validator: (v) =>
              RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim())
              ? null
              : 'Enter a valid email address.',
        ),
        const SizedBox(height: 14),
        TextFormField(
          key: const ValueKey('password'),
          controller: password,
          enabled: !busy,
          obscureText: hidden,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: creating
              ? TextInputAction.next
              : TextInputAction.done,
          onFieldSubmitted: creating ? null : (_) => submit(),
          decoration: InputDecoration(
            labelText: 'Password',
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              tooltip: hidden ? 'Show password' : 'Hide password',
              onPressed: busy ? null : () => setState(() => hidden = !hidden),
              icon: Icon(
                hidden
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ),
          validator: (v) => (v ?? '').isEmpty ? 'Enter your password.' : null,
        ),
        if (creating) ...[
          const SizedBox(height: 14),
          TextFormField(
            key: const ValueKey('confirm'),
            controller: confirm,
            enabled: !busy,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              labelText: 'Confirm password',
              prefixIcon: Icon(Icons.lock_outline),
            ),
            validator: (v) =>
                v == password.text ? null : 'Passwords must match.',
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: profile,
            isExpanded: true,
            decoration: const InputDecoration(labelText: AppText.profile),
            items: [
              for (final p in profiles.entries)
                DropdownMenuItem(
                  value: p.key,
                  child: Text(p.value, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: busy
                ? null
                : (v) {
                    if (v != null) {
                      setState(() => profile = v);
                    }
                  },
          ),
        ],
        const SizedBox(height: 18),
        if (error != null) message,
        KeyedSubtree(
          key: const ValueKey('submitAccount'),
          child: action(
            busy
                ? 'Please wait…'
                : creating
                ? AppText.register
                : AppText.signIn,
            creating ? Icons.person_add_alt_1 : Icons.login,
            submit,
          ),
        ),
        const SizedBox(height: 6),
        TextButton(
          key: const ValueKey('switchMode'),
          onPressed: busy
              ? null
              : () =>
                    setState(() => reset(register: !creating, keepEmail: true)),
          child: Text(
            creating ? 'Already registered? Sign in' : 'Create an account',
          ),
        ),
        const Divider(),
        TextButton.icon(
          onPressed: busy
              ? null
              : () {
                  setState(() => reset());
                  widget.onMap();
                },
          icon: const Icon(Icons.map_outlined),
          label: const Text('Continue as a guest'),
        ),
      ],
    ),
  );

  void edit(Session user) {
    setState(() {
      notice = error = null;
      editName.text = user.name;
      editProfile = user.profile;
      editing = true;
    });
    if (scroll.hasClients) {
      scroll.jumpTo(0);
    }
  }

  void stopEditing() {
    FocusManager.instance.primaryFocus?.unfocus();
    editName.clear();
    editProfile = null;
    editing = false;
    notice = error = null;
    if (scroll.hasClients) {
      scroll.jumpTo(0);
    }
  }

  Future<void> save(Session user) async {
    if (busy || !editing) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      busy = true;
      error = notice = null;
    });
    try {
      final result = await widget.api.updateProfile(
        user,
        editName.text,
        editProfile,
      );
      if (!mounted || widget.session?.token != user.token) {
        return;
      }
      setState(() {
        stopEditing();
        notice = 'Profile saved.';
      });
      widget.onSession(result);
    } on AuthFailure catch (failure) {
      if (!mounted || widget.session?.token != user.token) {
        return;
      }
      if (failure.expired) {
        stopEditing();
        reset();
        widget.onSession(null);
      }
      setState(() => error = failure.message);
    } catch (_) {
      if (mounted && widget.session?.token == user.token) {
        setState(
          () => error =
              'Could not confirm the change. Cancel and refresh your profile.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Widget editor(Session user) {
    final value = editName.text.trim();
    final changed = value != user.name || editProfile != user.profile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading('Edit profile'),
        const SizedBox(height: 6),
        Text(user.email, style: _hint),
        const SizedBox(height: 20),
        TextField(
          key: const ValueKey('editFullName'),
          controller: editName,
          enabled: !busy,
          keyboardType: TextInputType.name,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() => error = null),
          decoration: InputDecoration(
            labelText: 'Full name',
            errorText: value.isEmpty ? 'Enter your full name.' : null,
            prefixIcon: const Icon(Icons.badge_outlined),
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'Default mobility profile',
          style: TextStyle(
            color: _ink,
            fontWeight: FontWeight.w700,
            fontSize: 17,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Used for campus routes when you sign in. You can still select a different profile for one search.',
          style: _hint,
        ),
        const SizedBox(height: 8),
        for (final item in profiles.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Semantics(
              selected: editProfile == item.key,
              child: OutlinedButton(
                key: ValueKey('edit-${item.key}'),
                onPressed: busy
                    ? null
                    : () => setState(() {
                        editProfile = item.key;
                        error = null;
                      }),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _ink,
                  backgroundColor: editProfile == item.key
                      ? const Color(0xFFE0F5EF)
                      : Colors.white,
                  minimumSize: const Size(0, 50),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  side: BorderSide(
                    color: editProfile == item.key
                        ? _teal
                        : const Color(0xFFCFDDDE),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      editProfile == item.key
                          ? Icons.check_circle
                          : Icons.circle_outlined,
                      color: _teal,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(item.value)),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 10),
        if (error != null) message,
        FilledButton.icon(
          key: const ValueKey('saveProfile'),
          onPressed: busy || !changed || value.isEmpty
              ? null
              : () => save(user),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
          icon: const Icon(Icons.save_outlined),
          label: Text(busy ? 'Saving…' : 'Save changes'),
        ),
        TextButton(
          key: const ValueKey('cancelProfile'),
          onPressed: busy ? null : () => setState(stopEditing),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  Widget details(Session user) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      heading(user.name),
      const SizedBox(height: 6),
      Text(user.email, style: _hint),
      const SizedBox(height: 22),
      if (user.role == 'Administrator' && widget.onDashboard != null) ...[
        FilledButton.icon(
          key: const ValueKey('adminDashboard'),
          icon: const Icon(Icons.dashboard_outlined),
          label: const Text('Admin dashboard'),
          onPressed: busy ? null : widget.onDashboard,
        ),
        const SizedBox(height: 10),
      ],
      if (error != null || notice != null) message,
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.person_outline, color: _teal),
        title: const Text('Account type'),
        subtitle: Text(user.role),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.route_outlined, color: _teal),
        title: const Text('Saved mobility profile'),
        subtitle: Text(
          profiles[user.profile] ??
              'No saved profile. Choose one on the campus map.',
        ),
      ),
      const Divider(),
      const Text(
        'Changing the profile on the map only affects that route search. Indoor previews do not apply mobility filters.',
        style: _hint,
      ),
      const SizedBox(height: 18),
      OutlinedButton.icon(
        key: const ValueKey('editProfile'),
        onPressed: busy ? null : () => edit(user),
        icon: const Icon(Icons.edit_outlined),
        label: const Text('Edit profile'),
      ),
      const SizedBox(height: 8),
      if (widget.onNavigationProfile != null) ...[
        OutlinedButton.icon(
          key: const ValueKey('navigation-profile'),
          icon: const Icon(Icons.person_outline),
          label: const Text('Navigation profile'),
          onPressed: busy ? null : widget.onNavigationProfile,
        ),
        const SizedBox(height: 8),
      ],
      action('Back to campus', Icons.map_outlined, widget.onMap),
      const SizedBox(height: 8),
      TextButton.icon(
        onPressed: busy ? null : submit,
        icon: const Icon(Icons.refresh),
        label: Text(busy ? 'Refreshing…' : 'Refresh profile'),
      ),
      OutlinedButton.icon(
        onPressed: busy
            ? null
            : () {
                reset();
                widget.onSession(null);
              },
        icon: const Icon(Icons.logout),
        label: const Text('Sign out'),
      ),
      const SizedBox(height: 14),
      const Text(
        'This session is temporary. Refreshing the page signs you out.',
        style: _hint,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF0F6F5),
    appBar: AppBar(
      backgroundColor: _ink,
      foregroundColor: Colors.white,
      title: const Text(
        'My account',
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      ),
    ),
    body: SafeArea(
      child: SingleChildScrollView(
        controller: scroll,
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 470),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: const Color(0xFFD8E5E3)),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Padding(
                padding: EdgeInsets.all(
                  MediaQuery.sizeOf(context).width < 400 ? 16 : 26,
                ),
                child: widget.session == null
                    ? credentials()
                    : editing
                    ? editor(widget.session!)
                    : details(widget.session!),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
