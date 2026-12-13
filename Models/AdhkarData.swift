import Foundation

enum AdhkarPeriod: String, CaseIterable, Identifiable {
    case morning = "Morning"
    case evening = "Evening"

    var id: String { rawValue }

    var systemIcon: String {
        switch self {
        case .morning: return "sunrise.fill"
        case .evening: return "moon.stars.fill"
        }
    }
}

enum AdhkarCategory: String, CaseIterable, Identifiable {
    case coreProtection = "Core Protection"
    case praiseGratitude = "Praise & Gratitude"
    case peaceWellBeing = "Peace & Well-Being"

    var id: String { rawValue }

    var systemIcon: String {
        switch self {
        case .coreProtection: return "shield.fill"
        case .praiseGratitude: return "sparkles"
        case .peaceWellBeing: return "heart.fill"
        }
    }
}

struct DhikrItem: Identifiable, Hashable {
    let id: String
    let category: AdhkarCategory
    let title: String
    let arabic: String
    let transliteration: String
    let translation: String
    let targetCount: Int
    let reference: String
}

/// Static, lightweight offline dataset of authentic Morning & Evening Adhkar.
enum AdhkarData {
    static func items(for period: AdhkarPeriod) -> [DhikrItem] {
        [
            // MARK: - Core Protection
            DhikrItem(
                id: "\(period.rawValue)_ayat_al_kursi",
                category: .coreProtection,
                title: "Ayat al-Kursi",
                arabic: "ٱللَّهُ لَآ إِلَـٰهَ إِلَّا هُوَ ٱلْحَىُّ ٱلْقَيُّومُ ۚ لَا تَأْخُذُهُۥ سِنَةٌۭ وَلَا نَوْمٌۭ ۚ لَّهُۥ مَا فِى ٱلسَّمَـٰوَٰتِ وَمَا فِى ٱلْأَرْضِ ۗ مَن ذَا ٱلَّذِى يَشْفَعُ عِندَهُۥٓ إِلَّا بِإِذْنِهِۦ ۚ يَعْلَمُ مَا بَيْنَ أَيْدِيهِمْ وَمَا خَلْفَهُمْ ۖ وَلَا يُحِيطُونَ بِشَىْءٍۢ مِّنْ عِلْمِهِۦٓ إِلَّا بِمَا شَآءَ ۚ وَسِعَ كُرْسِيُّهُ ٱلسَّمَـٰوَٰتِ وَٱلْأَرْضَ ۖ وَلَا يَـُٔودُهُۥ حِفْظُهُمَا ۚ وَهُوَ ٱلْعَلِىُّ ٱلْعَظِيمُ",
                transliteration: "Allahu la ilaha illa Huwal-Hayyul-Qayyum...",
                translation: "Allah — there is no deity except Him, the Ever-Living, the Sustainer of all existence. Neither drowsiness overtakes Him nor sleep. His Kursi extends over the heavens and the earth, and their preservation tires Him not.",
                targetCount: 1,
                reference: "Al-Baqarah 2:255"
            ),
            DhikrItem(
                id: "\(period.rawValue)_ikhlas",
                category: .coreProtection,
                title: "Surah Al-Ikhlas",
                arabic: "قُلْ هُوَ ٱللَّهُ أَحَدٌ ۝ ٱللَّهُ ٱلصَّمَدُ ۝ لَمْ يَلِدْ وَلَمْ يُولَدْ ۝ وَلَمْ يَكُن لَّهُۥ كُفُوًا أَحَدٌۢ",
                transliteration: "Qul Huwa Allahu Ahad, Allahus-Samad, lam yalid wa lam yulad, wa lam yakun lahu kufuwan ahad.",
                translation: "Say: He is Allah, the One; Allah, the Eternal Refuge. He neither begets nor is born, nor is there to Him any equivalent.",
                targetCount: 3,
                reference: "Surah 112 • 3×"
            ),
            DhikrItem(
                id: "\(period.rawValue)_falaq",
                category: .coreProtection,
                title: "Surah Al-Falaq",
                arabic: "قُلْ أَعُوذُ بِرَبِّ ٱلْفَلَقِ ۝ مِن شَرِّ مَا خَلَقَ ۝ وَمِن شَرِّ غَاسِقٍ إِذَا وَقَبَ ۝ وَمِن شَرِّ ٱلنَّفَّـٰثَـٰتِ فِى ٱلْعُقَدِ ۝ وَمِن شَرِّ حَاسِدٍ إِذَا حَسَدَ",
                transliteration: "Qul a'udhu bi-Rabbil-falaq, min sharri ma khalaq, wa min sharri ghasiqin idha waqab, wa min sharrin-naffathati fil-'uqad, wa min sharri hasidin idha hasad.",
                translation: "Say: I seek refuge in the Lord of daybreak from the evil of what He created, from the evil of darkness when it settles, and from the evil of an envier when he envies.",
                targetCount: 3,
                reference: "Surah 113 • 3×"
            ),
            DhikrItem(
                id: "\(period.rawValue)_nas",
                category: .coreProtection,
                title: "Surah An-Nas",
                arabic: "قُلْ أَعُوذُ بِرَبِّ ٱلنَّاسِ ۝ مَلِكِ ٱلنَّاسِ ۝ إِلَـٰهِ ٱلنَّاسِ ۝ مِن شَرِّ ٱلْوَسْوَاسِ ٱلْخَنَّاسِ ۝ ٱلَّذِى يُوَسْوِسُ فِى صُدُورِ ٱلنَّاسِ ۝ مِنَ ٱلْجِنَّةِ وَٱلنَّاسِ",
                transliteration: "Qul a'udhu bi-Rabbin-nas, Malikin-nas, Ilahin-nas, min sharril-waswasil-khannas, alladhi yuwaswisu fi sudurin-nas, minal-jinnati wan-nas.",
                translation: "Say: I seek refuge in the Lord of mankind, the Sovereign of mankind, the God of mankind, from the evil of the retreating whisperer who whispers into the hearts of mankind.",
                targetCount: 3,
                reference: "Surah 114 • 3×"
            ),

            // MARK: - Praise & Gratitude
            DhikrItem(
                id: "\(period.rawValue)_subhanallah_100",
                category: .praiseGratitude,
                title: "SubhanAllahi wa Bihamdihi",
                arabic: "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ",
                transliteration: "SubhanAllahi wa bihamdihi.",
                translation: "Glory is to Allah and praise is to Him. Whoever recites this 100 times in the morning and evening will have their sins forgiven even if they are like the foam of the sea.",
                targetCount: 100,
                reference: "Sahih Muslim • 100×"
            ),
            DhikrItem(
                id: "\(period.rawValue)_sayyid_istighfar",
                category: .praiseGratitude,
                title: "Sayyid al-Istighfar",
                arabic: "اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ بِذَنْبِي فَاغْفِرْ لِي فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ",
                transliteration: "Allahumma Anta Rabbi la ilaha illa Anta, khalaqtani wa ana 'abduka, wa ana 'ala 'ahdika wa wa'dika mastata'tu, a'udhu bika min sharri ma sana'tu, abu'u laka bi-ni'matika 'alayya, wa abu'u bi-dhanbi faghfir li fa-innahu la yaghfirudh-dhunuba illa Anta.",
                translation: "O Allah, You are my Lord, none has the right to be worshipped except You. You created me and I am Your servant. I acknowledge Your favor upon me and confess my sin, so forgive me, for none forgives sins except You.",
                targetCount: 1,
                reference: "Sahih al-Bukhari"
            ),
            period == .morning
                ? DhikrItem(
                    id: "Morning_remembrance",
                    category: .praiseGratitude,
                    title: "Morning Remembrance",
                    arabic: "أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ",
                    transliteration: "Asbahna wa asbahal-mulku lillah, wal-hamdulillahi, la ilaha illAllahu wahdahu la sharika lah, lahul-mulku wa lahul-hamdu wa Huwa 'ala kulli shay'in Qadir.",
                    translation: "We have reached the morning and at this very time all sovereignty belongs to Allah, and all praise is for Allah. None has the right to be worshipped except Allah alone, without partner.",
                    targetCount: 1,
                    reference: "Sahih Muslim"
                )
                : DhikrItem(
                    id: "Evening_remembrance",
                    category: .praiseGratitude,
                    title: "Evening Remembrance",
                    arabic: "أَمْسَيْنَا وَأَمْسَى الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ",
                    transliteration: "Amsayna wa amsal-mulku lillah, wal-hamdulillahi, la ilaha illAllahu wahdahu la sharika lah, lahul-mulku wa lahul-hamdu wa Huwa 'ala kulli shay'in Qadir.",
                    translation: "We have reached the evening and at this very time all sovereignty belongs to Allah, and all praise is for Allah. None has the right to be worshipped except Allah alone, without partner.",
                    targetCount: 1,
                    reference: "Sahih Muslim"
                ),

            // MARK: - Peace & Well-Being
            DhikrItem(
                id: "\(period.rawValue)_bismillah_yadurru",
                category: .peaceWellBeing,
                title: "Protection from All Harm",
                arabic: "بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ",
                transliteration: "Bismillahil-ladhi la yadurru ma'asmihi shay'un fil-ardi wa la fis-sama'i wa Huwas-Sami'ul-'Alim.",
                translation: "In the Name of Allah, with whose Name nothing on earth or in heaven can cause harm, and He is the All-Hearing, the All-Knowing.",
                targetCount: 3,
                reference: "Abu Dawud & Tirmidhi • 3×"
            ),
            DhikrItem(
                id: "\(period.rawValue)_raditu_billahi",
                category: .peaceWellBeing,
                title: "Contentment with Allah",
                arabic: "رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ صَلَّى اللَّهُ عَلَيْهِ وَسَلَّمَ نَبِيًّا",
                transliteration: "Raditu billahi Rabban, wa bil-Islami dinan, wa bi-Muhammadin (peace be upon him) nabiyya.",
                translation: "I am pleased with Allah as my Lord, with Islam as my religion, and with Muhammad (peace be upon him) as my Prophet.",
                targetCount: 3,
                reference: "Abu Dawud & Ahmad • 3×"
            ),
            DhikrItem(
                id: "\(period.rawValue)_ya_hayyu",
                category: .peaceWellBeing,
                title: "Seeking Allah's Mercy",
                arabic: "يَا حَيُّ يَا قَيُّومُ بِرَحْمَتِكَ أَسْتَغِيثُ أَصْلِحْ لِي شَأْنِي كُلَّهُ وَلَا تَكِلْنِي إِلَى نَفْسِي طَرْفَةَ عَيْنٍ",
                transliteration: "Ya Hayyu Ya Qayyum, bi-rahmatika astaghith, aslih li sha'ni kullahu wa la takilni ila nafsi tarfata 'ayn.",
                translation: "O Ever-Living, O Sustainer, in Your mercy I seek relief; rectify all of my affairs and do not leave me to myself even for the blink of an eye.",
                targetCount: 1,
                reference: "An-Nasa'i & Al-Hakim"
            )
        ]
    }
}
