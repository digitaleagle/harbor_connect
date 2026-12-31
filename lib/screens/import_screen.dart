import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/database_service.dart';
import '../services/import_service.dart';

class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  final _textController = TextEditingController();
  bool _isImporting = false;
  double _progress = 0;
  String _status = 'Paste an export below, or open an export file.';
  String? _error;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _openFile() async {
    try {
      final file = await FilePicker.pickFile();
      if (file == null) return;
      final text = utf8.decode(await file.readAsBytes());
      if (!mounted) return;
      setState(() {
        _textController.text = text;
        _status = 'Opened ${file.name}.';
        _error = null;
        _progress = 0;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not open the file: $e');
    }
  }

  Future<void> _import() async {
    final database = ref.read(databaseServiceProvider);
    final DataImport data;
    try {
      data = DataImport.parse(
        _textController.text,
        allowedCollections: DatabaseService.exportCollections,
        toReference: database.documentAt,
      );
    } on FormatException catch (e) {
      setState(() => _error = e.message);
      return;
    }
    if (data.documentCount == 0) {
      setState(() => _error = 'There are no records in this export.');
      return;
    }
    setState(() => _error = null);
    if (await _confirm(data, database.projectId) != true || !mounted) return;

    setState(() {
      _isImporting = true;
      _progress = 0;
    });
    final result = await runImport(
      data: data,
      writeDocuments: database.writeRawDocuments,
      onProgress: (processed, collection) {
        if (!mounted) return;
        setState(() {
          _progress = processed / data.documentCount;
          _status = 'Importing $collection...';
        });
      },
    );
    if (!mounted) return;
    setState(() {
      _isImporting = false;
      _status = '${result.written} of ${data.documentCount} records imported.';
      if (result.failures.isNotEmpty) {
        _error = 'Not fully imported:\n'
            '${result.failures.entries.map((f) => '${f.key}: ${f.value}').join('\n')}';
      }
    });
  }

  Future<bool?> _confirm(DataImport data, String projectId) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Import ${data.documentCount} records?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('From: ${data.sourceProjectId ?? 'unknown project'}\nInto: $projectId'),
              const SizedBox(height: 12),
              for (final MapEntry(key: name, value: docs) in data.collections.entries)
                Text('$name: ${docs.length}'),
              const SizedBox(height: 12),
              const Text(
                'Records with the same ID will be replaced, and this cannot be undone. '
                'Other records are left alone.',
              ),
              if (!data.isObfuscated) ...[
                const SizedBox(height: 12),
                Text(
                  'This export is not obfuscated. It may contain real names and phone numbers.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Import')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final database = ref.watch(databaseServiceProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Import Data')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          // The menu hides this screen outside of dev, but on the web it can be opened by its address
          child: database.canImport
              ? _buildForm(context)
              : Center(
                  child: Text(
                    'Importing is turned off here. This app is connected to ${database.projectId}, '
                    'and data can only be imported into ${DatabaseService.importProjectId}.',
                    textAlign: TextAlign.center,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(value: _progress),
        const SizedBox(height: 8),
        Text(_status),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 16),
        Expanded(
          child: TextField(
            controller: _textController,
            readOnly: _isImporting,
            maxLines: null,
            expands: true,
            autocorrect: false,
            enableSuggestions: false,
            textAlignVertical: TextAlignVertical.top,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: const InputDecoration(
              hintText: 'Paste the exported JSON here...',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _isImporting ? null : _openFile,
              icon: const Icon(Icons.folder_open),
              label: const Text('Open File'),
            ),
            ValueListenableBuilder(
              valueListenable: _textController,
              builder: (context, value, _) => FilledButton.icon(
                onPressed: _isImporting || value.text.trim().isEmpty ? null : _import,
                icon: const Icon(Icons.upload),
                label: const Text('Import'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
