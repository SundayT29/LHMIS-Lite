/// Building blocks for the screens, in the website's colours.
library;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/member.dart';
import 'theme.dart';

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Brand.stone200),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title.toUpperCase(),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Brand.primaryDark, letterSpacing: 0.6),
          ),
        ),
        for (final child in children) ...[const SizedBox(height: 16), child],
      ],
    ),
  );
}

enum Tone { info, warn, error, success, neutral }

({Color background, Color text, IconData icon}) _look(Tone tone) => switch (tone) {
  Tone.info => (background: Brand.blueLight, text: Brand.blue, icon: Icons.info_outline),
  Tone.warn => (background: Brand.amberLight, text: Brand.amber, icon: Icons.warning_amber_rounded),
  Tone.error => (background: Brand.redLight, text: Brand.red, icon: Icons.error_outline),
  Tone.success => (background: Brand.greenLight, text: Brand.green, icon: Icons.check_circle_outline),
  Tone.neutral => (background: const Color(0xFFF5F5F4), text: const Color(0xFF57534E), icon: Icons.circle_outlined),
};

class InfoBanner extends StatelessWidget {
  const InfoBanner({super.key, required this.tone, this.title, required this.message});

  final Tone tone;
  final String? title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final look = _look(tone);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: look.background, borderRadius: BorderRadius.circular(10)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(look.icon, color: look.text, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null)
                    Text(title!, style: TextStyle(color: look.text, fontWeight: FontWeight.w700, fontSize: 14)),
                  Text(message, style: TextStyle(color: look.text, fontSize: 14)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StateBadge extends StatelessWidget {
  const StateBadge({super.key, required this.label, required this.tone});

  final String label;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final look = _look(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: look.background, borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: TextStyle(color: look.text, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// A field label with a red star when required.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.label, {super.key, this.required = false});

  final String label;
  final bool required;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text.rich(
      TextSpan(
        text: label,
        children: [if (required) const TextSpan(text: ' *', style: TextStyle(color: Brand.primary))],
      ),
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Brand.stone700),
    ),
  );
}

class LabeledTextField extends StatelessWidget {
  const LabeledTextField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.required = false,
    this.error,
    this.hint,
    this.placeholder,
    this.keyboardType,
    this.capitalization = TextCapitalization.none,
    this.multiline = false,
    this.maxLength,
  });

  final String label;
  final String? value;
  final ValueChanged<String> onChanged;
  final bool required;
  final String? error;
  final String? hint;
  final String? placeholder;
  final TextInputType? keyboardType;
  final TextCapitalization capitalization;
  final bool multiline;
  final int? maxLength;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FieldLabel(label, required: required),
      TextFormField(
        initialValue: value ?? '',
        onChanged: onChanged,
        keyboardType: multiline ? TextInputType.multiline : keyboardType,
        textCapitalization: capitalization,
        minLines: multiline ? 3 : 1,
        maxLines: multiline ? 6 : 1,
        maxLength: maxLength,
        decoration: InputDecoration(
          hintText: placeholder,
          errorText: error,
          helperText: hint,
          helperMaxLines: 3,
          counterText: '',
        ),
      ),
    ],
  );
}

