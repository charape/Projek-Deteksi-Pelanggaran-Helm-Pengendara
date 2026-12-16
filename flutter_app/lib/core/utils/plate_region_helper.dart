/// Helper pemetaan kode wilayah plat nomor TNKB Indonesia.
class PlateRegionHelper {
  PlateRegionHelper._();

  static const Map<String, String> _regionMap = {
    'BL': 'Aceh',
    'BB': 'Sumatera Utara Bagian Barat',
    'BK': 'Sumatera Utara (Medan, Deli Serdang, Binjai)',
    'BA': 'Sumatera Barat',
    'BM': 'Riau',
    'BH': 'Jambi',
    'BD': 'Bengkulu',
    'BP': 'Kepulauan Riau',
    'BG': 'Sumatera Selatan',
    'BN': 'Kepulauan Bangka Belitung',
    'BE': 'Lampung',
    'A': 'Banten (Serang, Cilegon, Pandeglang, Lebak)',
    'B': 'DKI Jakarta, Depok, Bekasi, Tangerang',
    'D': 'Bandung Raya & Cimahi',
    'E': 'Cirebon, Indramayu, Majalengka, Kuningan',
    'F': 'Bogor, Sukabumi, Cianjur',
    'T': 'Purwakarta, Karawang, Subang',
    'Z': 'Garut, Tasikmalaya, Ciamis, Banjar, Sumedang',
    'G': 'Pekalongan, Tegal, Brebes, Pemalang, Batang',
    'H': 'Semarang, Salatiga, Kendal, Demak',
    'K': 'Pati, Kudus, Jepara, Rembang, Blora, Grobogan',
    'R': 'Banyumas, Cilacap, Purbalingga, Banjarnegara',
    'AA': 'Kedu (Magelang, Purworejo, Kebumen, Temanggung, Wonosobo)',
    'AB': 'DI Yogyakarta',
    'AD': 'Solo Raya (Surakarta, Sukoharjo, Boyolali, Sragen, Karanganyar, Wonogiri, Klaten)',
    'L': 'Surabaya',
    'M': 'Madura (Bangkalan, Sampang, Pamekasan, Sumenep)',
    'N': 'Malang Raya, Pasuruan, Probolinggo, Lumajang',
    'P': 'Besuki (Jember, Banyuwangi, Bondowoso, Situbondo)',
    'S': 'Bojonegoro, Tuban, Lamongan, Mojokerto, Jombang',
    'W': 'Sidoarjo & Gresik',
    'AE': 'Madiun, Ngawi, Magetan, Ponorogo, Pacitan',
    'AG': 'Kediri, Blitar, Tulungagung, Nganjuk, Trenggalek',
    'DK': 'Bali',
    'DR': 'Pulau Lombok (NTB)',
    'EA': 'Pulau Sumbawa (NTB)',
    'DH': 'Pulau Timor (NTT)',
    'EB': 'Pulau Flores & Lembata (NTT)',
    'ED': 'Pulau Sumba (NTT)',
    'KB': 'Kalimantan Barat',
    'DA': 'Kalimantan Selatan',
    'KH': 'Kalimantan Tengah',
    'KT': 'Kalimantan Timur',
    'KU': 'Kalimantan Utara',
    'DB': 'Sulawesi Utara Daratan',
    'DL': 'Kepulauan Sangihe, Talaud, Sitaro',
    'DM': 'Gorontalo',
    'DN': 'Sulawesi Tengah',
    'DT': 'Sulawesi Tenggara',
    'DD': 'Sulawesi Selatan (Makassar, Gowa, Maros, Takalar)',
    'DP': 'Sulawesi Selatan Bagian Utara',
    'DW': 'Sulawesi Selatan Bagian Tengah',
    'DC': 'Sulawesi Barat',
    'DE': 'Maluku',
    'DG': 'Maluku Utara',
    'PA': 'Papua',
    'PB': 'Papua Barat',
  };

  static String normalizePlate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '';
    return raw
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9 ]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String getRegion(String? plateNumber) {
    final normalized = normalizePlate(plateNumber);
    if (normalized.isEmpty) return 'Wilayah Tidak Diketahui';
    final match = RegExp(r'^([A-Z]{1,2})(?:\s|\d|$)').firstMatch(normalized);
    if (match == null) return 'Wilayah Tidak Diketahui';
    final prefix = match.group(1) ?? '';
    if (_regionMap.containsKey(prefix)) {
      return _regionMap[prefix]!;
    }
    if (prefix.length == 2 && _regionMap.containsKey(prefix[0])) {
      return _regionMap[prefix[0]]!;
    }
    return 'Wilayah Tidak Diketahui';
  }
}
