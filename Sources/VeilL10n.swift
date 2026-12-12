import Foundation

enum VeilLang: String, CaseIterable, Identifiable {
    case en, cs, sk, de, fr, es, it, pl, pt, nl, sv, tr, uk, ja, ko, zh

    var id: String { rawValue }
    var shortCode: String { rawValue.uppercased() }

    var displayName: String {
        switch self {
        case .en: return "English"
        case .cs: return "Čeština"
        case .sk: return "Slovenčina"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .es: return "Español"
        case .it: return "Italiano"
        case .pl: return "Polski"
        case .pt: return "Português"
        case .nl: return "Nederlands"
        case .sv: return "Svenska"
        case .tr: return "Türkçe"
        case .uk: return "Українська"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .zh: return "中文"
        }
    }

    static var defaultForSystem: VeilLang {
        for pref in Locale.preferredLanguages {
            let c = pref.lowercased()
            if c.hasPrefix("cs") { return .cs }
            if c.hasPrefix("sk") { return .sk }
            if c.hasPrefix("de") { return .de }
            if c.hasPrefix("fr") { return .fr }
            if c.hasPrefix("es") { return .es }
            if c.hasPrefix("it") { return .it }
            if c.hasPrefix("pl") { return .pl }
            if c.hasPrefix("pt") { return .pt }
            if c.hasPrefix("nl") { return .nl }
            if c.hasPrefix("sv") { return .sv }
            if c.hasPrefix("tr") { return .tr }
            if c.hasPrefix("uk") { return .uk }
            if c.hasPrefix("ja") { return .ja }
            if c.hasPrefix("ko") { return .ko }
            if c.hasPrefix("zh") { return .zh }
            if c.hasPrefix("en") { return .en }
        }
        let region: String
        if #available(macOS 13.0, *) {
            region = (Locale.autoupdatingCurrent.region?.identifier ?? Locale.current.region?.identifier ?? "").uppercased()
        } else {
            region = (Locale.autoupdatingCurrent.regionCode ?? Locale.current.regionCode ?? "").uppercased()
        }
        switch region {
        case "CZ": return .cs
        case "SK": return .sk
        case "DE", "AT", "CH", "LI": return .de
        case "FR", "BE", "LU", "MC": return .fr
        case "ES", "MX", "AR", "CO", "CL", "PE": return .es
        case "IT", "SM", "VA": return .it
        case "PL": return .pl
        case "PT", "BR": return .pt
        case "NL": return .nl
        case "SE": return .sv
        case "TR": return .tr
        case "UA": return .uk
        case "JP": return .ja
        case "KR": return .ko
        case "CN", "TW", "HK", "MO": return .zh
        default: return .en
        }
    }
}

struct VeilL10n {
    let lang: VeilLang
    private func t(_ map: [VeilLang: String], en: String) -> String { map[lang] ?? en }

    var subtitle: String {
        t([
            .cs: "Čistá horní lišta", .sk: "Čistá horná lišta", .de: "Saubere Menüleiste",
            .fr: "Barre des menus épurée", .es: "Barra de menús limpia", .it: "Barra dei menu pulita",
            .pl: "Czysty pasek menu", .pt: "Barra de menus limpa", .nl: "Schone menubalk",
            .sv: "Ren menyrad", .tr: "Temiz menü çubuğu", .uk: "Чистий рядок меню",
            .ja: "クリーンなメニューバー", .ko: "깔끔한 메뉴 막대", .zh: "简洁菜单栏"
        ], en: "Clean Menu Bar")
    }

