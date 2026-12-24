import 'package:flutter/material.dart';

class PrintScheduleScreen extends StatefulWidget {
  final String scheduleText;
  const PrintScheduleScreen({required this.scheduleText, super.key});

  @override
  State<PrintScheduleScreen> createState() => _PrintScheduleScreenState();
}

class _PrintScheduleScreenState extends State<PrintScheduleScreen> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.scheduleText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Print Schedule"),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: TextField(
            controller: _controller,
            maxLines: null,
            expands: true,
            textAlignVertical: TextAlignVertical.top,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'Schedule details will appear here...',
            ),
          ),
        ),
      ),
    );
  }
}