/// A pick-list that opens as a full-screen list, with a search box for long lists.
class SelectField extends StatelessWidget {
  const SelectField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.required = false,
    this.error,
    this.emptyLabel = 'Choose…',
    this.clearLabel,
  });

  final String label;
  final String? value;
  final List<PickOption> options;
  final ValueChanged<String?> onChanged;
  final bool required;
  final String? error;
  final String emptyLabel;

  /// When set, the list offers this to clear the choice.
  final String? clearLabel;

  Future<void> _open(BuildContext context) async {
    // Leave the text box being typed in, so the keyboard does not pop back up
    // over the form when the list closes.
    FocusManager.instance.primaryFocus?.unfocus();
    final chosen = await Navigator.of(context).push<_Choice>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _OptionList(title: label, options: options, value: value, clearLabel: clearLabel),
      ),
    );
    if (chosen != null) onChanged(chosen.value);
  }

  @override
  Widget build(BuildContext context) {
    final chosen = options.where((option) => option.value == value).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(label, required: required),
        Semantics(
          button: true,
          label: '$label: ${chosen?.label ?? 'not chosen'}',
          excludeSemantics: true,
          child: InkWell(
            onTap: () => _open(context),
            borderRadius: BorderRadius.circular(10),
            child: InputDecorator(
              decoration: InputDecoration(errorText: error, suffixIcon: const Icon(Icons.expand_more)),
              child: Text(
                chosen?.label ?? value ?? emptyLabel,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, color: chosen != null ? Brand.stone900 : Brand.stone500),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Choice {
  const _Choice(this.value);
  final String? value;
}

class _OptionList extends StatefulWidget {
  const _OptionList({required this.title, required this.options, required this.value, this.clearLabel});

  final String title;
  final List<PickOption> options;
  final String? value;
  final String? clearLabel;

  @override
  State<_OptionList> createState() => _OptionListState();
}

class _OptionListState extends State<_OptionList> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final words = _search.trim().toLowerCase();
    final shown = words.isEmpty
        ? widget.options
        : widget.options.where((option) => option.label.toLowerCase().contains(words)).toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          if (widget.options.length > 10)
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Search…', prefixIcon: Icon(Icons.search)),
                onChanged: (text) => setState(() => _search = text),
              ),
            ),
          Expanded(
            child: ListView(
              children: [
                if (widget.clearLabel != null && widget.value != null)
                  ListTile(
                    title: Text(widget.clearLabel!, style: const TextStyle(color: Brand.stone500)),
                    onTap: () => Navigator.pop(context, const _Choice(null)),
                  ),
                if (widget.options.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No choices yet. Sync once to download the pick-lists.'),
                  )
                else if (shown.isEmpty)
                  const Padding(padding: EdgeInsets.all(24), child: Text('Nothing matches.')),
                for (final option in shown)
                  ListTile(
                    title: Text(option.label),
                    selected: option.value == widget.value,
                    trailing: option.value == widget.value ? const Icon(Icons.check, color: Brand.primary) : null,
                    onTap: () => Navigator.pop(context, _Choice(option.value)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "2026-11-30" as "30 Nov 2026".
String formatDate(String iso) => DateFormat('d MMM yyyy').format(DateTime.parse(iso));

class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.required = false,
    this.error,
    this.hint,
  });

  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool required;
  final String? error;
  final String? hint;

  Future<void> _pick(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus(); // keep the keyboard from popping back up
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: value == null ? now : DateTime.parse(value!),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: label,
    );
    if (picked != null) onChanged(isoDate(picked));
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FieldLabel(label, required: required),
      Semantics(
        button: true,
        label: '$label: ${value == null ? 'not set' : formatDate(value!)}',
        excludeSemantics: true,
        child: InkWell(
          onTap: () => _pick(context),
          borderRadius: BorderRadius.circular(10),
          child: InputDecorator(
            decoration: InputDecoration(
              errorText: error,
              helperText: hint,
              helperMaxLines: 3,
              suffixIcon: value != null && !required
                  ? IconButton(
                      tooltip: 'Clear ${label.toLowerCase()}',
                      icon: const Icon(Icons.close),
                      onPressed: () => onChanged(null),
                    )
                  : const Icon(Icons.calendar_today_outlined),
            ),
            child: Text(
              value == null ? 'Choose a date' : formatDate(value!),
              style: TextStyle(fontSize: 16, color: value == null ? Brand.stone500 : Brand.stone900),
            ),
          ),
        ),
      ),
    ],
  );
}

class ToggleRow extends StatelessWidget {
  const ToggleRow({super.key, required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Brand.stone700)),
    value: value,
    onChanged: onChanged,
  );
}
