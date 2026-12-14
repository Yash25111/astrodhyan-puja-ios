import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../data/models/location_result.dart';
import '../../../widgets/app_appbar.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/app_snackbar.dart';
import '../../../widgets/app_text_field.dart';
import '../data/consultation_profile_store.dart';
import '../domain/consultation.dart';
import 'expert_widgets.dart';
import 'location_search_screen.dart';

/// Returns the selected birth profile to the existing chat or call flow.
class ConsultationDetailsScreen extends StatefulWidget {
  const ConsultationDetailsScreen({
    super.key,
    required this.type,
    required this.expert,
    required this.accountId,
    this.initialName,
  });

  final ConsultationType type;
  final PujaExpert expert;
  final String accountId;
  final String? initialName;

  @override
  State<ConsultationDetailsScreen> createState() =>
      _ConsultationDetailsScreenState();
}

class _ConsultationDetailsScreenState extends State<ConsultationDetailsScreen> {
  final _form = GlobalKey<FormState>();
  late final _store = ConsultationProfileStore(widget.accountId);
  late final _name = TextEditingController(text: widget.initialName);
  final _dateOfBirth = TextEditingController();
  final _timeOfBirth = TextEditingController();
  final _location = TextEditingController();

  LocationResult? _selectedLocation;
  List<ConsultationDetails>? _profiles;
  ConsultationDetails? _selectedProfile;
  bool _loadFailed = false;
  bool _addingProfile = false;
  bool _writingProfiles = false;
  bool _submitted = false;

  bool get _showForm => _addingProfile || _profiles?.isEmpty == true;

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  @override
  void dispose() {
    _name.dispose();
    _location.dispose();
    _dateOfBirth.dispose();
    _timeOfBirth.dispose();
    super.dispose();
  }

