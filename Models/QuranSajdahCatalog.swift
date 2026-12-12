import Foundation

/// Static offline lookup of the standard 14/15 Sajdah al-Tilawah (prostration) verses in the Holy Quran.
enum QuranSajdahCatalog {
    struct VerseKey: Hashable {
        let surah: Int
        let ayah: Int
    }

    static let verses: Set<VerseKey> = [
        VerseKey(surah: 7, ayah: 206),   // Al-A'raf
        VerseKey(surah: 13, ayah: 15),   // Ar-Ra'd
        VerseKey(surah: 16, ayah: 50),   // An-Nahl
        VerseKey(surah: 17, ayah: 109),  // Al-Isra
        VerseKey(surah: 19, ayah: 58),   // Maryam
        VerseKey(surah: 22, ayah: 18),   // Al-Hajj (1st)
        VerseKey(surah: 22, ayah: 77),   // Al-Hajj (2nd - Shafi'i/Hanbali)
        VerseKey(surah: 25, ayah: 60),   // Al-Furqan
        VerseKey(surah: 27, ayah: 26),   // An-Naml
        VerseKey(surah: 32, ayah: 15),   // As-Sajdah
        VerseKey(surah: 38, ayah: 24),   // Sad
        VerseKey(surah: 41, ayah: 38),   // Fussilat
        VerseKey(surah: 53, ayah: 62),   // An-Najm
        VerseKey(surah: 84, ayah: 21),   // Al-Inshiqaq
        VerseKey(surah: 96, ayah: 19)    // Al-'Alaq
    ]

    static func isSajdah(surah: Int, ayah: Int) -> Bool {
        verses.contains(VerseKey(surah: surah, ayah: ayah))
    }

    // MARK: - Authentic Sajdah al-Tilawah Supplications

    struct Supplication: Identifiable, Hashable {
        let id: String
        let label: String
        let arabic: String
        let transliteration: String
        let translation: String
        let source: String
    }

    static let guideTitle = "Sajdah al-Tilawah"
    static let guideSubtitle = "Prostration of Recitation"
    static let rulingNote = "Perform one prostration (say Allahu Akbar going down; no tashahhud or taslim required)."

    static let primaryDua = Supplication(
        id: "sajdah_primary",
        label: "Primary Authentic Du'a",
        arabic: "سَجَدَ وَجْهِيَ لِلَّذِي خَلَقَهُ، وَشَقَّ سَمْعَهُ وَبَصَرَهُ بِحَوْلِهِ وَقُوَّتِهِ، فَتَبَارَكَ اللَّهُ أَحْسَنُ الْخَالِقِينَ",
        transliteration: "Sajada wajhiya lilladhi khalaqahu, wa shaqqa sam'ahu wa basarahu bi-hawlihi wa quwwatihi, fatabarakAllahu ahsanul-khaliqin.",
        translation: "\"My face has prostrated to the One Who created it, and brought forth its hearing and sight by His might and power. So blessed is Allah, the Best of Creators.\"",
        source: "Sunan Abi Dawud 1414 • Jami' at-Tirmidhi 580"
    )

    static let additionalDua = Supplication(
        id: "sajdah_additional",
        label: "Additional Authentic Du'a",
        arabic: "اللَّهُمَّ اكْتُبْ لِي بِهَا عِنْدَكَ أَجْرًا، وَضَعْ عَنِّي بِهَا وِزْرًا، وَاجْعَلْهَا لِي عِنْدَكَ ذُخْرًا، وَتَقَبَّلْهَا مِنِّي كَمَا تَقَبَّلْتَهَا مِنْ عَبْدِكَ دَاوُدَ",
        transliteration: "Allahummaktub li biha 'indaka ajran, wa da' 'anni biha wizran, waj'alha li 'indaka dhukhran, wa taqabbalha minni kama taqabbaltaha min 'abdika Dawud.",
        translation: "\"O Allah, record for me a reward with You through it, remove from me a burden through it, make it a treasure stored for me with You, and accept it from me just as You accepted it from Your servant Dawud.\"",
        source: "Jami' at-Tirmidhi 579 • Sunan Ibn Majah 1053"
    )

    static let standardTasbih = Supplication(
        id: "sajdah_tasbih",
        label: "Standard Tasbih Option (3×)",
        arabic: "سُبْحَانَ رَبِّيَ الأَعْلَى",
        transliteration: "Subhana Rabbiyal-A'la (3×)",
        translation: "\"Glory be to my Lord, the Most High.\"",
        source: "Sahih Muslim 772"
    )

    static let allSupplications: [Supplication] = [
        primaryDua,
        additionalDua,
        standardTasbih
    ]
}
