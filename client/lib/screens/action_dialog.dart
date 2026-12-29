// AI-assisted (Claude), TUR-15 and TUR-21. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../auth/auth_service.dart';

/// A dialog that asks the server to do something. It stays open until the server confirms,
/// so a failure is shown and nothing that was typed is lost.
class ActionDialog extends StatefulWidget {
  const ActionDialog({
    required this.title,
    required this.actionLabel,
    required this.action,
    required this.child,
    this.isValid,
    this.dismissLabel = 'ביטול',
    super.key,
  });

  final String title;
  final String actionLabel;
  final Future<void> Function() action;
  final Widget child;
  final bool Function()? isValid;

  /// The button that closes the dialog without doing anything.
  final String dismissLabel;

  @override
  State<ActionDialog> createState() => _ActionDialogState();
}

class _ActionDialogState extends State<ActionDialog> {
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
            child: Text(widget.dismissLabel),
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
