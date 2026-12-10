import Foundation
import SwiftUI
import ParsecSDK

enum AppLanguage: String, CaseIterable, Hashable {
	case system
	case english
	case russian

	var displayName: String {
		switch self {
		case .system: return L("lang.system")
		case .english: return "English"
		case .russian: return "Русский"
		}
	}

	var isRussian: Bool {
		switch self {
		case .russian: return true
		case .english: return false
		case .system:
			let code = Locale.preferredLanguages.first ?? "en"
			return code.lowercased().hasPrefix("ru")
		}
	}
}

enum HostLayoutShortcut: String, CaseIterable, Hashable {
	case altShift
	case winSpace
	case ctrlShift

	var displayName: String {
		switch self {
		case .altShift: return "Alt + Shift"
		case .winSpace: return "Win + Space"
		case .ctrlShift: return "Ctrl + Shift"
		}
	}

	func sendToHost() {
		let modCode: UInt32
		let keyCode: UInt32
		switch self {
		case .altShift:
			modCode = 226 // LALT
			keyCode = 225 // LSHIFT
		case .winSpace:
			modCode = 227 // LGUI (Win)
			keyCode = 44  // SPACE
		case .ctrlShift:
			modCode = 224 // LCTRL
			keyCode = 225 // LSHIFT
		}
		CParsec.sendKeyboardMessage(keyCode: modCode, pressed: true)
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
			CParsec.sendKeyboardMessage(keyCode: keyCode, pressed: true)
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
				CParsec.sendKeyboardMessage(keyCode: keyCode, pressed: false)
				CParsec.sendKeyboardMessage(keyCode: modCode, pressed: false)
			}
		}
	}
}

enum CyrillicInputMode: String, CaseIterable, Hashable {
	case smartPaste
	case scancode

	var displayName: String {
		switch self {
		case .smartPaste: return L("kbd.cyrillic.paste")
		case .scancode: return L("kbd.cyrillic.scancode")
		}
	}
}

// MARK: - Smart Text / Cyrillic / Voice Dictation Dispatcher

enum SmartTextDispatcher {
	/// Sends single ASCII characters via raw HID scancodes; sends Cyrillic & dictated multi-char phrases
	/// cleanly via Parsec UTF-8 clipboard push + Ctrl+V (or Russian ЙЦУКЕН scancodes in scancode mode).
	static func sendText(_ text: String, pressEnterAfter: Bool = false) {
		guard !text.isEmpty else { return }

		let isSingleASCII = (text.count == 1 && text.utf8.count == 1)
		if isSingleASCII && !pressEnterAfter {
			CParsec.sendVirtualKeyboardInput(text: text)
			return
		}

		if SettingsHandler.cyrillicInputMode == .scancode && !pressEnterAfter {
			sendViaScancodes(text)
			return
		}

		// Hybrid / Smart UTF-8 Paste via Parsec native clipboard channel (User Data ID 7)
		let data = Data(text.utf8)
		CParsec.sendUserData(type: .clipboard, message: data)

		// Wait briefly for host clipboard update, then send Ctrl+V
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.045) {
			CParsec.sendKeyboardMessage(keyCode: 224, pressed: true) // LCTRL
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.015) {
				CParsec.sendKeyboardMessage(keyCode: 25, pressed: true) // V
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) {
					CParsec.sendKeyboardMessage(keyCode: 25, pressed: false)
					CParsec.sendKeyboardMessage(keyCode: 224, pressed: false)
					if pressEnterAfter {
						DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
							CParsec.sendKeyboardMessage(keyCode: 40, pressed: true)
							DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) {
								CParsec.sendKeyboardMessage(keyCode: 40, pressed: false)
							}
						}
					}
				}
			}
		}
	}

	private static func sendViaScancodes(_ text: String) {
		var delay: Double = 0.0
		for ch in text {
			let s = String(ch)
			if let (code, shift) = russianScancode(for: ch) {
				let d = delay
				DispatchQueue.main.asyncAfter(deadline: .now() + d) {
					if shift { CParsec.sendKeyboardMessage(keyCode: 225, pressed: true) }
					CParsec.sendKeyboardMessage(keyCode: code, pressed: true)
					DispatchQueue.main.asyncAfter(deadline: .now() + 0.018) {
						CParsec.sendKeyboardMessage(keyCode: code, pressed: false)
						if shift { CParsec.sendKeyboardMessage(keyCode: 225, pressed: false) }
					}
				}
				delay += 0.032
			} else {
				let d = delay
				DispatchQueue.main.asyncAfter(deadline: .now() + d) {
					CParsec.sendVirtualKeyboardInput(text: s)
				}
				delay += 0.032
			}
		}
	}

	// Standard Windows Russian ЙЦУКЕН -> USB HID scancode mapping
	private static func russianScancode(for ch: Character) -> (UInt32, Bool)? {
		let lower = Character(String(ch).lowercased())
		let isUpper = String(ch) != String(lower)
		switch lower {
		case "й": return (20, isUpper) // Q
		case "ц": return (26, isUpper) // W
		case "у": return (8, isUpper)  // E
		case "к": return (21, isUpper) // R
		case "е": return (23, isUpper) // T
		case "н": return (28, isUpper) // Y
		case "г": return (24, isUpper) // U
		case "ш": return (12, isUpper) // I
		case "щ": return (18, isUpper) // O
		case "з": return (19, isUpper) // P
		case "х": return (47, isUpper) // [
		case "ъ": return (48, isUpper) // ]
		case "ф": return (4, isUpper)  // A
		case "ы": return (22, isUpper) // S
		case "в": return (7, isUpper)  // D
		case "а": return (9, isUpper)  // F
		case "п": return (10, isUpper) // G
		case "р": return (11, isUpper) // H
		case "о": return (13, isUpper) // J
		case "л": return (14, isUpper) // K
		case "д": return (15, isUpper) // L
		case "ж": return (51, isUpper) // ;
		case "э": return (52, isUpper) // '
		case "я": return (29, isUpper) // Z
		case "ч": return (27, isUpper) // X
		case "с": return (6, isUpper)  // C
		case "м": return (25, isUpper) // V
		case "и": return (5, isUpper)  // B
		case "т": return (17, isUpper) // N
		case "ь": return (16, isUpper) // M
		case "б": return (54, isUpper) // ,
		case "ю": return (55, isUpper) // .
		case "ё": return (53, isUpper) // `
		default: return nil
		}
	}
}