  // Profile step 2: Load the profiles when the form opens. Select the newest
  // saved profile by default, or show the birth details form on first use.
  Future<void> _loadProfiles() async {
    if (_loadFailed) setState(() => _loadFailed = false);
    try {
      final profiles = await _store.load();
      if (!mounted) return;
      setState(() {
        _profiles = profiles;
        _selectedProfile = profiles.firstOrNull;
      });
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  void _resetForm({String? name}) {
    _name.text = name ?? '';
    _dateOfBirth.clear();
    _timeOfBirth.clear();
    _location.clear();
    _selectedLocation = null;
  }

  void _addProfile() {
    if (_profiles?.isNotEmpty == true) _resetForm();
    setState(() => _addingProfile = true);
  }

  Future<void> _pickDate() async {
    final current = _dateOfBirth.text.isEmpty
        ? DateTime.now()
        : DateFormat('dd/MM/yyyy', 'en_US').parseStrict(_dateOfBirth.text);
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (date != null && mounted) {
      _dateOfBirth.text = DateFormat('dd/MM/yyyy', 'en_US').format(date);
    }
  }

  Future<void> _pickTime() async {
    final current = _timeOfBirth.text.isEmpty
        ? null
        : DateFormat('HH:mm', 'en_US').parseStrict(_timeOfBirth.text);
    final time = await showTimePicker(
      context: context,
      initialTime: current == null
          ? TimeOfDay.now()
          : TimeOfDay.fromDateTime(current),
    );
    if (time != null && mounted) {
      _timeOfBirth.text = DateFormat(
        'HH:mm',
        'en_US',
      ).format(DateTime(2000, 1, 1, time.hour, time.minute));
    }
  }

  Future<void> _pickLocation() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final selected = await Navigator.of(context).push<LocationResult>(
      MaterialPageRoute(builder: (_) => const LocationSearchScreen()),
    );
    if (!mounted || selected == null || !selected.isValid) return;
    setState(() {
      _selectedLocation = selected;
      _location.text = selected.displayName;
    });
  }

  Future<bool> _writeProfiles(List<ConsultationDetails> profiles) async {
    setState(() => _writingProfiles = true);
    try {
      await _store.save(profiles);
      return true;
    } catch (_) {
      if (mounted) {
        AppSnackBar.error(context, 'Could not save your profiles. Try again.');
      }
      return false;
    } finally {
      if (mounted) setState(() => _writingProfiles = false);
    }
  }

  // Profile step 3: Validate the form and save its birth details together.
  // Update the selection only after SharedPreferences confirms the write.
  Future<ConsultationDetails?> _saveNewProfile() async {
    if (_writingProfiles || _form.currentState?.validate() != true) return null;
    FocusManager.instance.primaryFocus?.unfocus();
    final location = _selectedLocation!;
    final profile = ConsultationDetails(
      name: _name.text.trim(),
      dateOfBirth: _dateOfBirth.text,
      timeOfBirth: _timeOfBirth.text,
      location: location.displayName,
      latitude: location.latitude,
      longitude: location.longitude,
    );
    final updated = [profile, ..._profiles!];
    if (!await _writeProfiles(updated) || !mounted) return null;
    setState(() {
      _profiles = updated;
      _selectedProfile = profile;
      _addingProfile = false;
    });
    return profile;
  }

  // Profile step 4: Confirm the deletion, save the remaining profiles, and
  // clear the old selection if the user just deleted it.
  Future<void> _deleteProfile(ConsultationDetails profile) async {
    final confirmed = await AppDialog.show<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: 'Delete profile?',
        content: Text('Remove ${profile.name} from your saved profiles?'),
        actions: [
          AppDialogAction(
            label: 'Cancel',
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppDialogAction.destructive(
            label: 'Delete',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _writingProfiles) return;

    final updated = _profiles!.where((item) => item != profile).toList();
    if (!await _writeProfiles(updated) || !mounted) return;
    setState(() {
      _profiles = updated;
      if (_selectedProfile == profile) _selectedProfile = updated.firstOrNull;
      if (updated.isEmpty) _resetForm(name: widget.initialName);
    });
  }

  // Profile step 5: Return the selected details to the existing session flow.
  // For a first consultation, save the completed form before returning it.
  Future<void> _start() async {
    if (_submitted || _writingProfiles) return;
    final profile = _showForm ? await _saveNewProfile() : _selectedProfile;
    if (profile == null ||
        !mounted ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _submitted = true;
    Navigator.of(context).pop(profile);
  }

  @override
  Widget build(BuildContext context) {
    final chat = widget.type == ConsultationType.chat;
    final profiles = _profiles;
    final ready = profiles != null && !_writingProfiles;
    return Scaffold(
      appBar: AppAppBar(
        titleText: 'Your details',
        // Profile step 6: Add and select profiles on the same screen. The
        // Save profile action returns to the list so the user can start later.
        actions: [
          if (!_addingProfile)
            TextButton.icon(
              onPressed: ready ? _addProfile : null,
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 20),
              label: const Text('Add profile'),
            ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.all(16),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            Text(
              '${chat ? 'Chat' : 'Call'} with ${widget.expert.name}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 20),
            if (profiles == null)
              ConsultationNotice(
                message: _loadFailed
                    ? 'Could not load saved profiles.'
                    : 'Loading saved profiles…',
                loading: !_loadFailed,
                action: _loadFailed
                    ? TextButton(
                        onPressed: _loadProfiles,
                        child: const Text('Try again'),
                      )
                    : null,
              )
            else if (_showForm)
              _buildForm()
            else ...[
              Text(
                'Saved profiles',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              for (final profile in profiles) _profileTile(profile),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_addingProfile)
                TextButton(
                  onPressed: ready
                      ? () => setState(() => _addingProfile = false)
                      : null,
                  child: const Text('Cancel'),
                ),
              AppButton(
                text: _addingProfile
                    ? 'Save profile'
                    : (chat ? 'Start chat' : 'Start call'),
                enabled: ready && (_showForm || _selectedProfile != null),
                onPressed: _addingProfile ? _saveNewProfile : _start,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _profileTile(ConsultationDetails profile) {
    final selected = profile == _selectedProfile;
    return ListTile(
      key: ObjectKey(profile),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      selected: selected,
      selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
      enabled: !_writingProfiles,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
      ),
      title: Text(profile.name),
      subtitle: Text(
        '${profile.dateOfBirth} · ${profile.timeOfBirth}\n${profile.location}',
      ),
      isThreeLine: true,
      onTap: () => setState(() => _selectedProfile = profile),
      trailing: IconButton(
        tooltip: 'Delete profile for ${profile.name}',
        onPressed: _writingProfiles ? null : () => _deleteProfile(profile),
        icon: const Icon(Icons.delete_outline),
      ),
    );
  }

  Widget _buildForm() => Form(
    key: _form,
    child: Column(
      spacing: 16,
      children: [
        AppTextField(
          controller: _name,
          labelText: 'Name',
          textInputAction: TextInputAction.next,
          validator: (value) =>
              value == null || value.trim().isEmpty ? 'Enter your name' : null,
        ),
        TextFormField(
          controller: _dateOfBirth,
          readOnly: true,
          onTap: _pickDate,
          decoration: const InputDecoration(
            labelText: 'Date of birth',
            suffixIcon: Icon(Icons.calendar_today_outlined),
          ),
          validator: (value) => value == null || value.isEmpty
              ? 'Select your date of birth'
              : null,
        ),
        TextFormField(
          controller: _timeOfBirth,
          readOnly: true,
          onTap: _pickTime,
          decoration: const InputDecoration(
            labelText: 'Time of birth',
            suffixIcon: Icon(Icons.schedule),
          ),
          validator: (value) => value == null || value.isEmpty
              ? 'Select your time of birth'
              : null,
        ),
        TextFormField(
          controller: _location,
          readOnly: true,
          onTap: _pickLocation,
          decoration: const InputDecoration(
            labelText: 'Birth location',
            hintText: 'Search and select your birth location',
            suffixIcon: Icon(Icons.location_searching),
          ),
          validator: (_) => _selectedLocation?.isValid == true
              ? null
              : 'Search and select your birth location',
        ),
      ],
    ),
  );
}
