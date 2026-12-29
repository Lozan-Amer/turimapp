// AI-assisted (Claude), TUR-16. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../auth/auth_service.dart';
import '../theme.dart';
import 'page_parts.dart';

/// A page that first loads something from the server, and lets the user retry
/// when that fails.
class LoadPage<T extends Object> extends StatefulWidget {
  const LoadPage({
    required this.title,
    required this.load,
    required this.builder,
    super.key,
  });

  final String title;
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T loaded) builder;

  @override
  State<LoadPage<T>> createState() => _LoadPageState<T>();
}

class _LoadPageState<T extends Object> extends State<LoadPage<T>> {
  /// Null until the server answers.
  T? _loaded;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final loaded = await widget.load();
      if (mounted) setState(() => _loaded = loaded);
    } on AppError catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loaded = _loaded;
    return Scaffold(
      appBar: PageBar(title: widget.title),
      body: Center(
        child: _error != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 16,
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  FilledButton(
                    onPressed: _load,
                    child: const Text('לנסות שוב'),
                  ),
                ],
              )
            : loaded == null
            ? const CircularProgressIndicator()
            : ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: contentWidth),
                child: widget.builder(context, loaded),
              ),
      ),
    );
  }
}