// MARK: - Localization Dictionary (EN / RU)

func L(_ key: String) -> String {
	let ru = SettingsStore.shared.appLanguage.isRussian
	if ru, let v = AppStrings.ru[key] { return v }
	if let v = AppStrings.en[key] { return v }
	return key
}

private enum AppStrings {
	static let en: [String: String] = [
		"lang.system": "System",
		"settings.title": "Settings",
		"settings.cat.general": "Language & General",
		"settings.language": "App Language",
		"settings.cat.touch": "Touch & Mouse",
		"settings.touchMode": "Touch Mode",
		"settings.rightClick": "Right Click",
		"settings.cursorMomentum": "Cursor Momentum",
		"settings.tapToDrag": "Tap to Drag",
		"settings.pointerSpeed": "Pointer Speed",
		"settings.cursorSize": "Cursor Size",
		"settings.scrollSpeed": "Scroll Speed",
		"settings.reverseScroll": "Reverse Scrolling",
		"settings.pinchZoom": "Pinch to Zoom",
		"settings.cat.keyboard": "Keyboard & Voice",
		"settings.showKeyboardBtn": "Show Keyboard Button",
		"settings.optionAsCmd": "Option Key as Command",
		"settings.hostLayoutKey": "PC Language Switch",
		"settings.cyrillicMode": "Cyrillic / Dictation",
		"kbd.cyrillic.paste": "Smart UTF-8 Paste",
		"kbd.cyrillic.scancode": "Scancodes (ЙЦУКЕН)",
		"settings.cat.video": "Video",
		"settings.renderer": "Renderer",
		"settings.resolution": "Resolution",
		"settings.bitrate": "Bitrate",
		"settings.frameRate": "Frame Rate",
		"settings.constantFps": "Constant Frame Rate",
		"settings.codec": "Codec",
		"settings.cat.stream": "During a Stream",
		"settings.showStats": "Show Stream Stats",
		"settings.showRenderStats": "Show Render Stats",
		"settings.showMenuBtn": "Show Menu Button",
		"settings.menuEdgeSwipe": "Menu Edge Swipe",
		"settings.enablePiP": "Picture in Picture",
		"settings.startMuted": "Start Muted",
		"settings.syncClipboard": "Sync Clipboard",
		"settings.cat.dev": "Developer",
		"settings.autoReconnect": "Auto Reconnect",
		"settings.reconnectErrors": "Show Reconnect Errors",
		"settings.connLog": "Show Connection Log",
		"settings.shareLog": "Share",
		// Stream Menu
		"menu.hideButtons": "Hide Buttons",
		"menu.sound": "Sound",
		"menu.resolution": "Resolution",
		"menu.bitrate": "Bitrate",
		"menu.switchDisplay": "Switch Display",
		"menu.constantFps": "Constant Frame Rate",
		"menu.pinchZoom": "Pinch to Zoom",
		"menu.touchMode": "Touch Mode",
		"menu.virtualGamepad": "Virtual Gamepad",
		"menu.gamepadHub": "Gamepad & Quick Tune",
		"menu.workMode": "Work Mode (Pro Dock)",
		"menu.quickTune": "Quick Tune (Aim / Gyro)",
		"menu.editLayout": "Edit Gamepad Layout",
		"menu.gyroscope": "Gyroscope",
		"menu.screenTouch": "Screen Aim",
		"menu.profile": "Profile",
		"menu.dictate": "Voice / Text Input",
		"menu.settings": "Settings",
		"menu.disconnect": "Disconnect",
		// Gamepad / Editor / Quick Tune
		"gp.add": "Add",
		"gp.done": "Done",
		"gp.tune": "Tune",
		"gp.size": "Size",
		"gp.alpha": "Alpha",
		"gp.width": "Width",
		"gp.height": "Height",
		"gp.gyroOn": "Gyro ON",
		"gp.gyro": "Gyro",
		"gp.recenter": "Recenter",
		"gp.editHint": "Drag controls to move • Tap any control to tune, rebind or resize",
		"gp.quickTuneTitle": "Live Quick Tune",
		"gp.aimMode": "Touch Aim",
		"gp.aimSens": "Aim Sens",
		"gp.aimSmooth": "Smoothing",
		"gp.gyroSens": "Gyro Sens",
		"gp.opacity": "Opacity",
		"gp.editLayoutBtn": "Edit Layout",
		"gp.optionsBtn": "All Options",
		"gp.optionsTitle": "Gamepad Options",
		"gp.addTitle": "Add Control",
		"gp.tuneTitle": "Tune Control",
		"gp.close": "Close",
		"gp.rebindAction": "Change Action (Rebind)",
		"gp.turbo": "Turbo / Rapid Fire",
		"gp.turboRate": "Clicks / sec",
		"gp.undo": "Undo",
		"gp.redo": "Redo",
		"gp.copyStyle": "Copy Style",
		"gp.pasteStyle": "Paste Style",
		"gp.flipX": "Mirror X",
		"gp.centerX": "Center X",
		"gp.centerY": "Center Y",
		"gp.icon": "SF Icon",
		"gp.fillColor": "Fill Color",
		"gp.borderColor": "Border Color",
		"gp.textColor": "Text / Icon Color",
		"gp.borderWidth": "Border Width",
		"gp.cornerRadius": "Corner Radius",
		"gp.fontSize": "Font / Icon Size",
		"gp.multiAction": "Multi-Action (Steam Input)",
		"gp.longPressAction": "Long-Press Action",
		"gp.longPressDelay": "Long-Press Delay",
		"gp.doubleTapAction": "Double-Tap Action",
		"gp.ghostMode": "Ghost Mode (Auto-Fade)",
		"gp.ghostDelay": "Fade After Idle",
		"gp.ghostOpacity": "Faded Opacity",
		"gp.miniStats": "Mini Gaming Stats Badge (Ping • FPS • Battery)",
		"gp.macroBuilder": "Sequential Timed Macro",
		"gp.profileSwitch": "Profile Switch / Action Set",
		"gp.sniperSlow": "Sniper Slow-Aim",
		"gp.rotation": "Rotation",
		"gp.lockPosition": "Lock Position in Editor",
		"gp.autoLockTime": "Auto-Lock Hold Time",
		"gp.ringAlwaysOpen": "Always-Open Circular Ring",
		"gp.ringRadius": "Ring Radius",
		"gp.tabStyle": "Style",
		"gp.tabAction": "Action",
		"gp.tabPhysics": "Physics",
		"gp.tabAimGyro": "Aim & Gyro",
		"gp.tabHudQol": "HUD & QoL",
		"gp.tabProfiles": "Profiles",
		"gp.searchAction": "Search action (e.g. RT, SPACE, GTA)...",
		"gp.pedalAnalog": "Analog Pedal / Trigger Travel (0–100%)",
		"gp.scopeZoom": "Optical Scope Zoom",
		"gp.masterScale": "Master Scale",
		"gp.panicDone": "All stuck keys & inputs reset",
		// Work Mode (v5 Pro Work Studio)
		"work.pillTitle": "Work",
		"work.addTile": "Add Tile",
		"work.options": "Work Options",
		"work.exitMode": "Exit Work Mode",
		"work.deck": "Deck",
		"work.deckTitle": "Stream Deck",
		"work.nav": "Nav",
		"work.navTitle": "Mini Keyboard & Arrows",
		"work.jog": "Jog",
		"work.snip": "Snip",
		"work.snipTitle": "Quick Snippets & Clipboard",
		"work.pastePhone": "Paste iPhone Clipboard to PC",
		// Voice Dictation Bar
		"dictate.title": "Voice Dictation & Text",
		"dictate.placeholder": "Tap mic on keyboard to dictate or type RU/EN...",
		"dictate.send": "Send",
		"dictate.sendEnter": "Send + Enter",
		"dictate.switchLang": "Switch PC Lang",
		// Toasts
		"toast.hudHidden": "HUD hidden • Shake phone or swipe top edge for menu",
		"toast.hudShown": "Controls shown • Shake again to hide",
		"toast.gpActive": "Gamepad active • Shake phone or swipe top edge for menu",
		"toast.gyroRecentered": "Gyro center calibrated"
	]

