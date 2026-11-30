import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../services/location_search_service.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../widgets/app_appbar.dart';

/// Explicit search rather than autocomplete, as required by public Nominatim.
/// Leaving this route without selecting a result never changes the form.
class LocationSearchScreen extends StatefulWidget {
  const LocationSearchScreen({super.key, this.searchLocations});

  final Future<List<LocationResult>> Function(String query)? searchLocations;

  @override
  State<LocationSearchScreen> createState() => _LocationSearchScreenState();
}

class _LocationSearchScreenState extends State<LocationSearchScreen> {
  final _query = TextEditingController();
  final _form = GlobalKey<FormState>();
  List<LocationResult> _results = const [];
  String? _error;
  bool _searching = false;
  bool _searched = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_searching || !_form.currentState!.validate()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _searching = true;
      _error = null;
      _results = const [];
    });
    try {
      final results =
          await (widget.searchLocations ??
              LocationSearchService.searchLocations)(_query.text);
      if (!mounted) return;
      setState(() {
        _results = results.where((result) => result.isValid).toList();
        _searched = true;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error is LocationSearchException
              ? error.message
              : 'Could not search locations. Please try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _searching = false;
        });
      }
    }
  }

  Future<void> _showAttribution() async {
    try {
      await launchUrl(
        Uri.parse(ApiEndpoints.openStreetMapCopyrightUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // Attribution remains visible even if an external browser is unavailable.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const AppAppBar(titleText: 'Search birth location'),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _query,
                    enabled: !_searching,
                    textInputAction: TextInputAction.search,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'City, town or village in India',
                      hintText: 'For example, Jaipur, Rajasthan',
                      prefixIcon: Icon(Icons.search),
                    ),
                    validator: (value) => (value?.trim().length ?? 0) < 3
                        ? 'Enter at least 3 characters'
                        : null,
                    onFieldSubmitted: (_) => _search(),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _searching ? null : _search,
                    icon: const Icon(Icons.search),
                    label: Text(_searching ? 'Searching…' : 'Search'),
                  ),
                ],
              ),
            ),
          ),
          if (_searching)
            const LinearProgressIndicator(
              semanticsLabel: 'Searching locations',
            ),
          Expanded(
            child: _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(_error!, textAlign: TextAlign.center),
                    ),
                  )
                : _results.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        _searching
                            ? 'Searching…'
                            : _searched
                            ? 'No locations found. Try a nearby town or city.'
                            : 'Search for your birth location, then select a result.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _results.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) => ListTile(
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      leading: const Icon(Icons.location_on_outlined),
                      title: Text(_results[index].displayName),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.pop(context, _results[index]),
                    ),
                  ),
          ),
          TextButton(
            onPressed: _showAttribution,
            child: const Text('© OpenStreetMap contributors'),
          ),
        ],
      ),
    ),
  );
}
