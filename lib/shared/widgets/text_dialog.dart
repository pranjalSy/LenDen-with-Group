import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A dialog with one text field. It owns its controller, so the field stays
/// valid while the dialog animates away. Returns the text, or null on Cancel.
Future<String?> showTextDialog(
  BuildContext context, {
  required String title,
  required String action,
  String initial = '',
  String? hint,
  String? prefix,
  bool number = false,
  TextStyle? style,
  TextAlign textAlign = TextAlign.start,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _TextDialog(
      title: title,
      action: action,
      initial: initial,
      hint: hint,
      prefix: prefix,
      number: number,
      style: style,
      textAlign: textAlign,
    ),
  );
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.action,
    required this.initial,
    required this.number,
    required this.textAlign,
    this.hint,
    this.prefix,
    this.style,
  });

  final String title;
  final String action;
  final String initial;
  final String? hint;
  final String? prefix;
  final bool number;
  final TextStyle? style;
  final TextAlign textAlign;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _ctl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _ctl,
        autofocus: true,
        textAlign: widget.textAlign,
        style: widget.style,
        keyboardType: widget.number ? const TextInputType.numberWithOptions(decimal: true) : null,
        inputFormatters:
            widget.number ? <TextInputFormatter>[FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))] : null,
        decoration: InputDecoration(hintText: widget.hint, prefixText: widget.prefix),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, _ctl.text), child: Text(widget.action)),
      ],
    );
  }
}
