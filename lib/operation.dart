import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

/// Keep prompts visible even when AM reads from a terminal instead of stdin.
/// Only fixed shell code is executed. Arguments are passed through the environment.
Future<Process> startChange(
  String executable,
  String id,
  bool remove, {
  bool update = false,
}) {
  if (!RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._+-]*$').hasMatch(id)) {
    throw ArgumentError('Invalid package name');
  }
  final action = update
      ? '-u'
      : remove
      ? '-R'
      : '-ia';
  // AM can invoke sudo. Keep its authentication and prompts in a real terminal.
  if (executable.split('/').last == 'am' && !update) {
    for (final (path, flags) in [
      ('/usr/bin/gnome-terminal', ['--wait', '--']),
      ('/usr/bin/konsole', ['--nofork', '-e']),
      ('/usr/bin/xfce4-terminal', ['--disable-server', '-x']),
      ('/usr/bin/xterm', ['-e']),
    ]) {
      if (File(path).existsSync()) {
        return Process.start(path, [...flags, executable, action, id]);
      }
    }
    throw StateError('AM requires a supported terminal for authentication.');
  }
  return Process.start(
    '/usr/bin/script',
    ['-qefc', r'exec "$AG_CLI" "$AG_ACTION" "$AG_ID"', '/dev/null'],
    environment: {
      'SHELL': '/bin/sh',
      'AG_CLI': executable,
      'AG_ACTION': action,
      'AG_ID': id,
      'TERM': 'dumb',
      'LC_ALL': 'C.UTF-8',
    },
  );
}

class Operation extends StatefulWidget {
  final String executable, id;
  final bool remove;
  final List<String>? updates;
  final Future<bool> Function() verify;
  const Operation(
    this.executable,
    this.id,
    this.remove,
    this.verify, {
    super.key,
    this.updates,
  });
  @override
  State<Operation> createState() => _OperationState();
}

class _OperationState extends State<Operation> {
  final input = TextEditingController();
  final scroll = ScrollController();
  Process? process;
  String log = '';
  bool? success;
  bool interrupted = false;
  @override
  void initState() {
    super.initState();
    run();
  }

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void append(String chunk) {
    if (!mounted) return;
    setState(() {
      log = (log + chunk)
          .replaceAll(RegExp(r'\x1b\[[0-9;?]*[a-zA-Z]'), '')
          .replaceAll('\r\n', '\n');
      if (log.length > 32000) log = log.substring(log.length - 32000);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
    });
  }

  Future<void> run() async {
    setState(() {
      success = null;
      interrupted = false;
      log = '';
    });
    try {
      final failures = <String>[];
      final ids = widget.updates ?? [widget.id];
      for (final id in ids) {
        if (interrupted) break;
        append('\n[${ids.indexOf(id) + 1}/${ids.length}] $id\n');
        final p = await startChange(
          widget.executable,
          id,
          widget.remove,
          update: widget.updates != null,
        );
        process = p;
        const decoder = Utf8Decoder(allowMalformed: true);
        await Future.wait(
          [p.stdout, p.stderr].map((s) => s.transform(decoder).forEach(append)),
        );
        final code = await p.exitCode;
        process = null;
        if (code != 0) {
          failures.add(id);
          append('\n$id exited with code $code.\n');
        } else if (widget.updates != null) {
          append('\n$id · Check completed\n');
        }
      }
      final changed = await widget.verify();
      if (!changed) append('\nCould not confirm the change.');
      if (failures.isNotEmpty) append('\nFailed: ${failures.join(", ")}');
      if (interrupted) append('\nInterrupted');
      if (mounted) {
        setState(() => success = changed && failures.isEmpty && !interrupted);
      }
    } catch (e) {
      append('\n$e');
      if (mounted) setState(() => success = false);
    }
  }

  void send() {
    process?.stdin.writeln(input.text);
    input.clear();
  }

  @override
  Widget build(BuildContext context) {
    final action = widget.updates != null
        ? 'Update'
        : widget.remove
        ? 'Uninstall'
        : 'Install';
    return PopScope(
      canPop: success != null,
      child: AlertDialog(
        title: Text(
          '${widget.id} · ${switch (success) {
            null => widget.updates != null
                ? 'Updating…'
                : widget.remove
                ? 'Uninstalling…'
                : 'Installing…',
            true => 'Complete',
            false => '$action failed',
          }}',
        ),
        content: SizedBox(
          width: 580,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (success == null) const LinearProgressIndicator(),
              Flexible(
                child: Container(
                  width: double.infinity,
                  height: 270,
                  padding: const EdgeInsets.all(14),
                  color: const Color(0xff172033),
                  child: SingleChildScrollView(
                    controller: scroll,
                    child: SelectableText(
                      log,
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'monospace',
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
              if (success == null &&
                  widget.executable.split('/').last == 'am' &&
                  widget.updates == null)
                const Text('Complete the command in your terminal.')
              else if (success == null)
                TextField(
                  controller: input,
                  onSubmitted: (_) => send(),
                  decoration: InputDecoration(
                    hintText:
                        'Reply to CLI prompts here · Never enter passwords',
                    suffixIcon: IconButton(
                      onPressed: send,
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          if (success == null)
            TextButton(
              onPressed: () {
                interrupted = true;
                process?.stdin.write('\x03');
              },
              child: const Text('Interrupt'),
            ),
          if (success == false && widget.updates == null)
            TextButton(onPressed: run, child: const Text('Retry')),
          if (success != null)
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
        ],
      ),
    );
  }
}
