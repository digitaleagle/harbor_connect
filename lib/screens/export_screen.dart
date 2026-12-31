import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../services/database_service.dart';
import '../services/export_service.dart';

class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({super.key});

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen> {
  final _textController = TextEditingController();
  DataExport? _export;
  bool _isLoading = true;
  bool _isObfuscated = false;
  int _completed = 0;
  String? _loadingName;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final export = await loadExport(
      collectionNames: DatabaseService.exportCollections,
      readCollection: ref.read(databaseServiceProvider).getRawCollection,
      projectId: ref.read(databaseServiceProvider).projectId,
      onProgress: (completed, loading) {
        if (!mounted) return;
        setState(() {
          _completed = completed;
          _loadingName = loading;
        });
      },
    );
    if (!mounted) return;
    setState(() {
      _export = export;
      _isLoading = false;
      _showText();
    });
  }

  void _reload() {
    setState(() {
      _export = null;
      _isLoading = true;
      _completed = 0;
      _textController.clear();
    });
    _load();
  }

  void _toggleObfuscate() {
    setState(() {
      _isObfuscated = !_isObfuscated;
      _showText();
    });
  }

  void _showText() {
    _textController.text = _export!.toJsonText(obfuscate: _isObfuscated);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: _textController.text));
      _showMessage('Copied to the clipboard');
    } catch (e) {
      // Android refuses very large clipboard text
      _showMessage('Could not copy. Try Download instead. ($e)');
    }
  }

  Future<void> _download() async {
    final date = DateFormat('yyyy-MM-dd-HHmm').format(_export!.exportedAt);
    final suffix = _isObfuscated ? '-obfuscated' : '';
    try {
      final saved = await FilePicker.saveFile(
        fileName: 'harbor-connect-$date$suffix.json',
        bytes: utf8.encode(_textController.text),
        mimeType: 'application/json',
      );
      if (saved != null) _showMessage('Export saved');
    } catch (e) {
      _showMessage('Could not save the file: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasData = !_isLoading && _export!.collections.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Export Data'),
        actions: [
          IconButton(
            onPressed: _isLoading ? null : _reload,
            tooltip: 'Reload',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildStatus(context),
              const SizedBox(height: 16),
              Expanded(
                child: TextField(
                  controller: _textController,
                  readOnly: true,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: hasData ? _toggleObfuscate : null,
                    icon: Icon(_isObfuscated ? Icons.visibility : Icons.visibility_off),
                    label: Text(_isObfuscated ? 'Show Original' : 'Obfuscate'),
                  ),
                  FilledButton.icon(
                    onPressed: hasData ? _copy : null,
                    icon: const Icon(Icons.copy),
                    label: const Text('Copy'),
                  ),
                  FilledButton.icon(
                    onPressed: hasData ? _download : null,
                    icon: const Icon(Icons.download),
                    label: const Text('Download'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatus(BuildContext context) {
    final failures = _export?.failures ?? const <String, String>{};
    final String status;
    if (_isLoading) {
      status = 'Loading ${_loadingName ?? 'data'}...';
    } else {
      final names = _isObfuscated ? 'Names and phone numbers are obscured.' : 'Contains real names and phone numbers.';
      status = '${_export!.documentCount} records loaded. $names';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LinearProgressIndicator(value: _completed / DatabaseService.exportCollections.length),
        const SizedBox(height: 8),
        Text(status),
        if (failures.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'Not included in this export:\n'
            '${failures.entries.map((f) => '${f.key}: ${f.value}').join('\n')}',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    );
  }
}
