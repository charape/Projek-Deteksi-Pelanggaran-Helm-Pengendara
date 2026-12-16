"""Pemetaan kode wilayah TNKB (Tanda Nomor Kendaraan Bermotor) Indonesia."""

import re
from typing import Dict, Optional

TNKB_REGION_MAP: Dict[str, str] = {
    # Sumatera
    "BL": "Aceh",
    "BB": "Sumatera Utara Bagian Barat",
    "BK": "Sumatera Utara (Medan, Deli Serdang, Binjai)",
    "BA": "Sumatera Barat",
    "BM": "Riau",
    "BH": "Jambi",
    "BD": "Bengkulu",
    "BP": "Kepulauan Riau",
    "BG": "Sumatera Selatan",
    "BN": "Kepulauan Bangka Belitung",
    "BE": "Lampung",
    # Banten, DKI Jakarta, Jawa Barat
    "A": "Banten (Serang, Cilegon, Pandeglang, Lebak)",
    "B": "DKI Jakarta, Depok, Bekasi, Tangerang",
    "D": "Bandung Raya & Cimahi",
    "E": "Cirebon, Indramayu, Majalengka, Kuningan",
    "F": "Bogor, Sukabumi, Cianjur",
    "T": "Purwakarta, Karawang, Subang",
    "Z": "Garut, Tasikmalaya, Ciamis, Banjar, Sumedang",
    # Jawa Tengah & DI Yogyakarta
    "G": "Pekalongan, Tegal, Brebes, Pemalang, Batang",
    "H": "Semarang, Salatiga, Kendal, Demak",
    "K": "Pati, Kudus, Jepara, Rembang, Blora, Grobogan",
    "R": "Banyumas, Cilacap, Purbalingga, Banjarnegara",
    "AA": "Kedu (Magelang, Purworejo, Kebumen, Temanggung, Wonosobo)",
    "AB": "DI Yogyakarta",
    "AD": "Solo Raya (Surakarta, Sukoharjo, Boyolali, Sragen, Karanganyar, Wonogiri, Klaten)",
    # Jawa Timur
    "L": "Surabaya",
    "M": "Madura (Bangkalan, Sampang, Pamekasan, Sumenep)",
    "N": "Malang Raya, Pasuruan, Probolinggo, Lumajang",
    "P": "Besuki (Jember, Banyuwangi, Bondowoso, Situbondo)",
    "S": "Bojonegoro, Tuban, Lamongan, Mojokerto, Jombang",
    "W": "Sidoarjo & Gresik",
    "AE": "Madiun, Ngawi, Magetan, Ponorogo, Pacitan",
    "AG": "Kediri, Blitar, Tulungagung, Nganjuk, Trenggalek",
    # Bali & Nusa Tenggara
    "DK": "Bali",
    "DR": "Pulau Lombok (NTB)",
    "EA": "Pulau Sumbawa (NTB)",
    "DH": "Pulau Timor (NTT)",
    "EB": "Pulau Flores & Lembata (NTT)",
    "ED": "Pulau Sumba (NTT)",
    # Kalimantan
    "KB": "Kalimantan Barat",
    "DA": "Kalimantan Selatan",
    "KH": "Kalimantan Tengah",
    "KT": "Kalimantan Timur",
    "KU": "Kalimantan Utara",
    # Sulawesi
    "DB": "Sulawesi Utara Daratan",
    "DL": "Kepulauan Sangihe, Talaud, Sitaro",
    "DM": "Gorontalo",
    "DN": "Sulawesi Tengah",
    "DT": "Sulawesi Tenggara",
    "DD": "Sulawesi Selatan (Makassar, Gowa, Maros, Takalar)",
    "DP": "Sulawesi Selatan Bagian Utara (Parepare, Barru, Pinrang, Luwu)",
    "DW": "Sulawesi Selatan Bagian Tengah (Bone, Soppeng, Wajo, Sinjai)",
    "DC": "Sulawesi Barat",
    # Maluku & Papua
    "DE": "Maluku",
    "DG": "Maluku Utara",
    "PA": "Papua",
    "PB": "Papua Barat",
}


def normalize_plate_number(raw_plate: Optional[str]) -> str:
    """Bersihkan karakter non-alfanumerik dan rapikan spasi plat nomor."""
    if not raw_plate:
        return ""
    cleaned = re.sub(r"[^A-Za-z0-9 ]+", " ", raw_plate).upper()
    cleaned = re.sub(r"\s+", " ", cleaned).strip()
    return cleaned


def extract_plate_prefix(plate_number: Optional[str]) -> str:
    """Ambil kode huruf awal plat nomor (1-2 huruf)."""
    normalized = normalize_plate_number(plate_number)
    if not normalized:
        return ""
    match = re.match(r"^([A-Z]{1,2})(?:\s|\d|$)", normalized)
    if not match:
        return ""
    return match.group(1)


def get_plate_region(plate_number: Optional[str]) -> str:
    """Kembalikan nama wilayah TNKB Indonesia berdasarkan kode plat, atau 'Wilayah Tidak Diketahui'."""
    prefix = extract_plate_prefix(plate_number)
    if not prefix:
        return "Wilayah Tidak Diketahui"
    if prefix in TNKB_REGION_MAP:
        return TNKB_REGION_MAP[prefix]
    if len(prefix) == 2 and prefix[0] in TNKB_REGION_MAP:
        return TNKB_REGION_MAP[prefix[0]]
    return "Wilayah Tidak Diketahui"
