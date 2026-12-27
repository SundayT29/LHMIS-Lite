import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;
import 'package:uuid/uuid.dart';

import '../app_state.dart';
import '../models/member.dart';
import '../services/photos.dart';
import 'theme.dart';
import 'widgets.dart';

/// Register a newcomer, or edit one still on the phone ([existing]).
///
/// What is entered is kept on the phone while typing, so nothing is lost if the
/// phone closes the app (it may do so while the camera is open). It is kept as
/// a draft, which is never sent, until the person taps Submit.
class MemberFormScreen extends StatefulWidget {
  const MemberFormScreen({super.key, this.existing});

  final LocalRecord? existing;

  @override
  State<MemberFormScreen> createState() => _MemberFormScreenState();
}

class _MemberFormScreenState extends State<MemberFormScreen> with WidgetsBindingObserver {
  late MemberValues _values = widget.existing?.values ?? emptyMember();
  late String? _photo = widget.existing?.photo;
  Map<String, String> _errors = {};
  bool _changed = false;
  bool _saving = false;
  // Photos taken in this visit and not yet saved, removed if the changes are discarded.
  final List<String> _newPhotos = [];
  final _scroll = ScrollController();

  bool get _isNew => widget.existing == null;

  late final String _id = widget.existing?.id ?? const Uuid().v4();
  late final DateTime _createdAt = widget.existing?.createdAt ?? DateTime.now();
  Timer? _autosaveTimer;
  Future<void> _autosaving = Future.value();
  bool _autosaved = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  /// Leaving the app: keep what was typed at once, the phone may close it.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _autosave();
  }

  LocalRecord _record(RecordState state, String owner) => LocalRecord(
    id: _id,
    state: state,
    owner: owner,
    values: tidy(_values),
    photo: _photo,
    problems: state == RecordState.needsFixing ? widget.existing!.problems : const [],
    createdAt: _createdAt,
    updatedAt: DateTime.now(),
  );

  void _touched() {
    _changed = true;
    _autosaveTimer?.cancel();
    _autosaveTimer = Timer(const Duration(seconds: 1), _autosave);
  }

  /// Keep what has been entered so far. A submitted record being edited becomes
  /// a draft meanwhile, so half-finished changes are never sent.
  Future<void> _autosave({bool evenIfUntouched = false}) {
    _autosaveTimer?.cancel();
    if (!mounted || _saving || !(_changed || evenIfUntouched)) return _autosaving;
    final app = AppScope.read(context);
    final user = app.user;
    if (user == null) return _autosaving;
    final fixing = widget.existing?.state == RecordState.needsFixing;
    final record = _record(fixing ? RecordState.needsFixing : RecordState.draft, user.email);
    return _autosaving = _autosaving.then((_) async {
      try {
        await app.store.save(record);
        if (mounted && !_autosaved) setState(() => _autosaved = true);
      } on Exception {
        // Not kept this time; the next change tries again, and saving reports problems.
      }
    });
  }

  /// Put the phone back to how it was before this visit.
  Future<void> _undoAutosave(AppState app) async {
    _autosaveTimer?.cancel();
    await _autosaving;
    if (!_autosaved) return;
    final existing = widget.existing;
    await (existing == null ? app.store.remove(_id) : app.store.save(existing));
    _autosaved = false;
    await app.reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autosaveTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _set(String field, Object? value) => setState(() {
    _values = _values.set(field, value);
    _touched();
    _errors = Map.of(_errors)..remove(field);
  });

  void _photoProblem(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final app = AppScope.read(context);
    // The phone may close the app while the camera is open: keep the record first.
    await _autosave(evenIfUntouched: true);
    await app.photoPickedFor(_id);
    try {
      final taken = await pickPhoto(source);
      if (taken == null) return;
      setState(() {
        _newPhotos.add(taken);
        _photo = taken;
        _touched();
      });
    } on UnusablePicture {
      _photoProblem('That file cannot be used as a photo. Choose another picture.');
    } on Exception {
      _photoProblem(
        source == ImageSource.camera
            ? 'The photo could not be taken. Check the camera permission and try again.'
            : 'The photo could not be opened. Try again, or choose another picture.',
      );
    } finally {
      await app.photoPickedFor(null);
      if (!_changed) await _undoAutosave(app); // no photo and nothing typed: leave no empty draft behind
    }
  }

  Future<void> _save(RecordState state) async {
    final app = AppScope.read(context);
    final user = app.user;
    if (user == null) return;
    if (state == RecordState.ready) {
      final problems = problemsForReady(_values, app.reference);
      setState(() => _errors = problems);
      if (problems.isNotEmpty) {
        _scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        return;
      }
    }
    setState(() => _saving = true);
    _autosaveTimer?.cancel();
    await _autosaving;
    final existing = widget.existing;
    final record = _record(state, user.email);
    try {
      await app.store.save(record);
      // A photo replaced in this visit is no longer needed.
      if (existing?.photo != null && existing!.photo != _photo) await deletePhoto(existing.photo!);
      for (final taken in _newPhotos.where((taken) => taken != _photo)) {
        await deletePhoto(taken);
      }
      _newPhotos.clear();
      await app.reload();
    } on Exception {
      setState(() => _saving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The record could not be saved on the phone. Try again.')),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() => _changed = false);
    // A submitted record is complete: send it now if the phone is online (otherwise it goes
    // as soon as the connection is back). It runs in the background; the form does not wait.
    if (state == RecordState.ready) app.sendSubmitted();

    if (state == RecordState.ready && _isNew) {
      final another = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('Submitted'),
          content: Text('${displayName(record.values)} is sent to the website now if you are online, '
              'otherwise as soon as you are.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Done')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Add another')),
          ],
        ),
      );
      if (!mounted) return;
      if (another == true) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const MemberFormScreen()));
        return;
      }
    }
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final existing = widget.existing!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this record?'),
        content: Text('${displayName(existing.values)} will be removed from this phone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Brand.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final app = AppScope.read(context);
    setState(() => _saving = true);
    _autosaveTimer?.cancel();
    await _autosaving;
    for (final taken in _newPhotos) {
      await deletePhoto(taken);
    }
    await app.store.delete(existing);
    await app.reload();
    if (mounted) {
      setState(() => _changed = false);
      Navigator.pop(context);
    }
  }

  Future<void> _confirmLeave() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('What you entered since the last save will be lost.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep editing')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Brand.red),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard != true || !mounted) return;
    final app = AppScope.read(context);
    setState(() => _saving = true);
    await _undoAutosave(app);
    for (final taken in _newPhotos) {
      await deletePhoto(taken);
    }
    setState(() => _changed = false);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final reference = AppScope.of(context).reference;
    final existing = widget.existing;

    LabeledTextField text(
      String field, {
      String? label,
      String? hint,
      String? placeholder,
      TextInputType? keyboard,
      TextCapitalization capitalization = TextCapitalization.none,
      bool multiline = false,
    }) => LabeledTextField(
      label: label ?? labels[field]!,
      value: _values.text(field),
      onChanged: (value) => _set(field, value),
      required: requiredFields.contains(field),
      error: _errors[field],
      hint: hint,
      placeholder: placeholder,
      keyboardType: keyboard,
      capitalization: capitalization,
      multiline: multiline,
    );

    SelectField code(String field) => SelectField(
      label: labels[field]!,
      value: _values.text(field),
      options: reference.codesets[codeFields[field]] ?? const [],
      onChanged: (value) => _set(field, value),
      required: requiredFields.contains(field),
      error: _errors[field],
      clearLabel: requiredFields.contains(field) ? null : 'Not recorded',
    );

    return PopScope(
      canPop: !_changed || _saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(existing == null ? 'New person' : displayName(existing.values))),
        body: ListView(
          controller: _scroll,
          padding: const EdgeInsets.all(16),
          children: [
            if (existing?.state == RecordState.needsFixing && existing!.problems.isNotEmpty) ...[
              InfoBanner(
                tone: Tone.error,
                title: 'The website could not accept this record',
                message: existing.problems.map((problem) => '• ${describeProblem(problem)}').join('\n'),
              ),
              const SizedBox(height: 12),
            ],
            if (_errors.isNotEmpty) ...[
              InfoBanner(
                tone: Tone.error,
                title: 'Not complete yet',
                message:
                    'Fix the ${_errors.length} highlighted field${_errors.length == 1 ? '' : 's'}, '
                    'or save as a draft to finish later.',
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                CircleAvatar(
                  radius: 48,
                  backgroundColor: const Color(0xFFF5F5F4),
                  foregroundImage: _photo == null ? null : FileImage(File(_photo!)),
                  child: const Icon(Icons.person, size: 44, color: Brand.stone300),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _pickPhoto(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: Text(_photo == null ? 'Take photo' : 'Retake photo'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => _pickPhoto(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Choose photo'),
                      ),
                      if (_photo != null)
                        TextButton(
                          onPressed: () => setState(() {
                            _photo = null;
                            _touched();
                          }),
                          child: const Text('Remove photo'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Personal',
              children: [
                code('title'),
                text('first_name', capitalization: TextCapitalization.words),
                text('surname', capitalization: TextCapitalization.words),
                text('other_name', capitalization: TextCapitalization.words),
                code('gender'),
                code('relationship_status'),
                code('age_group'),
                DateField(
                  label: labels['dob']!,
                  value: _values.text('dob'),
                  onChanged: (value) => _set('dob', value),
                  error: _errors['dob'],
                  hint: 'Pick the real year if you know it. Birthdays are shown as day and month.',
                ),
                code('nationality'),
                text('profession', placeholder: 'Occupation'),
              ],
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Contact',
              children: [
                text('phone_number', keyboard: TextInputType.phone, placeholder: '080…'),
                text('phone_number_2', keyboard: TextInputType.phone),
                text('email', keyboard: TextInputType.emailAddress),
                SelectField(
                  label: labels['neighbourhood_id']!,
                  value: _values.text('neighbourhood_id'),
                  options: reference.neighbourhoods,
                  onChanged: (value) => _set('neighbourhood_id', value),
                  error: _errors['neighbourhood_id'],
                  emptyLabel: 'Not attached',
                  clearLabel: 'Not attached',
                ),
                text('address', multiline: true),
              ],
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Church life',
              children: [
                DateField(
                  label: labels['visit_date']!,
                  value: _values.text('visit_date'),
                  onChanged: (value) => _set('visit_date', value),
                  error: _errors['visit_date'],
                  required: true,
                ),
                text('invited_by', placeholder: 'Name of the person', capitalization: TextCapitalization.words),
                text('present_location', placeholder: 'For members away from home'),
                ToggleRow(
                  label: labels['born_again']!,
                  value: _values.flag('born_again'),
                  onChanged: (on) => _set('born_again', on),
                ),
                if (_values.flag('born_again'))
                  LabeledTextField(
                    label: labels['born_again_year']!,
                    value: _values['born_again_year']?.toString(),
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    error: _errors['born_again_year'],
                    onChanged: (value) => _set('born_again_year', int.tryParse(value.replaceAll(RegExp(r'\D'), ''))),
                  ),
                ToggleRow(
                  label: labels['spirit_filled']!,
                  value: _values.flag('spirit_filled'),
                  onChanged: (on) => _set('spirit_filled', on),
                ),
                text('remarks', multiline: true),
              ],
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: labels['prayer_request']!,
              children: [
                text(
                  'prayer_request',
                  label: 'Anything we can pray about?',
                  hint: 'Optional',
                  capitalization: TextCapitalization.sentences,
                  multiline: true,
                ),
              ],
            ),
            if (existing != null) ...[
              const SizedBox(height: 24),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Brand.red,
                  side: const BorderSide(color: Brand.red),
                ),
                onPressed: _saving ? null : _delete,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Delete this record'),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Brand.stone200)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_autosaved) ...[
                  const Text(
                    'Kept on this phone as you type. Not sent until you submit.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Brand.stone500),
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Tooltip(
                        message: 'Keeps it on the phone. Drafts are never sent.',
                        child: OutlinedButton(
                          onPressed: _saving ? null : () => _save(RecordState.draft),
                          child: const Text('Save as draft'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Tooltip(
                        message: 'Checks the record is complete and sends it to the website (now, or when online).',
                        child: FilledButton.icon(
                          onPressed: _saving ? null : () => _save(RecordState.ready),
                          icon: const Icon(Icons.send),
                          label: const Text('Submit'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
