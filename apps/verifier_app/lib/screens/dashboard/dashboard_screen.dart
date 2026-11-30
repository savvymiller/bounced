import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/tapid_api_client.dart';
import '../../api/venue_summary.dart';

/// A second screen any signed-in user can open for their own account's
/// venue — not a manager-only view (see ROADMAP.md/the PR this landed in
/// for why). Fetches `GET /v1/summary` for a selectable date (defaulting
/// to today) and renders plain counts — no charting dependency for v1.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DateTime _selectedDate = DateTime.now().toUtc();
  Future<VenueSummary?>? _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final client = context.read<TapidApiClient?>();
    final future = client?.fetchSummary(date: _selectedDate);
    setState(() {
      _future = future;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.utc(2020),
      lastDate: DateTime.now().toUtc(),
    );
    if (picked == null) return;
    setState(() => _selectedDate = picked);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Venue summary'),
        actions: [
          IconButton(
            icon: const Icon(Icons.calendar_today),
            tooltip: 'Change date',
            onPressed: _pickDate,
          ),
        ],
      ),
      body: FutureBuilder<VenueSummary?>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final summary = snapshot.data;
          if (summary == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Could not load the summary.'),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
            );
          }
          return _buildSummary(summary);
        },
      ),
    );
  }

  Widget _buildSummary(VenueSummary summary) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(summary.date, style: Theme.of(context).textTheme.titleLarge),
        Text('${summary.totalEvents} scans'),
        const SizedBox(height: 16),
        _section('Result', summary.byRailResult),
        _section('Decision', summary.byHumanDecision),
        _section('Age band', summary.byAgeBand),
        _section('Sex', summary.bySex),
        _section('Home state', summary.byHomeState),
        if (summary.topHomeCities.isNotEmpty)
          _citySection(summary.topHomeCities),
      ],
    );
  }

  Widget _section(String title, Map<String, int> counts) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (counts.isEmpty)
            Text('No data', style: Theme.of(context).textTheme.bodySmall)
          else
            ...counts.entries.map((e) => Text('${e.key}: ${e.value}')),
        ],
      ),
    );
  }

  Widget _citySection(List<CityCount> cities) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Top home cities',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          ...cities.map((c) => Text('${c.city}: ${c.count}')),
        ],
      ),
    );
  }
}