	static let ru: [String: String] = [
		"lang.system": "Системный",
		"settings.title": "Настройки",
		"settings.cat.general": "Язык и основные",
		"settings.language": "Язык приложения",
		"settings.cat.touch": "Сенсор и мышь",
		"settings.touchMode": "Режим касаний",
		"settings.rightClick": "Правый клик",
		"settings.cursorMomentum": "Инерция курсора",
		"settings.tapToDrag": "Перетаскивание тапом",
		"settings.pointerSpeed": "Скорость курсора",
		"settings.cursorSize": "Размер курсора",
		"settings.scrollSpeed": "Скорость прокрутки",
		"settings.reverseScroll": "Инверсия прокрутки",
		"settings.pinchZoom": "Зум щипком",
		"settings.cat.keyboard": "Клавиатура и голос",
		"settings.showKeyboardBtn": "Кнопка клавиатуры",
		"settings.optionAsCmd": "Option как Command",
		"settings.hostLayoutKey": "Смена языка на ПК",
		"settings.cyrillicMode": "Кириллица и диктовка",
		"kbd.cyrillic.paste": "Умная вставка UTF-8",
		"kbd.cyrillic.scancode": "Скан-коды (ЙЦУКЕН)",
		"settings.cat.video": "Видео",
		"settings.renderer": "Рендерер",
		"settings.resolution": "Разрешение",
		"settings.bitrate": "Битрейт",
		"settings.frameRate": "Частота кадров",
		"settings.constantFps": "Постоянный FPS",
		"settings.codec": "Кодек",
		"settings.cat.stream": "Во время стрима",
		"settings.showStats": "Показывать статистику",
		"settings.showRenderStats": "Статистика рендера",
		"settings.showMenuBtn": "Кнопка меню",
		"settings.menuEdgeSwipe": "Свайп от края для меню",
		"settings.enablePiP": "Картинка в картинке",
		"settings.startMuted": "Запуск без звука",
		"settings.syncClipboard": "Синхр. буфера обмена",
		"settings.cat.dev": "Разработчик",
		"settings.autoReconnect": "Автопереподключение",
		"settings.reconnectErrors": "Ошибки переподключения",
		"settings.connLog": "Лог подключения",
		"settings.shareLog": "Поделиться",
		// Stream Menu
		"menu.hideButtons": "Скрыть кнопки",
		"menu.sound": "Звук",
		"menu.resolution": "Разрешение",
		"menu.bitrate": "Битрейт",
		"menu.switchDisplay": "Сменить монитор",
		"menu.constantFps": "Постоянный FPS",
		"menu.pinchZoom": "Зум щипком",
		"menu.touchMode": "Режим касаний",
		"menu.virtualGamepad": "Виртуальный геймпад",
		"menu.gamepadHub": "Геймпад и тюнинг",
		"menu.workMode": "Рабочий режим (Pro Dock)",
		"menu.quickTune": "Быстрый тюнинг (Сенса / Гиро)",
		"menu.editLayout": "Редактор раскладки",
		"menu.gyroscope": "Гироскоп",
		"menu.screenTouch": "Прицел экраном",
		"menu.profile": "Профиль",
		"menu.dictate": "Голосовой ввод / Текст",
		"menu.settings": "Настройки",
		"menu.disconnect": "Отключиться",
		// Gamepad / Editor / Quick Tune
		"gp.add": "Добавить",
		"gp.done": "Готово",
		"gp.tune": "Настроить",
		"gp.size": "Размер",
		"gp.alpha": "Прозр.",
		"gp.width": "Ширина",
		"gp.height": "Высота",
		"gp.gyroOn": "Гиро ВКЛ",
		"gp.gyro": "Гиро",
		"gp.recenter": "Центр",
		"gp.editHint": "Тяни кнопки для переноса • Тапни по кнопке для настройки и смены действия",
		"gp.quickTuneTitle": "Быстрый тюнинг в игре",
		"gp.aimMode": "Прицел",
		"gp.aimSens": "Сенса",
		"gp.aimSmooth": "Плавность",
		"gp.gyroSens": "Сенса гиро",
		"gp.opacity": "Прозрачность",
		"gp.editLayoutBtn": "Редактор",
		"gp.optionsBtn": "Все опции",
		"gp.optionsTitle": "Опции геймпада",
		"gp.addTitle": "Добавить элемент",
		"gp.tuneTitle": "Настройка элемента",
		"gp.close": "Закрыть",
		"gp.rebindAction": "Сменить действие",
		"gp.turbo": "Турбо / Авто-кликер",
		"gp.turboRate": "Нажатий / сек",
		"gp.undo": "Отменить",
		"gp.redo": "Повторить",
		"gp.copyStyle": "Копир. стиль",
		"gp.pasteStyle": "Встав. стиль",
		"gp.flipX": "Зеркало X",
		"gp.centerX": "Центр X",
		"gp.centerY": "Центр Y",
		"gp.icon": "SF-иконка",
		"gp.fillColor": "Цвет заливки",
		"gp.borderColor": "Цвет обводки",
		"gp.textColor": "Цвет текста / иконки",
		"gp.borderWidth": "Толщина обводки",
		"gp.cornerRadius": "Скругление углов",
		"gp.fontSize": "Размер шрифта / иконки",
		"gp.multiAction": "Мульти-действия (Steam Input)",
		"gp.longPressAction": "Долгое нажатие",
		"gp.longPressDelay": "Задержка долгого нажатия",
		"gp.doubleTapAction": "Двойной тап",
		"gp.ghostMode": "Режим «Призрак» (Auto-Fade)",
		"gp.ghostDelay": "Затухание через",
		"gp.ghostOpacity": "Прозрачность в покое",
		"gp.miniStats": "Мини-бейдж (Пинг • FPS • Заряд)",
		"gp.macroBuilder": "Последовательный макрос",
		"gp.profileSwitch": "Смена пресета (Action Set)",
		"gp.sniperSlow": "Снайпер-режим (медл. прицел)",
		"gp.rotation": "Поворот",
		"gp.lockPosition": "Замок позиции в редакторе",
		"gp.autoLockTime": "Время удержания для авто-замка",
		"gp.ringAlwaysOpen": "Постоянно открытое кольцо (Ring Pad)",
		"gp.ringRadius": "Радиус кольца",
		"gp.tabStyle": "Стиль",
		"gp.tabAction": "Действие",
		"gp.tabPhysics": "Физика",
		"gp.tabAimGyro": "Прицел и Гиро",
		"gp.tabHudQol": "HUD и QoL",
		"gp.tabProfiles": "Профили",
		"gp.searchAction": "Поиск действия (RT, SPACE, GTA)...",
		"gp.pedalAnalog": "Аналоговый ход педали / триггера (0–100%)",
		"gp.scopeZoom": "Оптический прицел (Scope Zoom)",
		"gp.masterScale": "Общий масштаб",
		"gp.panicDone": "Все залипшие клавиши сброшены",
		// Work Mode (v5 Pro Work Studio)
		"work.pillTitle": "Работа",
		"work.addTile": "Кнопка",
		"work.options": "Настройки Work",
		"work.exitMode": "Выйти из Work Mode",
		"work.deck": "Пульт",
		"work.deckTitle": "Stream Deck",
		"work.nav": "Клавиши",
		"work.navTitle": "Мини-клавиатура и стрелки",
		"work.jog": "Колесо",
		"work.snip": "Буфер",
		"work.snipTitle": "Сниппеты и буфер iPhone",
		"work.pastePhone": "Вставить буфер iPhone на ПК",
		// Voice Dictation Bar
		"dictate.title": "Голосовой ввод и текст",
		"dictate.placeholder": "Нажми микрофон на клавиатуре или пиши RU/EN...",
		"dictate.send": "Отправить",
		"dictate.sendEnter": "Отправить + Enter",
		"dictate.switchLang": "Язык ПК",
		// Toasts
		"toast.hudHidden": "Кнопки скрыты • Встряхни iPhone или свайп сверху",
		"toast.hudShown": "Кнопки показаны • Встряхни снова, чтобы скрыть",
		"toast.gpActive": "Геймпад активен • Встряхни iPhone или свайп сверху для меню",
		"toast.gyroRecentered": "Центр гироскопа откалиброван"
	]
}
