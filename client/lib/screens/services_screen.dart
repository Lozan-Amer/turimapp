// AI-assisted (Claude), TUR-15. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../auth/auth_service.dart';
import '../services/services_api.dart';

/// An owner sets here what customers can book, and how long each service takes.
class ServicesScreen extends StatefulWidget {
  const ServicesScreen(this.api, {super.key});

  final ServicesApi api;

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  /// Null until the server answers.
  List<Service>? _services;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final services = await widget.api.load();
      if (mounted) setState(() => _services = services);
    } on AppError catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  /// Opens a dialog. If it changed something, loads the list again.
  Future<void> _open(Widget dialog) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => dialog,
    );
    if (changed == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final services = _services;
    return Scaffold(
      appBar: AppBar(title: const Text('שירותים')),
      body: Center(
        child: _error != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 16,
                children: [
                  Text(_error!),
                  FilledButton(
                    onPressed: _load,
                    child: const Text('לנסות שוב'),
                  ),
                ],
              )
            : services == null
            ? const CircularProgressIndicator()
            : ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: _list(services),
              ),
      ),
    );
  }

  Widget _list(List<Service> services) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text('אילו שירותים יש בעסק, וכמה זמן בערך לוקח כל אחד?'),
      const SizedBox(height: 8),
      if (services.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Text('עוד אין שירותים.', textAlign: TextAlign.center),
        ),
      for (final service in services)
        Card(
          child: ListTile(
            title: Text(service.name),
            subtitle: Text(durationText(service.minutes)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'עריכת ${service.name}',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _open(_EditDialog(widget.api, service)),
                ),
                IconButton(
                  tooltip: 'מחיקת ${service.name}',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _open(_DeleteDialog(widget.api, service)),
                ),
              ],
            ),
          ),
        ),
      const SizedBox(height: 8),
      FilledButton.icon(
        onPressed: () => _open(_EditDialog(widget.api, null)),
        icon: const Icon(Icons.add),
        label: const Text('הוספת שירות'),
      ),
    ],
  );
}

/// Adds a service, or edits [service] if there is one.
class _EditDialog extends StatefulWidget {
  const _EditDialog(this.api, this.service);

  final ServicesApi api;
  final Service? service;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.service?.name);
  late int _minutes = widget.service?.minutes ?? 30;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ActionDialog(
      title: widget.service == null ? 'שירות חדש' : 'עריכת שירות',
      actionLabel: 'שמירה',
      isValid: () => _form.currentState!.validate(),
      action: () => widget.api.save(
        id: widget.service?.id,
        name: _name.text.trim(),
        minutes: _minutes,
      ),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'שם השירות',
                hintText: 'למשל: תספורת',
              ),
              validator: (value) =>
                  value!.trim().isEmpty ? 'צריך למלא שם.' : null,
            ),
            DropdownButtonFormField<int>(
              initialValue: _minutes,
              isExpanded: true,
              menuMaxHeight: 320,
              decoration: const InputDecoration(labelText: 'משך משוער'),
              items: [
                // The server allows the same: quarters of an hour, up to 8 hours.
                for (var minutes = 15; minutes <= 480; minutes += 15)
                  DropdownMenuItem(
                    value: minutes,
                    child: Text(durationText(minutes)),
                  ),
              ],
              onChanged: (minutes) => _minutes = minutes!,
            ),
          ],
        ),
      ),
    );
  }
}

class _DeleteDialog extends StatelessWidget {
  const _DeleteDialog(this.api, this.service);

  final ServicesApi api;
  final Service service;

  @override
  Widget build(BuildContext context) {
    return _ActionDialog(
      title: 'למחוק את השירות?',
      actionLabel: 'מחיקה',
      action: () => api.delete(service.id),
      child: Text('"${service.name}" יימחק ולא יהיה אפשר לשחזר אותו.'),
    );
  }
}

/// The shared frame of both dialogs. It stays open until the server confirms,
/// so a failure is shown and nothing that was typed is lost.
class _ActionDialog extends StatefulWidget {
  const _ActionDialog({
    required this.title,
    required this.actionLabel,
    required this.action,
    required this.child,
    this.isValid,
  });

  final String title;
  final String actionLabel;
  final Future<void> Function() action;
  final Widget child;
  final bool Function()? isValid;

  @override
  State<_ActionDialog> createState() => _ActionDialogState();
}

class _ActionDialogState extends State<_ActionDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _run() async {
    if (widget.isValid?.call() == false) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.action();
      if (mounted) Navigator.of(context).pop(true);
    } on AppError catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(widget.title),
        scrollable: true,
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              // Locked while waiting for the server.
              AbsorbPointer(absorbing: _busy, child: widget.child),
              if (_error != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            child: const Text('ביטול'),
          ),
          FilledButton(
            onPressed: _busy ? null : _run,
            child: Text(_busy ? 'רק רגע…' : widget.actionLabel),
          ),
        ],
      ),
    );
  }
}
