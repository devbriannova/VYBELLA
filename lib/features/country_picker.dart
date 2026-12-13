import 'package:flutter/material.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

class DialCountry {
  final String name, code;
  final IsoCode iso;
  const DialCountry(this.name, this.code, this.iso);
}

const featuredCountries = [
  DialCountry('Kenya', '+254', IsoCode.KE),
  DialCountry('Uganda', '+256', IsoCode.UG),
  DialCountry('Tanzania', '+255', IsoCode.TZ),
  DialCountry('Rwanda', '+250', IsoCode.RW),
  DialCountry('South Africa', '+27', IsoCode.ZA),
  DialCountry('Nigeria', '+234', IsoCode.NG),
  DialCountry('Ghana', '+233', IsoCode.GH),
  DialCountry('Ethiopia', '+251', IsoCode.ET),
  DialCountry('Egypt', '+20', IsoCode.EG),
  DialCountry('United States', '+1', IsoCode.US),
  DialCountry('Canada', '+1', IsoCode.CA),
  DialCountry('United Kingdom', '+44', IsoCode.GB),
  DialCountry('India', '+91', IsoCode.IN),
  DialCountry('Pakistan', '+92', IsoCode.PK),
  DialCountry('China', '+86', IsoCode.CN),
  DialCountry('Japan', '+81', IsoCode.JP),
  DialCountry('Australia', '+61', IsoCode.AU),
  DialCountry('Germany', '+49', IsoCode.DE),
  DialCountry('France', '+33', IsoCode.FR),
  DialCountry('Spain', '+34', IsoCode.ES),
  DialCountry('Brazil', '+55', IsoCode.BR),
  DialCountry('United Arab Emirates', '+971', IsoCode.AE),
  DialCountry('Saudi Arabia', '+966', IsoCode.SA),
  DialCountry('International — enter +country code', '+', IsoCode.KE),
];

final dialCountries = <DialCountry>[
  ...featuredCountries.where((c) => c.code != '+'),
  for (final iso in IsoCode.values.where(
    (iso) => !featuredCountries.any((c) => c.iso == iso),
  ))
    DialCountry(
      iso.name,
      '+${PhoneNumber(isoCode: iso, nsn: '').countryCode}',
      iso,
    ),
];

class CountryPicker extends StatelessWidget {
  final DialCountry value;
  final ValueChanged<DialCountry> onChanged;
  const CountryPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: const Text('Country / dialing code'),
    subtitle: Text('${value.name} ${value.code}'),
    trailing: const Icon(Icons.expand_more),
    onTap: () async {
      final selected = await showModalBottomSheet<DialCountry>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => _CountrySheet(),
      );
      if (selected != null) onChanged(selected);
    },
  );
}

class _CountrySheet extends StatefulWidget {
  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  String query = '';
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .7,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Search country or code',
              ),
              onChanged: (v) => setState(() => query = v.toLowerCase()),
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                for (final c in dialCountries.where(
                  (c) => '${c.name} ${c.code}'.toLowerCase().contains(query),
                ))
                  ListTile(
                    title: Text(c.name),
                    trailing: Text(c.code),
                    onTap: () => Navigator.pop(context, c),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