    var axNeededTitle: String {
        t([
            .cs: "Povolit Zpřístupnění (Accessibility)", .sk: "Povoliť Prístupnosť (Accessibility)",
            .de: "Bedienungshilfen erlauben", .fr: "Autoriser Accessibilité",
            .es: "Permitir Accesibilidad", .it: "Consenti Accessibilità",
            .pl: "Zezwól na Dostępność", .pt: "Permitir Acessibilidade",
            .nl: "Toegankelijkheid toestaan", .sv: "Tillåt Hjälpmedel",
            .tr: "Erişilebilirliğe İzin Ver", .uk: "Дозволити Спец. можливості",
            .ja: "アクセシビリティを許可", .ko: "손쉬운 사용 허용", .zh: "允许辅助功能权限"
        ], en: "Grant Accessibility Access")
    }

    var axNeededDesc: String {
        t([
            .cs: "Potřebné pro skrývání ikon bez mezer a vykreslení menu na průhledné liště.",
            .sk: "Potrebné pre skrývanie ikon bez medzier a vykreslenie menu na priehľadnej lište.",
            .de: "Erforderlich zum lückenlosen Ausblenden von Icons und für die transparente Menüleiste.",
            .fr: "Requis pour masquer les icônes sans espace et afficher les menus transparents.",
            .es: "Necesario para ocultar iconos sin huecos y mostrar la barra transparente.",
            .it: "Necessario per nascondere le icone senza spazi e per la barra trasparente.",
            .pl: "Wymagane do ukrywania ikon bez luk i przezroczystego paska menu.",
            .pt: "Necessário para ocultar ícones sem espaços e exibir a barra transparente.",
            .nl: "Vereist om iconen zonder gaten te verbergen en voor de transparante balk.",
            .sv: "Krävs för att dölja ikoner utan mellanrum och för transparent menyrad.",
            .tr: "Simgeleri boşluksuz gizlemek ve şeffaf menü çubuğu için gereklidir.",
            .uk: "Потрібно для приховування іконок без прогалин та прозорої панелі.",
            .ja: "アイコンを隙間なく隠し、透明メニューバーを描画するために必要です。",
            .ko: "아이콘을 빈틈없이 숨기고 투명 메뉴 막대를 표시하는 데 필요합니다.",
            .zh: "用于无空隙隐藏图标并渲染透明菜单栏标题。"
        ], en: "Required to hide icons with zero gaps and render native menu titles on the transparent bar.")
    }

    var menuBarAppsHeader: String {
        t([
            .cs: "Ikonky v horní liště", .sk: "Ikony v hornej lište", .de: "Menüleisten-Apps",
            .fr: "Apps de la barre", .es: "Apps en la barra", .it: "App nella barra",
            .pl: "Ikony na pasku", .pt: "Apps na barra", .nl: "Menubalk-apps",
            .sv: "Appar i menyraden", .tr: "Menü çubuğu uygulamaları", .uk: "Програми в рядку меню",
            .ja: "メニューバーのアプリ", .ko: "메뉴 막대 앱", .zh: "菜单栏应用"
        ], en: "Menu Bar Icons")
    }

    var noAppsDetected: String {
        t([
            .cs: "Žádné další ikonky v liště", .sk: "Žiadne ďalšie ikony v lište", .de: "Keine weiteren Icons",
            .fr: "Aucune autre icône", .es: "Sin otros iconos", .it: "Nessun'altra icona",
            .pl: "Brak innych ikon", .pt: "Sem outros ícones", .nl: "Geen andere iconen",
            .sv: "Inga andra ikoner", .tr: "Başka simge yok", .uk: "Немає інших іконок",
            .ja: "他のアイコンはありません", .ko: "다른 아이콘 없음", .zh: "没有其他图标"
        ], en: "No other menu bar icons")
    }

    var peekHiddenBtn: String {
        t([
            .cs: "Ukázat skryté", .sk: "Ukázať skryté", .de: "Versteckte zeigen",
            .fr: "Afficher masquées", .es: "Mostrar ocultos", .it: "Mostra nascoste",
            .pl: "Pokaż ukryte", .pt: "Mostrar ocultos", .nl: "Toon verborgen",
            .sv: "Visa dolda", .tr: "Gizlileri göster", .uk: "Показати приховані",
            .ja: "非表示を一時表示", .ko: "숨긴 아이콘 보기", .zh: "临时显示"
        ], en: "Peek Hidden")
    }

