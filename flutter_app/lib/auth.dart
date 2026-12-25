part of 'main.dart';

class Entry extends StatefulWidget {
  const Entry({super.key});
  @override
  State<Entry> createState() => _EntryState();
}

class _EntryState extends State<Entry> {
  final email = TextEditingController(),
      password = TextEditingController(),
      name = TextEditingController(),
      code = TextEditingController(),
      confirm = TextEditingController();
  Json? data, google;
  bool linking = false;
  List? members;
  String? error;
  bool busy = true, ready = false, setup = false, invite = false, hidden = true;
  bool get enrolling => setup || invite;
  late final guard = InterceptorsWrapper(
    onError: (e, h) {
      if (mounted && data != null && e.response?.statusCode == 401) {
        Navigator.of(context).popUntil((r) => r.isFirst);
        api.options.headers.remove('Authorization');
        setState(() {
          data = null;
          error = 'Your session ended. Sign in again.';
        });
      }
      h.next(e);
    },
  );
  @override
  void initState() {
    super.initState();
    api.interceptors.add(guard);
    start();
  }

  @override
  void dispose() {
    api.interceptors.remove(guard);
    for (final c in [email, password, name, code, confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> start() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final status = (await api.get<Json>('/auth/status')).data!;
      google = status['google'];
      setup = status['setup'] == true;
      if (status['demo'] == true) {
        members = (await api.get<List>('/demo')).data;
      } else if (!setup) {
        try {
          data = (await api.get<Json>('/workspace')).data;
        } on DioException catch (e) {
          if (e.response?.statusCode != 401) rethrow;
        }
      }
      ready = true;
    } on DioException {
      error = 'Could not reach the tracker. Check your connection.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> submit([int? member]) async {
    if (busy) return;
    if (member == null) {
      String? issue;
      if (setup && name.text.trim().isEmpty) {
        issue = 'Enter your name.';
      } else if (invite && code.text.trim().isEmpty) {
        issue = 'Enter your invitation code.';
      } else if (!email.text.contains('@') || password.text.isEmpty) {
        issue = 'Enter your email address and password.';
      } else if (enrolling && password.text.runes.length < 15) {
        issue = 'Use at least 15 characters for your password.';
      } else if (enrolling && password.text != confirm.text) {
        issue = 'Passwords do not match.';
      }
      if (issue != null) {
        setState(() => error = issue);
        return;
      }
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (member != null) {
        final token = (await api.post('/demo/$member')).data['token'];
        api.options.headers['Authorization'] = 'Bearer $token';
      } else {
        await api.post(
          enrolling ? '/auth/enroll' : '/auth/login',
          data: {
            'email': email.text.trim(),
            'password': password.text,
            if (setup) 'name': name.text.trim(),
            if (invite) 'code': code.text.trim(),
          },
        );
      }
      if (!mounted) return;
      TextInput.finishAutofillContext();
      for (final c in [password, confirm, name, code, email]) {
        c.clear();
      }
      setup = false;
      linking = false;
      invite = false;
      hidden = true;
      data = (await api.get<Json>('/workspace')).data;
    } on DioException catch (e) {
      final body = e.response?.data;
      error = body is Json && body['detail'] is String
          ? body['detail']
          : 'Could not open the workspace. Please retry.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> signInGoogle(String credential) async {
    if (!mounted || busy || data != null) return;
    if (credential.isEmpty) {
      setState(
        () => error =
            'Google sign-in could not load. Refresh or use your password.',
      );
      return;
    }
    if (invite && code.text.trim().isEmpty) {
      setState(
        () => error = 'Enter the invitation code before choosing Google.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await api.post(
        '/auth/google',
        data: {
          'credential': credential,
          'setup': setup,
          if (invite) 'code': code.text.trim(),
          if (linking && !enrolling) 'password': password.text,
        },
      );
      if (!mounted) return;
      for (final c in [password, confirm, name, code, email]) {
        c.clear();
      }
      setup = false;
      invite = false;
      linking = false;
      hidden = true;
      data = (await api.get<Json>('/workspace')).data;
    } on DioException catch (e) {
      final body = e.response?.data;
      if (e.response?.statusCode == 409 && !enrolling) {
        linking = true;
      }
      error = body is Json && body['detail'] is String
          ? body['detail']
          : 'Google sign-in failed. Try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> logout() async {
    if (busy) return;
    busy = true;
    try {
      await api.post('/logout');
      api.options.headers.remove('Authorization');
      if (mounted) {
        setState(() {
          data = null;
          error = null;
        });
      }
      if (mounted) await start();
    } on DioException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sign out failed. Check your connection and try again.',
            ),
          ),
        );
      }
    } finally {
      busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (data != null) return Workspace(initial: data!, logout: logout);
    final demo = members != null;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 444),
            child: _panel(
              AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: Brand(),
                    ),
                    const SizedBox(height: 30),
                    if (ready) ...[
                      Text(
                        demo
                            ? 'Choose a demo role'
                            : setup
                            ? 'Set up your workspace'
                            : invite
                            ? 'Join your team'
                            : 'Sign in',
                        style: _title.copyWith(fontSize: 26),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        demo
                            ? 'Local preview only. Use fictional data.'
                            : setup
                            ? 'Create the first administrator account on this computer.'
                            : invite
                            ? 'Use the code provided by your EIDC administrator.'
                            : 'Access your EIDC startup workspace.',
                        style: _caption,
                      ),
                      _gap,
                    ],
                    if (demo)
                      for (final m in members!)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(m['name']),
                          subtitle: Text(m['role']),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: busy ? null : () => submit(m['id']),
                        ),
                    if (ready && !demo) ...[
                      if (invite) ...[
                        TextField(
                          controller: code,
                          enabled: !busy,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Invitation code',
                          ),
                          textInputAction: TextInputAction.next,
                        ),
                        _gap,
                      ],
                      if (google != null) ...[
                        Text(
                          "College Google account · ${(google!['domains'] as List).join(', ')}",
                          style: _caption,
                        ),
                        const SizedBox(height: 10),
                        googleButton(google!, signInGoogle),
                        if (linking && !enrolling)
                          const Text(
                            'To link your account, enter your tracker password below and select Google again.',
                            style: _caption,
                          ),
                        const Row(
                          children: [
                            Expanded(child: Divider()),
                            Padding(
                              padding: EdgeInsets.all(12),
                              child: Text('or use email', style: _caption),
                            ),
                            Expanded(child: Divider()),
                          ],
                        ),
                      ],
                      if (setup) ...[
                        TextField(
                          controller: name,
                          enabled: !busy,
                          decoration: const InputDecoration(
                            labelText: 'Full name',
                          ),
                          textInputAction: TextInputAction.next,
                        ),
                        _gap,
                      ],
                      TextField(
                        controller: email,
                        enabled: !busy,
                        autocorrect: false,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.username],
                        decoration: const InputDecoration(
                          labelText: 'Email address',
                        ),
                        textInputAction: TextInputAction.next,
                      ),
                      _gap,
                      TextField(
                        controller: password,
                        enabled: !busy,
                        obscureText: hidden,
                        autocorrect: false,
                        enableSuggestions: false,
                        autofillHints: [
                          enrolling
                              ? AutofillHints.newPassword
                              : AutofillHints.password,
                        ],
                        decoration: InputDecoration(
                          labelText: 'Password',
                          helperText: enrolling
                              ? 'At least 15 characters'
                              : null,
                          suffixIcon: IconButton(
                            tooltip: hidden ? 'Show password' : 'Hide password',
                            icon: Icon(
                              hidden
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () => setState(() => hidden = !hidden),
                          ),
                        ),
                        textInputAction: enrolling
                            ? TextInputAction.next
                            : TextInputAction.done,
                        onSubmitted: enrolling ? null : (_) => submit(),
                      ),
                      if (enrolling) ...[
                        _gap,
                        TextField(
                          controller: confirm,
                          enabled: !busy,
                          obscureText: true,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: const InputDecoration(
                            labelText: 'Confirm password',
                          ),
                          onSubmitted: (_) => submit(),
                        ),
                      ],
                      _gap,
                    ],
                    if (error != null) ...[
                      Text(error!, style: const TextStyle(color: accent)),
                      _gap,
                    ],
                    if (busy) const LinearProgressIndicator(),
                    if (!ready && !busy)
                      TextButton(onPressed: start, child: const Text('Retry')),
                    if (ready && !demo) ...[
                      FilledButton(
                        onPressed: busy ? null : () => submit(),
                        child: Text(
                          setup
                              ? 'Create administrator'
                              : invite
                              ? 'Activate account'
                              : 'Sign in',
                        ),
                      ),
                      if (!setup)
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                  invite = !invite;
                                  linking = false;
                                  error = null;
                                  hidden = true;
                                  password.clear();
                                  confirm.clear();
                                  code.clear();
                                }),
                          child: Text(
                            invite
                                ? 'Back to sign in'
                                : 'I have an invitation code',
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              inset: 24,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> inviteMember(BuildContext context, Json member) async {
  final approved = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Create invitation?'),
      content: Text(
        "This grants access as ${member['name']} (${member['role']}). Any previous code will expire.",
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Create code'),
        ),
      ],
    ),
  );
  if (approved != true || !context.mounted) return;
  try {
    final result = (await api.post<Json>("/team/${member['id']}/invite")).data!;
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Invitation code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Share privately with ${member['name']}. Valid once for 24 hours.",
            ),
            _gap,
            SelectableText(result['code']),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  } on DioException {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not create the invitation. Refresh and try again.',
          ),
        ),
      );
    }
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();
  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final entries = List.filled(3, '');
  bool busy = false;
  String? error;
  Future<void> save() async {
    if (entries[1] != entries[2]) {
      setState(() => error = 'Passwords do not match.');
      return;
    }
    setState(() => busy = true);
    try {
      await api.post(
        '/auth/password',
        data: {'current': entries[0], 'replacement': entries[1]},
      );
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password changed. Other sessions have ended.'),
          ),
        );
      }
    } on DioException catch (e) {
      final body = e.response?.data;
      if (mounted) {
        setState(() {
          error = body is Json && body['detail'] is String
              ? body['detail']
              : 'Could not update your password.';
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.all(12),
    scrollable: true,
    title: const Text('Change password'),
    content: SizedBox(
      width: 400,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Use at least 15 characters. Changing your password signs out other sessions.',
            style: _caption,
          ),
          for (final (i, label) in [
            'Current password',
            'New password',
            'Confirm password',
          ].indexed) ...[
            _gap,
            TextField(
              enabled: !busy,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: InputDecoration(labelText: label),
              onChanged: (v) => entries[i] = v,
            ),
          ],
          if (error != null)
            Text(error!, style: const TextStyle(color: accent)),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: busy ? null : save, child: const Text('Save')),
    ],
  );
}
