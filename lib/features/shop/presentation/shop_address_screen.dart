import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app_colors.dart';
import '../../../constants.dart';
import '../../../core/network/api_exception.dart';
import '../../../utils/validators.dart';
import '../../../widgets/app_appbar.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/app_search_field.dart';
import '../../../widgets/app_snackbar.dart';
import '../../../widgets/app_text_field.dart';
import '../data/shop_repository.dart';
import 'shop_cart_action.dart';
import 'shop_widgets.dart';

class ShopAddressScreen extends StatefulWidget {
  const ShopAddressScreen({super.key});

  static Future<bool?> openAddressForm(
    BuildContext context, {
    ShopAddress? address,
  }) => Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => _ShopAddressForm(address: address)),
  );

  @override
  State<ShopAddressScreen> createState() => _ShopAddressScreenState();
}

class _ShopAddressScreenState extends State<ShopAddressScreen> {
  late final _repository = context.read<ShopRepository>();
  late Future<List<ShopAddress>> _addresses = _repository.addresses();
  bool _deleting = false;

  void _reload() {
    final request = _repository.addresses();
    setState(() {
      _addresses = request;
    });
  }

  Future<void> _edit([ShopAddress? address]) async {
    final changed = await ShopAddressScreen.openAddressForm(
      context,
      address: address,
    );
    if (mounted && changed == true) _reload();
  }