    var hideAgainBtn: String {
        t([
            .cs: "Znovu skrýt", .sk: "Znova skryť", .de: "Wieder ausblenden",
            .fr: "Masquer à nouveau", .es: "Ocultar de nuevo", .it: "Nascondi di nuovo",
            .pl: "Ukryj ponownie", .pt: "Ocultar novamente", .nl: "Weer verbergen",
            .sv: "Dölj igen", .tr: "Tekrar gizle", .uk: "Знову приховати",
            .ja: "再び隠す", .ko: "다시 숨기기", .zh: "重新隐藏"
        ], en: "Hide Again")
    }

    var hiddenBadge: String {
        t([
            .cs: "skryto", .sk: "skryté", .de: "versteckt", .fr: "masqué", .es: "oculto",
            .it: "nascosto", .pl: "ukryte", .pt: "oculto", .nl: "verborgen", .sv: "dold",
            .tr: "gizli", .uk: "приховано", .ja: "非表示", .ko: "숨김", .zh: "已隐藏"
        ], en: "hidden")
    }

    var transparentBarTitle: String {
        t([
            .cs: "Průhledná horní lišta", .sk: "Priehľadná horná lišta", .de: "Transparente Menüleiste",
            .fr: "Barre transparente", .es: "Barra transparente", .it: "Barra trasparente",
            .pl: "Przezroczysty pasek", .pt: "Barra transparente", .nl: "Transparante menubalk",
            .sv: "Transparent menyrad", .tr: "Şeffaf menü çubuğu", .uk: "Прозорий рядок меню",
            .ja: "透明メニューバー", .ko: "투명 메뉴 막대", .zh: "透明菜单栏"
        ], en: "Transparent Menu Bar")
    }

    var tintLabel: String {
        t([
            .cs: "Jemné ztmavení", .sk: "Jemné stmavenie", .de: "Tönung",
            .fr: "Teinte", .es: "Tinte", .it: "Tinta", .pl: "Przyciemnienie",
            .pt: "Tonalidade", .nl: "Tint", .sv: "Toning", .tr: "Ton",
            .uk: "Тонування", .ja: "ティント", .ko: "틴트", .zh: "柔和着色"
        ], en: "Tint")
    }

    var refreshBarBtn: String {
        t([
            .cs: "Obnovit", .sk: "Obnoviť", .de: "Aktualisieren",
            .fr: "Actualiser", .es: "Actualizar", .it: "Aggiorna", .pl: "Odśwież",
            .pt: "Atualizar", .nl: "Vernieuw", .sv: "Uppdatera", .tr: "Yenile",
            .uk: "Оновити", .ja: "更新", .ko: "새로고침", .zh: "刷新"
        ], en: "Refresh")
    }

    var launchAtLogin: String {
        t([
            .cs: "Po přihlášení", .sk: "Po prihlásení", .de: "Autostart",
            .fr: "Au démarrage", .es: "Al iniciar", .it: "Al login",
            .pl: "Autostart", .pt: "No login", .nl: "Autostart",
            .sv: "Vid start", .tr: "Otomatik başlat", .uk: "Автозапуск",
            .ja: "自動起動", .ko: "자동 시작", .zh: "开机自启"
        ], en: "Launch at Login")
    }

    var quitBtn: String {
        t([
            .cs: "Ukončit", .sk: "Ukončiť", .de: "Beenden", .fr: "Quitter", .es: "Salir",
            .it: "Esci", .pl: "Zakończ", .pt: "Sair", .nl: "Stop", .sv: "Avsluta",
            .tr: "Çıkış", .uk: "Вийти", .ja: "終了", .ko: "종료", .zh: "退出"
        ], en: "Quit")
    }
}
