import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_gateway.dart';

class TechniciansScreen extends StatefulWidget {
  const TechniciansScreen({super.key});
  @override
  State<TechniciansScreen> createState() => _TechniciansScreenState();
}

class _TechniciansScreenState extends State<TechniciansScreen> {
  final _search = TextEditingController();
  Map<String, dynamic>? _page;
  String _status = 'all';
  String? _error;
  int _number = 1, _request = 0;
  bool _loading = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await context.read<ApiGateway>().request(
        '/api/technicians',
        query: {'search': _search.text, 'status': _status, 'page': _number},
      );
      if (mounted && request == _request) setState(() => _page = page);
    } on ApiFailure catch (e) {
      if (mounted && request == _request) setState(() => _error = e.message);
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  Future<void> _open([Map<String, dynamic>? technician]) async {
    final gateway = context.read<ApiGateway>();
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => technician == null
            ? TechnicianForm(gateway: gateway)
            : TechnicianDetail(
                gateway: gateway,
                id: technician['id'] as String,
              ),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      if (_page?['summary'] case final Map summary)
        Text(
          'Technicians: ${summary['totalTechnicians']} · Active: ${summary['activeTechnicians']} · Pending: ${summary['pendingActivation']}',
        ),
      FilledButton.icon(
        onPressed: () => _open(),
        icon: const Icon(Icons.person_add),
        label: const Text('Add Technician'),
      ),
      TextField(
        controller: _search,
        decoration: InputDecoration(
          labelText: 'Search name, phone or employee ID',
          suffixIcon: IconButton(
            onPressed: () {
              _number = 1;
              _load();
            },
            icon: const Icon(Icons.search),
          ),
        ),
        onSubmitted: (_) {
          _number = 1;
          _load();
        },
      ),
      DropdownButton<String>(
        value: _status,
        isExpanded: true,
        items: [
          'all',
          'active',
          'inactive',
          'PENDING_ACTIVATION',
          'ACTIVE',
          'RESET_REQUIRED',
        ].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
        onChanged: (s) {
          setState(() {
            _status = s!;
            _number = 1;
          });
          _load();
        },
      ),
      if (_loading) const Center(child: CircularProgressIndicator()),
      if (_error != null) ...[
        Text(_error!),
        TextButton(onPressed: _load, child: const Text('Retry')),
      ],
      if (!_loading && _page != null) ...[
        if ((_page!['data'] as List).isEmpty)
          const Text('No technicians match your filters.'),
        for (final item in _page!['data'] as List)
          Card(
            child: ListTile(
              title: Text(item['name'] as String),
              subtitle: Text(
                '${item['phoneNumber'] ?? 'Phone required'}\n${item['employeeId'] ?? ''} · ${item['isActive'] == true ? item['onboardingStatus'] : 'Inactive'}',
              ),
              onTap: () => _open(Map<String, dynamic>.from(item as Map)),
            ),
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: _number > 1
                  ? () {
                      _number--;
                      _load();
                    }
                  : null,
              child: const Text('Previous'),
            ),
            Text('Page $_number'),
            TextButton(
              onPressed: (_page!['pagination'] as Map)['hasNextPage'] == true
                  ? () {
                      _number++;
                      _load();
                    }
                  : null,
              child: const Text('Next'),
            ),
          ],
        ),
      ],
    ],
  );
}

class TechnicianForm extends StatefulWidget {
  const TechnicianForm({super.key, required this.gateway, this.initial});
  final ApiGateway gateway;
  final Map<String, dynamic>? initial;
  @override
  State<TechnicianForm> createState() => _TechnicianFormState();
}

class _TechnicianFormState extends State<TechnicianForm> {
  final _key = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _fields = {
    for (final field in ['name', 'phoneNumber', 'employeeId', 'email'])
      field: TextEditingController(
        text: widget.initial?[field] as String? ?? '',
      ),
  };
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.gateway.request(
        widget.initial == null
            ? '/api/technicians'
            : '/api/technicians/${Uri.encodeComponent(widget.initial!['id'] as String)}',
        method: widget.initial == null ? 'POST' : 'PATCH',
        body: {for (final e in _fields.entries) e.key: e.value.text.trim()},
      );
      if (!mounted) return;
      if (widget.initial != null) {
        Navigator.pop(context);
      } else {
        await Navigator.pushReplacement<void, void>(
          context,
          MaterialPageRoute(
            builder: (_) => TechnicianDetail(
              gateway: widget.gateway,
              id: (result['technician'] as Map)['id'] as String,
            ),
          ),
        );
      }
    } on ApiFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.initial == null ? 'Add Technician' : 'Edit Technician',
      ),
    ),
    body: Form(
      key: _key,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          for (final entry in _fields.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: TextFormField(
                controller: entry.value,
                enabled: !_busy,
                decoration: InputDecoration(
                  labelText: const {
                    'name': 'Full name',
                    'phoneNumber': 'Phone with country code',
                    'employeeId': 'Employee ID (optional)',
                    'email': 'Email (optional)',
                  }[entry.key],
                ),
                validator: (value) {
                  final v = value?.trim() ?? '';
                  if (entry.key == 'name' && (v.isEmpty || v.length > 120)) {
                    return 'Enter a name (up to 120 characters).';
                  }
                  if (entry.key == 'phoneNumber' &&
                      !RegExp(r'^\+[1-9][0-9 ()-]{7,20}$').hasMatch(v)) {
                    return 'Enter an international phone number.';
                  }
                  if (entry.key == 'email' &&
                      v.isNotEmpty &&
                      !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) {
                    return 'Enter a valid optional email.';
                  }
                  if (entry.key == 'employeeId' &&
                      v.isNotEmpty &&
                      !RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_-]{0,39}$')
                          .hasMatch(v)) {
                    return 'Use up to 40 letters, numbers, hyphens or underscores.';
                  }
                  return null;
                },
              ),
            ),
          if (_error != null) Text(_error!),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(_busy ? 'Saving…' : 'Save Technician'),
          ),
        ],
      ),
    ),
  );
}

