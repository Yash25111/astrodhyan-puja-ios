import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../data/models/location_result.dart';
import '../../../widgets/app_appbar.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_text_field.dart';
import '../domain/consultation.dart';
import 'location_search_screen.dart';

/// Returns validated details to the profile route. A session starts only
/// after this form is submitted, so leaving it has no signaling side effects.
class ConsultationDetailsScreen extends StatefulWidget {
  const ConsultationDetailsScreen({
    super.key,
    required this.type,
    required this.expert,
    this.initialName,
    this.initialDetails,
  });

  final ConsultationType type;
  final PujaExpert expert;
  final String? initialName;
  final ConsultationDetails? initialDetails;

  @override
  State<ConsultationDetailsScreen> createState() =>
      _ConsultationDetailsScreenState();
}

class _ConsultationDetailsScreenState extends State<ConsultationDetailsScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.initialDetails?.name ?? widget.initialName,
  );
  late final _location = TextEditingController(
    text: widget.initialDetails?.location,
  );
  late LocationResult? _selectedLocation =
      widget.initialDetails?.location.isNotEmpty == true
      ? LocationResult(
          displayName: widget.initialDetails!.location,
          latitude: widget.initialDetails!.latitude,
          longitude: widget.initialDetails!.longitude,
        )
      : null;
  late final _dateOfBirth = TextEditingController(
    text: widget.initialDetails?.dateOfBirth,
  );
  late final _timeOfBirth = TextEditingController(
    text: widget.initialDetails?.timeOfBirth,
  );
  bool _submitted = false;

  @override
  void dispose() {
    _name.dispose();
    _location.dispose();
    _dateOfBirth.dispose();
    _timeOfBirth.dispose();
    super.dispose();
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

  void _submit() {
    if (_submitted || !_form.currentState!.validate()) return;
    _submitted = true;
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.pop(
      context,
      ConsultationDetails(
        name: _name.text.trim(),
        latitude: _selectedLocation!.latitude,
        longitude: _selectedLocation!.longitude,
        location: _selectedLocation!.displayName,
        dateOfBirth: _dateOfBirth.text,
        timeOfBirth: _timeOfBirth.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chat = widget.type == ConsultationType.chat;
    return Scaffold(
      appBar: const AppAppBar(titleText: 'Your details'),
      body: SafeArea(
        child: Form(
          key: _form,
          // The Start button validates the complete form before returning details.
          autovalidateMode: AutovalidateMode.disabled,
          child: ListView(
            padding: const EdgeInsets.all(16),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              Text(
                '${chat ? 'Chat' : 'Call'} with ${widget.expert.name}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 20),
              AppTextField(
                controller: _name,
                labelText: 'Name',
                textInputAction: TextInputAction.next,
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter your name'
                    : null,
              ),
              const SizedBox(height: 16),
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
              const SizedBox(height: 16),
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
              const SizedBox(height: 16),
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
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: AppButton(
            text: chat ? 'Start chat' : 'Start call',
            onPressed: _submit,
          ),
        ),
      ),
    );
  }
}
