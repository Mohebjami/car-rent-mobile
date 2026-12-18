import 'package:country_picker/country_picker.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import '../../core/ui.dart';

/// The form reads an international number, while the user edits local digits.
class PhoneField extends StatefulWidget {
  final TextEditingController phone;
  const PhoneField(this.phone, {super.key});

  @override
  State<PhoneField> createState() => _PhoneFieldState();
}

class _PhoneFieldState extends State<PhoneField> {
  final local = TextEditingController();
  Country country = Country.parse('AF');

  @override
  void initState() {
    super.initState();
    local.text = widget.phone.text;
    _splitInternational();
    local.addListener(_update);
  }

  @override
  void dispose() {
    local.dispose();
    super.dispose();
  }

  // Some territories use a shared calling code plus an area code in the picker.
  bool _splitInternational() {
    final value = local.text.trim();
    if (!value.startsWith('+')) return false;
    try {
      final parsed = PhoneNumber.parse(value);
      final selected = Country.tryParse(parsed.isoCode.name);
      if (selected == null || !parsed.isValidLength()) return false;
      country = selected;
      final prefix = '+${country.phoneCode}';
      final digits = parsed.international.startsWith(prefix)
          ? parsed.international.substring(prefix.length)
          : parsed.nsn;
      local.value = TextEditingValue(
        text: digits,
        selection: TextSelection.collapsed(offset: digits.length),
      );
      return true;
    } on PhoneNumberException {
      return false;
    }
  }

  String? _international(String input) {
    if (!RegExp(r'^[0-9۰-۹٠-٩ ()\-\.]+$').hasMatch(input)) return null;
    try {
      final iso = IsoCode.fromJson(country.countryCode);
      final code = country.phoneCode;
      final parsed =
          code.length > 3 &&
              input.replaceAll(RegExp(r'[ ()\-.]'), '').length == 7
          ? PhoneNumber.parse('+$code$input')
          : PhoneNumber.parse(input, destinationCountry: iso);
      if (parsed.isoCode != iso || !parsed.isValidLength()) return null;
      final result = parsed.international;
      return RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(result) ? result : null;
    } on PhoneNumberException {
      return null;
    }
  }

  void _update() {
    if (_splitInternational()) setState(() {});
    widget.phone.text = _international(local.text.trim()) ?? '';
  }

  @override
  Widget build(BuildContext context) => Field(
    'Phone number',
    local,
    type: TextInputType.phone,
    check: (value) =>
        _international(value) == null ? 'Invalid phone number' : null,
    prefix: TextButton(
      onPressed: () => showCountryPicker(
        context: context,
        showPhoneCode: true,
        useSafeArea: true,
        countryFilter: IsoCode.values.map((iso) => iso.name).toList(),
        onSelect: (value) {
          if (!mounted) return;
          setState(() => country = value);
          _update();
        },
      ),
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      child: Row(
        textDirection: TextDirection.ltr,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(country.flagEmoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 6),
          Text('+${country.phoneCode}', textDirection: TextDirection.ltr),
          const Icon(Icons.arrow_drop_down, size: 20),
        ],
      ),
    ),
  );
}