class TechnicianDetail extends StatefulWidget {
  const TechnicianDetail({super.key, required this.gateway, required this.id});
  final ApiGateway gateway;
  final String id;
  @override
  State<TechnicianDetail> createState() => _TechnicianDetailState();
}

class _TechnicianDetailState extends State<TechnicianDetail> {
  Map<String, dynamic>? _user;
  List<dynamic> _devices = [];
  bool _busy = false;
  String? _error;
  String get _path => '/api/technicians/${Uri.encodeComponent(widget.id)}';
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await widget.gateway.request(_path);
      final devices = await widget.gateway.request('$_path/devices');
      if (mounted) {
        setState(() {
          _user = result['technician'] as Map<String, dynamic>;
          _devices = devices['devices'] as List;
        });
      }
    } on ApiFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<bool> _confirm(String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text('$action?'),
          content: const Text(
            'This changes technician access. Confirm your administrator password to continue.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      ) ??
      false;
  Future<bool> _reauthenticate() async {
    final controller = TextEditingController();
    final entered = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm administrator password'),
        content: TextField(
          controller: controller,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    // The controller is disposed after the dialog route finishes its exit animation.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    controller.dispose();
    if (entered == null) return false;
    await widget.gateway.request(
      '/api/auth/reauthenticate',
      method: 'POST',
      body: {'password': entered},
    );
    return true;
  }

  Future<void> _action(String action, String label) async {
    if (!await _confirm(label) || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!await _reauthenticate() || !mounted) return;
      final result = await widget.gateway.request(
        '$_path/$action',
        method: 'POST',
      );
      if (!mounted) return;
      if (result['code'] != null) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: const Text('Admin-issued activation code'),
            content: Text(
              '${result['technicianName']}\n${result['phoneNumber']}\n\n${result['code']}\n\nExpires: ${result['expiresAt']}\nThis is not an SMS OTP. Communicate privately. This code is shown only now.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ],
          ),
        );
      }
      await _load();
    } on ApiFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Technician details')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (_user == null && _error == null)
          const Center(child: CircularProgressIndicator()),
        if (_error != null) ...[
          Text(_error!),
          TextButton(onPressed: _load, child: const Text('Retry')),
        ],
        if (_user case final Map user) ...[
          for (final field in [
            'name',
            'employeeId',
            'phoneNumber',
            'email',
            'isActive',
            'onboardingStatus',
            'createdAt',
            'lockedUntil',
          ])
            ListTile(
              title: Text(field),
              subtitle: Text('${user[field] ?? 'Not provided'}'),
            ),
          OutlinedButton(
            onPressed: _busy
                ? null
                : () async {
                    try {
                      if (!await _reauthenticate() || !context.mounted) return;
                      await Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => TechnicianForm(
                            gateway: widget.gateway,
                            initial: Map<String, dynamic>.from(user),
                          ),
                        ),
                      );
                      if (mounted) await _load();
                    } on ApiFailure catch (e) {
                      if (mounted) setState(() => _error = e.message);
                    }
                  },
            child: const Text('Edit Technician'),
          ),
          for (final entry in {
            'activation-code': 'Generate / Regenerate Activation Code',
            'reset-pin': 'Reset PIN',
            'unlock': 'Unlock Account',
            user['isActive'] == true
                ? 'deactivate'
                : 'reactivate': user['isActive'] == true
                ? 'Deactivate Technician'
                : 'Reactivate Technician',
          }.entries)
            OutlinedButton(
              onPressed: _busy ? null : () => _action(entry.key, entry.value),
              child: Text(entry.value),
            ),
          const Text('Registered devices'),
          if (_devices.isEmpty) const Text('No registered devices.'),
          for (final device in _devices)
            Card(
              child: ListTile(
                title: Text('${device['deviceName']} · ${device['platform']}'),
                subtitle: Text(
                  '${device['isActive'] == true ? 'Active' : 'Revoked'}\nRegistered: ${device['registeredAt']}\nLast used: ${device['lastUsedAt'] ?? 'Never'}',
                ),
                trailing: device['isActive'] == true
                    ? IconButton(
                        tooltip: 'Revoke Device',
                        onPressed: _busy
                            ? null
                            : () => _action(
                                'devices/${device['id']}/revoke',
                                'Revoke Device',
                              ),
                        icon: const Icon(Icons.phonelink_erase),
                      )
                    : null,
              ),
            ),
        ],
      ],
    ),
  );
}
