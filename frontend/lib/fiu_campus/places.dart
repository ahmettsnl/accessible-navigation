import '../fiu_pilot/api.dart';

// Descriptive labels derived from the December FIU extract. Never infer access.
// Backend IDs are different from OSM IDs and can change after a reimport.
const _places = <(double, double, String)>[
  (35.3304283, 33.3611042, 'Boulevard · west'),
  (35.3300739, 33.3610758, 'West of building · north'),
  (35.3297925, 33.3610687, 'West of building · centre'),
  (35.3296066, 33.3610517, 'West of building · south'),
  (35.3294139, 33.3610304, 'West road · south end'),
  (35.3304403, 33.3620228, 'Boulevard · east'),
  (35.3298808, 33.361917, 'Car park · south junction'),
  (35.3299225, 33.3617222, 'Car park · southwest'),
  (35.3299653, 33.3616819, 'Car park · west turn'),
  (35.3302882, 33.3617344, 'Car park · northwest'),
  (35.330284, 33.3613907, 'North of building · centre'),
  (35.3302824, 33.3610901, 'North of building · west'),
  (35.3294677, 33.3619863, 'East road · south end'),
  (35.3297282, 33.362014, 'East road · centre'),
  (35.3297734, 33.3620012, 'East road · bend'),
  (35.3302739, 33.362002, 'Car park · northeast'),
  (35.329888, 33.3619373, 'Car park · south 1'),
  (35.3299119, 33.3619559, 'Car park · south 3'),
  (35.3298994, 33.3619521, 'Car park · south 2'),
  (35.329928, 33.3619586, 'Car park · east turn'),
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
  'Boulevard · west': 'Bulvar · batı',
  'West of building · north': 'Bina batısı · kuzey',
  'West of building · centre': 'Bina batısı · orta',
  'West of building · south': 'Bina batısı · güney',
  'West road · south end': 'Batı yolu · güney ucu',
  'Boulevard · east': 'Bulvar · doğu',
  'Car park · south junction': 'Otopark · güney ayrımı',
  'Car park · southwest': 'Otopark · güneybatı',
  'Car park · west turn': 'Otopark · batı dönüşü',
  'Car park · northwest': 'Otopark · kuzeybatı',
  'North of building · centre': 'Bina kuzeyi · orta',
  'North of building · west': 'Bina kuzeyi · batı',
  'East road · south end': 'Doğu yolu · güney ucu',
  'East road · centre': 'Doğu yolu · orta',
  'East road · bend': 'Doğu yolu · viraj',
  'Car park · northeast': 'Otopark · kuzeydoğu',
  'Car park · south 1': 'Otopark · güney 1',
  'Car park · south 3': 'Otopark · güney 3',
  'Car park · south 2': 'Otopark · güney 2',
  'Car park · east turn': 'Otopark · doğu dönüşü',
};
String localName(String label) => _aliases[label] ?? '';
