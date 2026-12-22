import 'package:material_ui/material_ui.dart' show IconData, Icons;
import '../fiu_pilot/api.dart';

// Descriptive labels derived from the December FIU extract. Never infer access.
// Backend IDs are different from OSM IDs and can change after a reimport.
const _places = <(double, double, String)>[
  (35.3304283, 33.3611042, 'Uğur Mumcu Blvd · west'),
  (35.3300739, 33.3610758, 'FIU west side · north'),
  (35.3297925, 33.3610687, 'FIU west side · middle'),
  (35.3296066, 33.3610517, 'FIU west side · south'),
  (35.3294139, 33.3610304, 'West road · south end'),
  (35.3304403, 33.3620228, 'Uğur Mumcu Blvd · east'),
  (35.3298808, 33.361917, 'Car park · south junction'),
  (35.3299225, 33.3617222, 'Car park · southwest corner'),
  (35.3299653, 33.3616819, 'Car park · west bend'),
  (35.3302882, 33.3617344, 'Car park · northwest corner'),
  (35.330284, 33.3613907, 'FIU front · centre'),
  (35.3302824, 33.3610901, 'FIU front · west corner'),
  (35.3294677, 33.3619863, 'East road · south end'),
  (35.3297282, 33.362014, 'East road · middle'),
  (35.3297734, 33.3620012, 'East road · parking bend'),
  (35.3302739, 33.362002, 'Car park · northeast corner'),
  (35.329888, 33.3619373, 'Car park · south bend west'),
  (35.3299119, 33.3619559, 'Car park · south bend east'),
  (35.3298994, 33.3619521, 'Car park · south bend middle'),
  (35.329928, 33.3619586, 'Car park · east bend'),
];
String pointName(StopPoint point) {
  final pos = point.position;
  for (final (lat, lon, name) in _places) {
    if ((pos.latitude - lat).abs() <= 0.000001 &&
        (pos.longitude - lon).abs() <= 0.000001) {
      return name;
    }
  }
  return point.label;
}

String searchable(String value) => value
    .replaceAll('İ', 'i')
    .toLowerCase()
    .replaceAll('ı', 'i')
    .replaceAll('ğ', 'g')
    .replaceAll('ü', 'u')
    .replaceAll('ö', 'o')
    .replaceAll('ş', 's')
    .replaceAll('ç', 'c')
    .trim();

// Turkish plan labels are search aliases only.
const _aliases = <String, String>{
  'Basement': 'Bodrum',
  'Ground Floor': 'Zemin',
  'First Floor': '1. Kat',
  'Pastry Shop': 'Pastane',
  'Central lift': 'Merkez asansör',
  'Lower entrance hall': 'Alt giriş holü',
  'Student Affairs': 'Öğrenci İşleri',
  'Admissions': 'Tanıtım ve Kabul',
  'Health Centre': 'Revir',
  'Accounting': 'Muhasebe',
  'Right entrance hall': 'Sağ giriş holü',
  'CR 105 · Group Study Room': 'CR 105 · Grup çalışma odası',
  'CR 106 · Workshop': 'CR 106 · Atölye',
  'Cafeteria': 'Kafeterya',
  'Conference Hall': 'Konferans salonu',
  'Computer Lab III': 'Bilgisayar laboratuvarı III',
  'Library': 'Kütüphane',
  'Computer Lab I': 'Bilgisayar laboratuvarı I',
  'Electrical and Electronics Lab': 'Elektrik-Elektronik laboratuvarı',
  'Chemistry Lab': 'Kimya laboratuvarı',
  'Physics Lab': 'Fizik laboratuvarı',
  'Digital Library': 'Elektronik kütüphane',
  'International Office': 'Uluslararası Ofis',
  'Conference Hall II': 'Konferans Salonu II',
  'Restroom lobby': 'WC holü',
  'AS 123 · Part-Time Office': 'AS 123 · Part Time Odası',
  'Right wing lift': 'Sağ blok asansörü',
  'Uğur Mumcu Blvd · west': 'Bulvar · batı',
  'FIU west side · north': 'Bina batısı · kuzey',
  'FIU west side · middle': 'Bina batısı · orta',
  'FIU west side · south': 'Bina batısı · güney',
  'West road · south end': 'Batı yolu · güney ucu',
  'Uğur Mumcu Blvd · east': 'Bulvar · doğu',
  'Car park · south junction': 'Otopark · güney ayrımı',
  'Car park · southwest corner': 'Otopark · güneybatı',
  'Car park · west bend': 'Otopark · batı dönüşü',
  'Car park · northwest corner': 'Otopark · kuzeybatı',
  'FIU front · centre': 'Bina kuzeyi · orta',
  'FIU front · west corner': 'Bina kuzeyi · batı',
  'East road · south end': 'Doğu yolu · güney ucu',
  'East road · middle': 'Doğu yolu · orta',
  'East road · parking bend': 'Doğu yolu · viraj',
  'Car park · northeast corner': 'Otopark · kuzeydoğu',
  'Car park · south bend west': 'Otopark · güney 1',
  'Car park · south bend east': 'Otopark · güney 3',
  'Car park · south bend middle': 'Otopark · güney 2',
  'Car park · east bend': 'Otopark · doğu dönüşü',
};
const _formerNames = <String, String>{
  'Uğur Mumcu Blvd · west': 'Boulevard · west',
  'Uğur Mumcu Blvd · east': 'Boulevard · east',
  'FIU west side · north': 'West of building · north',
  'FIU west side · middle': 'West of building · centre',
  'FIU west side · south': 'West of building · south',
  'FIU front · centre': 'North of building · centre',
  'FIU front · west corner': 'North of building · west',
  'East road · middle': 'East road · centre',
  'East road · parking bend': 'East road · bend',
  'Car park · south junction': 'Car park · south junction',
  'Car park · southwest corner': 'Car park · southwest',
  'Car park · west bend': 'Car park · west turn',
  'Car park · northwest corner': 'Car park · northwest',
  'Car park · northeast corner': 'Car park · northeast',
  'Car park · south bend west': 'Car park · south 1',
  'Car park · south bend middle': 'Car park · south 2',
  'Car park · south bend east': 'Car park · south 3',
  'Car park · east bend': 'Car park · east turn',
};
IconData campusPlaceIcon(String name) {
  if (name.startsWith('Car park')) return Icons.local_parking;
  if (name.startsWith('FIU ')) return Icons.school_outlined;
  if (name.contains('Blvd') || name.contains('road')) {
    return Icons.route_outlined;
  }
  return Icons.place_outlined;
}

bool matchesCampusPlace(String name, int id, String input) {
  final q = searchable(input);
  if (q.startsWith('#')) return q == '#$id';
  final extra = name.startsWith('Car park')
      ? 'parking lot otopark park yeri'
      : name.startsWith('FIU front')
      ? 'campus front kampüs önü bina önü'
      : name.startsWith('FIU west')
      ? 'campus west kampüs batı'
      : name.contains('Blvd')
      ? 'Uğur Mumcu Bulvarı boulevard'
      : '';
  final text = searchable(
    '$name ${localName(name)} ${_formerNames[name] ?? ""} $extra #$id',
  );
  return q.split(RegExp(r'\s+')).every(text.contains);
}

String localName(String label) => _aliases[label] ?? '';