  Future<void> _delete(ShopAddress address) async {
    final confirm = await AppDialog.show<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: 'Remove this address?',
        icon: Icons.location_off_outlined,
        content: Text(address.formatted),
        actions: [
          AppDialogAction(
            label: 'Cancel',
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          AppDialogAction.destructive(
            label: 'Remove',
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      await _repository.removeAddress(address.id);
      if (mounted) _reload();
    } catch (error) {
      if (mounted) AppSnackBar.error(context, error.toString());
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppAppBar(
      titleText: 'Delivery addresses',
      actions: [ShopCartAction(enabled: !_deleting)],
    ),
    body: ShopLoad(
      future: _addresses,
      onRetry: _reload,
      builder: (addresses) {
        if (addresses.isEmpty) {
          return const ShopNotice(message: 'You have no saved addresses.');
        }
        return ListView.separated(
          padding: shopPadding,
          itemCount: addresses.length,
          separatorBuilder: (_, _) =>
              const SizedBox(height: AppConstants.gapMedium),
          itemBuilder: (context, index) {
            final address = addresses[index];
            return AppCard(
              border: shopCardBorder,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppConstants.gapSmall,
                children: [
                  Text(
                    address.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(address.formatted),
                  if (address.phone.isNotEmpty) Text(address.phone),
                  if (address.isDefault) const Text('Default address'),
                  Wrap(
                    spacing: AppConstants.gap,
                    children: [
                      TextButton(
                        onPressed: _deleting ? null : () => _edit(address),
                        child: const Text('Edit'),
                      ),
                      IconButton(
                        tooltip: 'Remove address',
                        onPressed: _deleting ? null : () => _delete(address),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppConstants.gapSmall),
                  AppButton(
                    text: 'Deliver here',
                    width: double.infinity,
                    onPressed: _deleting
                        ? null
                        : () => Navigator.pop(context, address),
                  ),
                ],
              ),
            );
          },
        );
      },
    ),
    bottomNavigationBar: ShopFooter(
      child: AppButton(
        width: double.infinity,
        text: 'Add an address',
        onPressed: _deleting ? null : _edit,
      ),
    ),
  );
}

class _ShopAddressForm extends StatefulWidget {
  const _ShopAddressForm({this.address});

  final ShopAddress? address;

  @override
  State<_ShopAddressForm> createState() => _ShopAddressFormState();
}

class _ShopAddressFormState extends State<_ShopAddressForm> {
  static const _types = ['HOME', 'WORK', 'OTHER'];
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.address?.name);
  late final _phone = TextEditingController(text: widget.address?.phone);
  late final _alternate = TextEditingController(
    text: widget.address?.alternatePhone,
  );
  late final _line = TextEditingController(text: widget.address?.line);
  late final _landmark = TextEditingController(text: widget.address?.landmark);
  late final _city = TextEditingController(text: widget.address?.city);
  late final _state = TextEditingController(text: widget.address?.state);
  late final _pincode = TextEditingController(text: widget.address?.pincode);
  late bool _default = widget.address?.isDefault ?? false;
  late String _type = _types.contains(widget.address?.type.toUpperCase())
      ? widget.address!.type.toUpperCase()
      : _types.first;
  bool _saving = false;
  bool _lookingUpPin = false;
  int _pinRequest = 0;
  String? _pinMessage;
  String? _stateCode;
  late String? _locationPincode = widget.address?.pincode;

  @override
  void dispose() {
    for (final controller in [
      _name,
      _phone,
      _alternate,
      _line,
      _landmark,
      _city,
      _state,
      _pincode,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;

  String? _number(String? value, int digits) =>
      RegExp('^[0-9]{$digits}\$').hasMatch(value?.trim() ?? '')
      ? null
      : 'Enter $digits digits';

  Future<void> _changePincode(String value) async {
    final pincode = value.trim();
    final request = ++_pinRequest;
    final valid = _number(pincode, 6) == null;
    setState(() {
      _lookingUpPin = valid;
      _pinMessage = null;
      if (_locationPincode != null && pincode != _locationPincode) {
        _state.clear();
        _city.clear();
        _stateCode = null;
        _locationPincode = null;
      }
    });
    if (!valid) return;

    try {
      final location = await context.read<ShopRepository>().addressLocation(
        pincode,
      );
      if (!mounted || request != _pinRequest) return;
      setState(() {
        if (location == null) {
          _pinMessage =
              'No city or state found for this PIN code. Select them below.';
        } else {
          _state.text = location.state;
          _city.text = location.city;
          _stateCode = null;
          _locationPincode = pincode;
        }
      });
    } catch (_) {
      if (!mounted || request != _pinRequest) return;
      setState(
        () => _pinMessage =
            'PIN code lookup is unavailable. Select the state and city below.',
      );
    } finally {
      if (mounted && request == _pinRequest) {
        setState(() => _lookingUpPin = false);
      }
    }
  }

  Future<void> _pickState() async {
    final repository = context.read<ShopRepository>();
    FocusScope.of(context).unfocus();
    final state = await Navigator.of(context)
        .push<({String name, String code})>(
          MaterialPageRoute(
            builder: (_) => _AddressLocationPicker(
              label: 'state',
              load: repository.addressStates,
              nameOf: (state) => state.name,
            ),
          ),
        );
    if (!mounted || state == null) return;
    setState(() {
      if (_state.text.toLowerCase() != state.name.toLowerCase()) _city.clear();
      _state.text = state.name;
      _stateCode = state.code;
    });
  }

  Future<void> _pickCity() async {
    final repository = context.read<ShopRepository>();
    final stateName = _state.text;
    final stateCode = _stateCode;
    FocusScope.of(context).unfocus();
    final city = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => _AddressLocationPicker(
          label: 'city',
          load: () async {
            if (stateCode != null) return repository.addressCities(stateCode);
            final states = await repository.addressStates();
            final state = states
                .where(
                  (entry) =>
                      entry.name.toLowerCase() == stateName.toLowerCase(),
                )
                .firstOrNull;
            if (state == null) {
              throw const ApiException(
                'Go back and choose a state from the list.',
              );
            }
            return repository.addressCities(state.code);
          },
          nameOf: (city) => city,
        ),
      ),
    );
    if (!mounted || city == null) return;
    setState(() {
      _city.text = city;
      final pincode = _pincode.text.trim();
      _locationPincode = _number(pincode, 6) == null ? pincode : null;
      _pinMessage = null;
    });
  }

  Future<void> _save() async {
    if (_saving || _lookingUpPin || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final repository = context.read<ShopRepository>();
    setState(() => _saving = true);
    try {
      await repository.saveAddress(
        ShopAddress(
          id: widget.address?.id ?? '',
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          alternatePhone: _alternate.text.trim(),
          line: _line.text.trim(),
          landmark: _landmark.text.trim(),
          city: _city.text.trim(),
          state: _state.text.trim(),
          pincode: _pincode.text.trim(),
          type: _type,
          isDefault: _default,
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) AppSnackBar.error(context, error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: AppAppBar(
        titleText: widget.address == null ? 'Add address' : 'Edit address',
        actions: [ShopCartAction(enabled: !_saving)],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: shopPadding,
          children: [
            _field('Full name', _name, validator: _required),
            _mobileField('Mobile number', _phone),
            _mobileField(
              'Alternate mobile number (optional)',
              _alternate,
              optional: true,
            ),
            _field('House number and street', _line, validator: _required),
            _field('Landmark (optional)', _landmark),
            _field(
              'PIN code',
              _pincode,
              keyboard: TextInputType.number,
              validator: (value) => _number(value, 6),
              onChanged: _changePincode,
            ),
            if (_lookingUpPin)
              const Padding(
                padding: EdgeInsets.only(bottom: AppConstants.gapMedium),
                child: LinearProgressIndicator(
                  semanticsLabel: 'Looking up PIN code',
                ),
              ),
            if (_pinMessage case final message?)
              Padding(
                padding: const EdgeInsets.only(bottom: AppConstants.gapMedium),
                child: Text(
                  message,
                  style: const TextStyle(color: AppColors.subheading),
                ),
              ),
            _field(
              'State',
              _state,
              validator: _required,
              onTap: _pickState,
              enabled: !_lookingUpPin,
            ),
            _field(
              'City',
              _city,
              validator: _required,
              onTap: _pickCity,
              enabled: !_lookingUpPin && _state.text.isNotEmpty,
            ),
            Wrap(
              spacing: AppConstants.gap,
              children: [
                for (final type in _types)
                  ChoiceChip(
                    label: Text(shopLabel(type)),
                    selected: type == _type,
                    onSelected: _saving
                        ? null
                        : (_) => setState(() => _type = type),
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Default delivery address'),
              value: _default,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _default = value),
            ),
            AppButton(
              text: 'Save address',
              loading: _saving,
              onPressed: _lookingUpPin ? null : _save,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _mobileField(
    String label,
    TextEditingController controller, {
    bool optional = false,
  }) => _field(
    label,
    controller,
    keyboard: TextInputType.phone,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(
        10,
        maxLengthEnforcement: MaxLengthEnforcement.enforced,
      ),
    ],
    autovalidateMode: AutovalidateMode.onUserInteraction,
    validator: (value) => optional && (value?.trim().isEmpty ?? true)
        ? null
        : Validators.phone(value),
  );

  Widget _field(
    String label,
    TextEditingController controller, {
    TextInputType? keyboard,
    List<TextInputFormatter>? inputFormatters,
    AutovalidateMode? autovalidateMode,
    FormFieldValidator<String>? validator,
    ValueChanged<String>? onChanged,
    VoidCallback? onTap,
    bool enabled = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: AppConstants.gapMedium),
    child: AppTextField(
      labelText: label,
      controller: controller,
      enabled: enabled && !_saving,
      keyboardType: keyboard,
      inputFormatters: inputFormatters,
      autovalidateMode: autovalidateMode,
      validator: validator,
      onChanged: onChanged,
      onTap: onTap,
      readOnly: onTap != null,
      suffixIcon: onTap == null ? null : const Icon(Icons.arrow_drop_down),
    ),
  );
}

class _AddressLocationPicker<T> extends StatefulWidget {
  const _AddressLocationPicker({
    required this.label,
    required this.load,
    required this.nameOf,
  });

  final String label;
  final Future<List<T>> Function() load;
  final String Function(T) nameOf;

  @override
  State<_AddressLocationPicker<T>> createState() =>
      _AddressLocationPickerState<T>();
}

class _AddressLocationPickerState<T> extends State<_AddressLocationPicker<T>> {
  final _search = TextEditingController();
  late Future<List<T>> _results = widget.load();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppAppBar(titleText: 'Select ${widget.label}'),
    body: Column(
      children: [
        Padding(
          padding: shopPadding,
          child: AppSearchField(
            controller: _search,
            hintText: 'Search by name',
            onChanged: (value) =>
                setState(() => _query = value.trim().toLowerCase()),
          ),
        ),
        Expanded(
          child: ShopLoad(
            future: _results,
            onRetry: () => setState(() {
              _results = widget.load();
            }),
            builder: (results) {
              final matches = results
                  .where(
                    (entry) =>
                        widget.nameOf(entry).toLowerCase().contains(_query),
                  )
                  .toList();
              if (matches.isEmpty) {
                return const ShopNotice(message: 'No matching locations.');
              }
              return ListView.builder(
                itemCount: matches.length,
                itemBuilder: (context, index) {
                  final option = matches[index];
                  return ListTile(
                    title: Text(widget.nameOf(option)),
                    onTap: () => Navigator.pop(context, option),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}
