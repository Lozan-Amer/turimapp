// AI-assisted (Claude), TUR-34. Needs human review.
import 'package:material_ui/material_ui.dart';

import '../auth/auth_service.dart';
import '../businesses/businesses_api.dart';

/// A customer chooses here the business to book an appointment in.
class BusinessesScreen extends StatefulWidget {
  const BusinessesScreen(this.api, {super.key});

  final BusinessesApi api;

  @override
  State<BusinessesScreen> createState() => _BusinessesScreenState();
}

class _BusinessesScreenState extends State<BusinessesScreen> {
  /// Null until the server answers.
  List<Business>? _businesses;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final businesses = await widget.api.load();
      if (mounted) setState(() => _businesses = businesses);
    } on AppError catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final businesses = _businesses;
    return Scaffold(
      appBar: AppBar(title: const Text('בחירת עסק')),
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
            : businesses == null
            ? const CircularProgressIndicator()
            : businesses.isEmpty
            ? const Text('עוד אין עסקים באפליקציה.')
            : ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: _list(businesses),
              ),
      ),
    );
  }

  Widget _list(List<Business> businesses) => ListView.builder(
    padding: const EdgeInsets.all(16),
    itemCount: businesses.length,
    itemBuilder: (context, index) {
      final business = businesses[index];
      return Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: const Icon(Icons.storefront_outlined),
          title: Text(business.name),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => BusinessScreen(business)),
          ),
        ),
      );
    },
  );
}

/// The business that the customer chose. TUR-16 fills it with free hours.
class BusinessScreen extends StatelessWidget {
  const BusinessScreen(this.business, {super.key});

  final Business business;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(business.name)),
      body: const Center(child: Text('כאן יופיעו השעות הפנויות.')),
    );
  }
}
