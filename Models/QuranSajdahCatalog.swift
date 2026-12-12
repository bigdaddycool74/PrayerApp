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
}
