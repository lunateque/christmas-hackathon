extends Node

# Rich Incremental Nutcracker Snow-Clearing Loop:
# 3 Snow Layers + Clockwork Windup Spring + Combo Multiplier + 5-Stage Quests + Golden Blizzard + Night 2+ Prestige!
enum ToolId {
	SPOON = 0,
	SHOVEL = 1,
	SCRAPER = 2,
	BLOWER = 3,
	BULLDOZER = 4,
}

const TOOL_ORDER: Array[int] = [
	ToolId.SPOON,
	ToolId.SHOVEL,
	ToolId.SCRAPER,
	ToolId.BLOWER,
	ToolId.BULLDOZER,
]

# tier: 0 = cuts soft powder (Layer 0)
#       1 = cuts packed blue snow (Layer 1, x2.5 nuts!)
#       2 = shatters crystalline ice crust (Layer 2, x5 nuts!)
const TOOL_CONFIG := {
	ToolId.SPOON: {
		"key": "tool_spoon",
		"desc_key": "desc_spoon",
		"icon": "icon_shovel",
		"cost": 0,
		"tier": 0,
		"radius": 0.92,
		"dig_amount": 0.36,
		"cooldown": 0.17,
		"windup_cost": 0.0,
		"power_stat": 4,
		"speed_key": "stat_fast",
		"windup_key": "stat_free",
		"speed_mult": 1.0,
		"ice_drift": 1.65,
		"auto_push": false,
		"melt_trail": false,
	},
	ToolId.SHOVEL: {
		"key": "tool_shovel",
		"desc_key": "desc_shovel",
		"icon": "icon_shovel",
		"cost": 180,
		"tier": 1,
		"radius": 1.55,
		"dig_amount": 0.60,
		"cooldown": 0.20,
		"windup_cost": 2.0,
		"power_stat": 20,
		"speed_key": "stat_med",
		"windup_key": "stat_low",
		"speed_mult": 1.07,
		"ice_drift": 1.70,
		"auto_push": false,
		"melt_trail": false,
	},
	ToolId.SCRAPER: {
		"key": "tool_scraper",
		"desc_key": "desc_scraper",
		"icon": "icon_scraper",
		"cost": 750,
		"tier": 1,
		"radius": 2.25,
		"dig_amount": 0.76,
		"cooldown": 0.14,
		"windup_cost": 3.4,
		"power_stat": 50,
		"speed_key": "stat_fast",
		"windup_key": "stat_med",
		"speed_mult": 1.18,
		"ice_drift": 1.80,
		"auto_push": true,
		"melt_trail": false,
	},
	ToolId.BLOWER: {
		"key": "tool_blower",
		"desc_key": "desc_blower",
		"icon": "icon_blower",
		"cost": 2400,
		"tier": 2,
		"radius": 2.75,
		"dig_amount": 0.96,
		"cooldown": 0.10,
		"windup_cost": 4.6,
		"power_stat": 100,
		"speed_key": "stat_fast",
		"windup_key": "stat_med",
		"speed_mult": 1.28,
		"ice_drift": 1.90,
		"auto_push": true,
		"melt_trail": true,
	},
	ToolId.BULLDOZER: {
		"key": "tool_bulldozer",
		"desc_key": "desc_bulldozer",
		"icon": "icon_bulldozer",
		"cost": 6500,
		"tier": 2,
		"radius": 3.65,
		"dig_amount": 1.42,
		"cooldown": 0.08,
		"windup_cost": 6.0,
		"power_stat": 220,
		"speed_key": "stat_turbo",
		"windup_key": "stat_high",
		"speed_mult": 1.48,
		"ice_drift": 2.05,
		"auto_push": true,
		"melt_trail": true,
	},
}

const UPGRADES := {
	"speed":   {"key": "upg_speed",   "desc_key": "upg_speed_desc",   "base_cost": 80,  "step_mult": 2.1, "max_lvl": 4},
	"radius":  {"key": "upg_radius",  "desc_key": "upg_radius_desc",  "base_cost": 110, "step_mult": 2.2, "max_lvl": 4},
	"value":   {"key": "upg_value",   "desc_key": "upg_value_desc",   "base_cost": 140, "step_mult": 2.2, "max_lvl": 4},
	"spring":  {"key": "upg_spring",  "desc_key": "upg_spring_desc",  "base_cost": 95,  "step_mult": 2.0, "max_lvl": 4},
	"snowman": {"key": "upg_snowman", "desc_key": "upg_snowman_desc", "base_cost": 180, "step_mult": 2.0, "max_lvl": 4},
}

const CANNON_COST := 950

const DRINKS := {
	"cocoa":  {"key": "drk_cocoa",  "desc_key": "drk_cocoa_desc",  "cost": 35, "dur": 45.0},
	"tea":    {"key": "drk_tea",    "desc_key": "drk_tea_desc",    "cost": 50, "dur": 35.0},
	"ginger": {"key": "drk_ginger", "desc_key": "drk_ginger_desc", "cost": 45, "dur": 40.0},
}

const OUTFITS := {
	"scarf":      {"key": "out_scarf",      "desc_key": "out_scarf_desc",      "cost": 0,    "cold_mult": 1.0,  "wind_mult": 1.0,  "icy_shots": false, "color": Color(0.76, 0.16, 0.22)},
	"ushanka":    {"key": "out_ushanka",    "desc_key": "out_ushanka_desc",    "cost": 220,  "cold_mult": 0.56, "wind_mult": 0.85, "icy_shots": false, "color": Color(0.45, 0.30, 0.18)},
	"santa_coat": {"key": "out_santa_coat", "desc_key": "out_santa_coat_desc", "cost": 680,  "cold_mult": 0.32, "wind_mult": 0.58, "icy_shots": false, "color": Color(0.86, 0.14, 0.18)},
	"frost_king": {"key": "out_frost_king", "desc_key": "out_frost_king_desc", "cost": 1700, "cold_mult": 0.14, "wind_mult": 0.0,  "icy_shots": true,  "color": Color(0.32, 0.68, 0.94)},
}

# Authentic funny Kazakh squad voice lines [1..5]!
const KAZAKH_EMOTES: Array[String] = [
	"ЕШКІМ КӨМЕКТЕСПЕЙДІ! МҰЗ БОП ҚАЛДЫМ!",
	"ИТТІҢ БАЛАСЫ, ҚАР ЛАҚТЫРМА!",
	"ҮЙГЕ КІР, БАУЫРЫМ, БОРАН ҰШЫРЫП КЕТЕДІ!",
	"ГРИНЧ ПЕН ТЫШҚАНДАР! ШЫРШАНЫ ҰСТА!",
	"ШАЙ ІШЕЙІКШІ, ҚАТЫП ҚАЛДЫМ...",
]

const DROSSELMEYER_QUOTES: Array[String] = [
	"Ойбай, бетің қызарып кетіпті! Кел, ыстық какао құйып берейін!",
	"Сыртта қарағандылық боран ғой! Сүтті шай іш те, қайта шық!",
	"Иттің баласы Гринч тағы шыршаға қарап жүр... Қар пушкамен қуып жібер!",
	"Ешкім көмектеспейді деме — жылы ушанка киіп, снеговик қойып ал!",
	"Мә, ыстық какао мен пряник ал, бауырым — метельден қорықпа!",
]

const COSMETICS := {
	"amber":   {"key": "cos_amber",   "cost": 0,   "light": Color(1.0, 0.72, 0.34)},
	"emerald": {"key": "cos_emerald", "cost": 160, "light": Color(0.45, 0.96, 0.65)},
	"aurora":  {"key": "cos_aurora",  "cost": 320, "light": Color(0.58, 0.76, 1.0)},
	"ruby":    {"key": "cos_ruby",    "cost": 550, "light": Color(1.0, 0.44, 0.56)},
}

# 5-stage engaging quest chain guiding the player through every mechanic!
const QUESTS: Array[Dictionary] = [
	{"id": "lamps",    "key": "q_lamps",    "target": 4,  "reward": 140},
	{"id": "traps",    "key": "q_traps",    "target": 2,  "reward": 200},
	{"id": "mice",     "key": "q_mice",     "target": 3,  "reward": 320},
	{"id": "king",     "key": "q_king",     "target": 1,  "reward": 650},
	{"id": "clear88",  "key": "q_clear88",  "target": 88, "reward": 1200},
]

const I18N := {
	"ru": {
		"title": "ЛАВКА ДРОССЕЛЬМЕЙЕРА: СНЕЖНАЯ НОЧЬ",
		"subtitle": "Уютная инкрементальная сказка · 3 слоя снега, заводная пружина, фонари, мышата и салют!",
		"play_solo": "Начать прогулку",
		"play_coop": "Вместе в Co-op",
		"nick_label": "Имя:",
		"room_label": "Комната:",
		"nuts": "Орехи",
		"cleared": "Площадь",
		"gifts": "Подарки",
		"lamps": "Фонари",
		"night": "Ночь",
		"windup": "Завод",
		"warmth": "Тепло",
		"shop_title": "Лавка Дроссельмейера",
		"tab_tools": "Инструменты",
		"tab_drinks": "Какао и Шай",
		"tab_outfits": "Одежда",
		"tab_upgrades": "Улучшения",
		"tab_cosmetics": "Фонари",
		"cannon_name": "Заводной Снежкомёт [Q]",
		"cannon_desc": "Стреляет очередью снежков (5/сек) по мышам и Гринчу!",
		"drk_cocoa": "Горячее какао",
		"drk_cocoa_desc": "+100% Тепла + 45с иммунитет к холоду в метель!",
		"drk_tea": "Сүтті шай (Чай с молоком)",
		"drk_tea_desc": "+100% Тепла + 35с бесконечный Завод пружины!",
		"drk_ginger": "Имбирный пряник",
		"drk_ginger_desc": "+100% Тепла + 40с скорость +35%!",
		"out_scarf": "Красный шарф",
		"out_scarf_desc": "Базовый тёплый шарфик Щелкунчика.",
		"out_ushanka": "Тёплая ушанка-тумак",
		"out_ushanka_desc": "-44% обморожения в пургу! Видно на руках и в Co-op.",
		"out_santa_coat": "Шуба Санта-Клауса",
		"out_santa_coat_desc": "-68% холода и меньше сдувает ветром!",
		"out_frost_king": "Мантия Снежного Короля",
		"out_frost_king_desc": "Иммунитет к ветру + все снежки ЛЕДЯНЫЕ (x2 урон)!",
		"drink_btn": "Выпить",
		"frozen_alert": "ЕШКІМ КӨМЕКТЕСПЕЙДІ! ТЫ ЗАМЁРЗ В ЛЁД! Зови друга [1] или жми [R]!",
		"thawed_msg": "Отогрелся! Бегом за горячим какао!",
		"shelter_enter": "В доме тепло! Снаружи буран приглушён — пей какао и грейся!",
		"stat_vol": "Объём за удар",
		"stat_spd": "Скорость",
		"stat_wnd": "Расход завода",
		"stat_layer": "Пробивает слой",
		"layer_0": "Свежий пух",
		"layer_1": "Плотный наст (x2.5)",
		"layer_2": "Ледяная корка (x5!)",
		"stat_free": "Не тратит",
		"stat_low": "Низкий",
		"stat_med": "Средняя",
		"stat_fast": "Высокая",
		"stat_turbo": "Паровая",
		"stat_high": "Высокий",
		"buy": "Купить",
		"equip": "Взять",
		"equipped": "В руках",
		"maxed": "Максимум",
		"back": "Назад [ESC / TAB]",
		"tool_spoon": "Чайная ложка",
		"desc_spoon": "Режет верхний пух, не тратит завод.",
		"tool_shovel": "Лопата",
		"desc_shovel": "Пробивает плотный синий наст (x2.5)!",
		"tool_scraper": "Скрепер",
		"desc_scraper": "Сам сгребает наст и пух на ходу!",
		"tool_blower": "Снегоуборщик",
		"desc_blower": "Крошит ледяную корку (x5) + фонтан снега!",
		"tool_bulldozer": "Паровой бульдозер",
		"desc_bulldozer": "Сносит любые сугробы и лёд целиком!",
		"upg_speed": "Тёплые сапоги",
		"upg_speed_desc": "+16% к скорости шага и дрифту на льду",
		"upg_radius": "Широкий захват",
		"upg_radius_desc": "+18% к радиусу каждого движения",
		"upg_value": "Орехи Кракатук",
		"upg_value_desc": "+35% орехов за каждый сугроб",
		"upg_spring": "Золотая пружина",
		"upg_spring_desc": "+40% запас завода и быстрая зарядка [R]",
		"upg_snowman": "Снеговик-помощник",
		"upg_snowman_desc": "Сам чистит снег, пугает мышат и несёт орехи!",
		"cos_amber": "Янтарный фонарь",
		"cos_emerald": "Изумрудный огонёк",
		"cos_aurora": "Северное сияние",
		"cos_ruby": "Рубиновый вечер",
		"q_lamps": "Откопай и зажги 4 уличных фонаря",
		"q_traps": "Обезвредь 2 капкана под снегом [ПКМ ком / Shift фонарь]",
		"q_gifts": "Найди 3 сияющих подарка под снегом",
		"q_mice": "Сбей 3 мышей-пакостников комом [ПКМ] или техникой",
		"q_king": "Прогони Мышиного Короля (65% площади) — бей комами [ПКМ]!",
		"q_clear55": "Пробей наст и расчисти 55% площади",
		"q_clear88": "Очисти 88% площади для Праздничного Салюта!",
		"q_done": "Площадь сияет! Запусти Ночь %d для x%.1f наград",
		"hint_controls": "WASD ход · ЛКМ чистить · клик ПКМ снежок · зажать ПКМ ком · Q ган · F/Shift лёд · R завод · 1-5 реплики · E/Tab Дом",
		"hint_welcome": "Осторожно: под снегом мышеловки (красный блик — бей комом ПКМ) и 4 погасших фонаря!",
		"hint_hard_layer": "Плотный наст! Купи Лопату в Лавке [Tab] или подтопи [Shift]",
		"hint_ice_layer": "Ледяная корка! Топи фонарём [Shift] или купи Снегоуборщик!",
		"hint_low_windup": "Пружина села! Зажми [R] или подойди к Ёлке / Лавке!",
		"blizzard_start": "МЕТЕЛЬ УСИЛИВАЕТСЯ! Снег заметает площадь · x%.1f ОРЕХОВ!",
		"lamp_lit": "Фонарь зажёгся! Площадь светлее (+45)",
		"lamp_extinguished": "Мышь затушила фонарь! Откопай его снова!",
		"trap_triggered": "ХЛОП! Морозная мышеловка (-22% завода, сброс комбо)!",
		"trap_disarmed": "Капкан обезврежен! +55 орехов",
		"ambush_alert": "Мышиная нора! Из сугроба выскочили мыши!",
		"mouse_stole": "Мышь укусила пружину (-18% завода) и стащила орехи! Догони и сбей комом!",
		"mouse_escaped": "Мышь утащила украденные орехи в нору!",
		"mouse_bonk": "Мышь-пакостник поймана!",
		"king_spawn": "МЫШИНЫЙ КОРОЛЬ ВЫШЕЛ! Уворачивайся [Space] от волн и бей комами [ПКМ]!",
		"king_wave_hit": "Ледяная волна Короля! (-25% завода, перепрыгивай [Space]!)",
		"king_defeated": "МЫШИНЫЙ КОРОЛЬ ПРОГНАН! +650 орехов и Салют!",
		"santa_flyby": "ХО-ХО-ХО! Сани Санты и Рудольф сбросили подарки на площадь!",
		"grinch_spawn": "ГРИНЧ КРАДЁТСЯ К ЁЛКЕ! Закидай его Снежными Комами [ПКМ] (3 попадания)!",
		"grinch_stole": "Гринч утащил ёлочный подарок (-60 орехов)! Останови его!",
		"grinch_redeemed": "Сердце Гринча выросло в 3 раза! Мешок Рождества твой (+260)!",
		"victory_title": "ПРАЗДНИЧНЫЙ САЛЮТ!",
		"victory_sub": "Конфетенбург расчищен! Можно перейти в следующую Ночь — все инструменты сохранятся, а орехов станет больше!",
		"next_night": "Ночь %d (Орехи x%.1f!)",
		"continue_play": "Чистить до 100%",
	},
	"kk": {
		"title": "ДРОССЕЛЬМЕЙЕР ДҮКЕНІ: ҚАРЛЫ ТҮН",
		"subtitle": "Гофман ертегісі · 3 қар қабаты, бұрамалы серіппе, шамдар және отшашу!",
		"play_solo": "Ойынды бастау",
		"play_coop": "Co-op бірге",
		"nick_label": "Аты:",
		"room_label": "Бөлме:",
		"nuts": "Жаңғақ",
		"cleared": "Алаң",
		"gifts": "Сыйлық",
		"lamps": "Шамдар",
		"night": "Түн",
		"windup": "Қуат",
		"shop_title": "Дроссельмейер дүкені",
		"tab_tools": "Құралдар",
		"tab_upgrades": "Жетілдіру",
		"tab_cosmetics": "Шамдар",
		"stat_vol": "Көлем",
		"stat_spd": "Жылдамдық",
		"stat_wnd": "Қуат шығыны",
		"stat_layer": "Қабат",
		"layer_0": "Жұмсақ қар",
		"layer_1": "Тығыз қар (x2.5)",
		"layer_2": "Мұз қабығы (x5!)",
		"stat_free": "Тегін",
		"stat_low": "Төмен",
		"stat_med": "Орташа",
		"stat_fast": "Жоғары",
		"stat_turbo": "Булы",
		"stat_high": "Жоғары",
		"buy": "Сатып алу",
		"equip": "Алу",
		"equipped": "Қолда",
		"maxed": "Максимум",
		"back": "Артқа [ESC / TAB]",
		"tool_spoon": "Шай қасық",
		"desc_spoon": "Жоғарғы жұмсақ қарды тазалайды.",
		"tool_shovel": "Күрек",
		"desc_shovel": "Тығыз көк қарды бұзады (x2.5)!",
		"tool_scraper": "Қырғыш",
		"desc_scraper": "Жүрген сайын қарды өзі итереді!",
		"tool_blower": "Қар тазалағыш",
		"desc_blower": "Мұз қабығын бұзады (x5) + субұрқақ!",
		"tool_bulldozer": "Булы бульдозер",
		"desc_bulldozer": "Барлық күртік пен мұзды тазартады!",
		"upg_speed": "Жылы етік",
		"upg_speed_desc": "Жүру және сырғанау жылдамдығы +16%",
		"upg_radius": "Кең қамту",
		"upg_radius_desc": "Құрал радиусы +18%",
		"upg_value": "Кракатук жаңғағы",
		"upg_value_desc": "Жаңғақ табысы +35%",
		"upg_spring": "Алтын серіппе",
		"upg_spring_desc": "+40% қуат қоры және тез орау [R]",
		"upg_snowman": "Аққала-көмекші",
		"upg_snowman_desc": "Өзі қар тазалап, жаңғақ әкеледі!",
		"cos_amber": "Кәріптас шамы",
		"cos_emerald": "Зүмірет жарығы",
		"cos_aurora": "Солтүстік шұғыла",
		"cos_ruby": "Лағыл кеш",
		"q_lamps": "4 көше шамын қазып жақ",
		"q_gifts": "Қар астынан 3 сыйлық тап",
		"q_mice": "3 тышқанды қар домалағымен [ОБТ] соқ",
		"q_clear55": "Алаңның 55%-ын тазала",
		"q_clear88": "Отшашу үшін 88% тазала!",
		"q_done": "Алаң жарқырады! Түн %d (x%.1f)",
		"hint_controls": "WASD жүру · СБТ қазу · ОБТ домалақ · Shift/F мұз еріту · R қуат · B аққала · Tab Дүкен",
		"hint_welcome": "4 сөнген шамды қазып жақ — алаң жарық болады!",
		"hint_hard_layer": "Тығыз қар! Дүкеннен Күрек ал [Tab] немесе [Shift] еріт",
		"hint_ice_layer": "Мұз қабығы! Шаммен [Shift] еріт немесе Қар тазалағыш ал!",
		"hint_low_windup": "Қуат бітті! [R] басып ұста немесе Шыршаға бар!",
		"blizzard_start": "АЛТЫН БОРАН! 16 СЕК x2 ЖАҢҒАҚ!",
		"lamp_lit": "Шам жанды! (+40)",
		"mouse_bonk": "Тышқан ұсталды! +45 жаңғақ",
		"victory_title": "МЕРЕКЕЛІК ОТШАШУ!",
		"victory_sub": "Келесі Түнге өт — барлық құралдар сақталады!",
		"next_night": "Түн %d (Жаңғақ x%.1f!)",
		"continue_play": "100% дейін тазалау",
	},
	"en": {
		"title": "DROSSELMEYER'S SHOP: SNOWY NIGHT",
		"subtitle": "Cozy Incremental Fairytale · 3 Snow Layers, Windup Spring, Street Lamps, Mice & Fireworks!",
		"play_solo": "Begin Clearing",
		"play_coop": "Join Co-op",
		"nick_label": "Name:",
		"room_label": "Room:",
		"nuts": "Nuts",
		"cleared": "Plaza",
		"gifts": "Gifts",
		"lamps": "Lamps",
		"night": "Night",
		"windup": "Windup",
		"shop_title": "Drosselmeyer's Shop",
		"tab_tools": "Tools",
		"tab_upgrades": "Upgrades",
		"tab_cosmetics": "Lanterns",
		"stat_vol": "Scoop Volume",
		"stat_spd": "Speed",
		"stat_wnd": "Windup Cost",
		"stat_layer": "Breaks Layer",
		"layer_0": "Soft Powder",
		"layer_1": "Packed Drift (x2.5)",
		"layer_2": "Crystal Crust (x5!)",
		"stat_free": "None",
		"stat_low": "Low",
		"stat_med": "Medium",
		"stat_fast": "Fast",
		"stat_turbo": "Steam",
		"stat_high": "High",
		"buy": "Buy",
		"equip": "Equip",
		"equipped": "Equipped",
		"maxed": "Maxed",
		"back": "Back [ESC / TAB]",
		"tool_spoon": "Teaspoon",
		"desc_spoon": "Scoops soft powder, zero windup cost.",
		"tool_shovel": "Snow Shovel",
		"desc_shovel": "Cuts dense blue packed drifts (x2.5)!",
		"tool_scraper": "Wide Scraper",
		"desc_scraper": "Auto-plows powder & packed snow as you walk!",
		"tool_blower": "Clockwork Blower",
		"desc_blower": "Shatters frozen crystal crust (x5) + snow jet!",
		"tool_bulldozer": "Steam Bulldozer",
		"desc_bulldozer": "Clears massive drifts & ice effortlessly!",
		"upg_speed": "Warm Boots",
		"upg_speed_desc": "+16% walk & ice-gliding speed",
		"upg_radius": "Wider Sweep",
		"upg_radius_desc": "+18% clearing radius on all tools",
		"upg_value": "Golden Krakatuk",
		"upg_value_desc": "+35% nuts from every drift",
		"upg_spring": "Golden Mainspring",
		"upg_spring_desc": "+40% windup capacity & faster [R] recharge",
		"upg_snowman": "Helper Snowman",
		"upg_snowman_desc": "Auto-clears snow & gathers nuts for you!",
		"cos_amber": "Amber Lantern",
		"cos_emerald": "Emerald Glow",
		"cos_aurora": "Aurora Borealis",
		"cos_ruby": "Ruby Evening",
		"q_lamps": "Uncover & light 4 buried street lamps",
		"q_gifts": "Find 3 glowing gifts under the snow",
		"q_mice": "Bonk 3 mischievous mice with Snowball [RMB] or plow",
		"q_clear55": "Break packed drifts & clear 55% of plaza",
		"q_clear88": "Clear 88% of plaza for Midnight Fireworks!",
		"q_done": "Plaza shines! Advance to Night %d for x%.1f nuts",
		"hint_controls": "WASD Move · LMB Clear · RMB Snowball (Mice!) · Shift/F Melt Ice · R Windup · B Snowman · Tab Shop",
		"hint_welcome": "Uncover the 4 unlit street lamps — each one illuminates the plaza!",
		"hint_hard_layer": "Packed snow! Buy Shovel in Shop [Tab] or melt with [Shift]",
		"hint_ice_layer": "Crystal crust! Melt with lantern [Shift] or buy Snowblower!",
		"hint_low_windup": "Windup empty! Hold [R] or stand near the Tree / Shop!",
		"blizzard_start": "GOLDEN BLIZZARD! 2x NUTS FOR 16 SECONDS!",
		"lamp_lit": "Street lamp lit! (+40 nuts)",
		"mouse_bonk": "Mouse bonked! +45 nuts",
		"victory_title": "MIDNIGHT FIREWORKS!",
		"victory_sub": "Konfetenburg is sparkling! Advance to the next Night — keep all tools & earn even more nuts!",
		"next_night": "Night %d (Nuts x%.1f!)",
		"continue_play": "Clear to 100%",
	},
}

signal state_changed
signal toast_emitted(text: String, color: Color)
signal nut_popped(amount: int)
signal tool_changed(tool_id: int)
signal cosmetic_changed(cos_id: String, color: Color)
signal snowman_requested
signal blizzard_changed(active: bool, intensity: int)
signal mouse_king_spawned
signal mouse_king_defeated
signal grinch_requested
signal santa_requested
signal player_damaged(intensity: float)
signal player_stunned(knock_dir: Vector3)
signal frozen_changed(frozen: bool)
signal outfit_changed(outfit_id: String, color: Color)
signal cannon_toggled(equipped: bool)
signal shelter_changed(inside: bool)
signal fireworks_triggered
signal victory_reached
signal night_started(night_num: int)
signal locale_changed(loc: String)
signal ps1_toggled(enabled: bool)
signal reset_requested

var locale: String = "ru"
var ps1_enabled: bool = true
var game_phase: String = "title" # "title" | "playing"
var victory_shown: bool = false
var elapsed_time: float = 0.0

var night_number: int = 1
var nuts: int = 0
var total_nuts_earned: int = 0
var _nut_accum: float = 0.0

# Clockwork windup spring + Body Warmth / Freezing + Indoors Shelter + Buffs!
var windup: float = 100.0
var windup_max: float = 100.0
var warmth: float = 100.0
var is_frozen: bool = false
var frozen_solo_timer: float = 0.0
var inside_shelter: bool = false
var near_heat_source: bool = false

var cocoa_timer: float = 0.0  # Cold immunity!
var tea_timer: float = 0.0    # Infinite windup!
var ginger_timer: float = 0.0 # +35% speed!

var current_tool: int = ToolId.SPOON
var owned_tools: Array[int] = [ToolId.SPOON]
var cannon_owned: bool = false
var cannon_equipped: bool = false
var owned_outfits: Array[String] = ["scarf"]
var current_outfit: String = "scarf"
var upgrade_levels: Dictionary = {"speed": 0, "radius": 0, "value": 0, "spring": 0, "snowman": 0}
var owned_cosmetics: Array[String] = ["amber"]
var current_cosmetic: String = "amber"

var cleared_ratio: float = 0.0
var gifts_found: int = 0
var gifts_total: int = 8
var lamps_lit: int = 0
var lamps_total: int = 4
var traps_disarmed: int = 0
var mice_bonked: int = 0
var king_active: bool = false
var king_crowns: int = 7
var king_max_crowns: int = 7
var king_defeated_count: int = 0
var quest_index: int = 0

# Holiday Cameo timers (Santa Sleigh & Grinch!)
var _santa_cd: float = 40.0
var _grinch_cd: float = 55.0

# Progressive Blizzard tied to player clearing milestones (25% / 50% / 75%)!
var blizzard_active: bool = false
var blizzard_intensity: int = 0 # 1 = Cold Gust (25%), 2 = Snow Squall (50%), 3 = Midnight Storm (75%)
var blizzard_timer: float = 0.0
var _blizzard_stage_triggered: int = 0
var _blizzard_repeat_cd: float = 55.0

# Combo multiplier (x1.0 -> x3.0 while actively clearing!)
var combo_count: int = 0
var combo_timer: float = 0.0


func _process(delta: float) -> void:
	if game_phase != "playing":
		return
	elapsed_time += delta

	if combo_timer > 0.0:
		combo_timer = maxf(0.0, combo_timer - delta)
		if combo_timer <= 0.0:
			combo_count = 0
			state_changed.emit()

	# Active drink buffs countdown
	if cocoa_timer > 0.0: cocoa_timer = maxf(0.0, cocoa_timer - delta)
	if tea_timer > 0.0: tea_timer = maxf(0.0, tea_timer - delta)
	if ginger_timer > 0.0: ginger_timer = maxf(0.0, ginger_timer - delta)

	# Passive spring recovery (super fast inside warm Drosselmeyer Shop or with Milk Tea!)
	if tea_timer > 0.0:
		windup = windup_max
	elif inside_shelter:
		windup = minf(windup_max, windup + delta * 38.0)
	elif windup < windup_max:
		windup = minf(windup_max, windup + delta * 3.5)

	# Body Warmth & Hypothermia Freeze Loop!
	if inside_shelter:
		warmth = minf(100.0, warmth + delta * 32.0)
		if is_frozen:
			thaw_self()
	elif is_frozen:
		# In Solo auto-thaw after 4.5s (at cost of 15% nuts); in Co-op wait for teammate (or slow 9s failsafe!)
		var is_multi := Net.is_coop and Net.get_player_count() > 1
		frozen_solo_timer += delta
		var limit := 10.0 if is_multi else 4.5
		if frozen_solo_timer >= limit:
			var penalty := mini(nuts, int(round(float(nuts) * 0.15)))
			nuts = maxi(0, nuts - penalty)
			thaw_self()
	else:
		if blizzard_active and cocoa_timer <= 0.0:
			var chill := (7.8 + float(blizzard_intensity) * 2.8) * get_cold_mult()
			warmth = maxf(0.0, warmth - chill * delta)
			if warmth <= 0.0:
				_become_frozen()
		else:
			var regen := 11.0 if near_heat_source else 3.8
			warmth = minf(100.0, warmth + regen * delta)

	# Holiday Cameos: Santa Sleigh Flyby & Sneaky Grinch!
	_santa_cd -= delta
	if _santa_cd <= 0.0:
		_santa_cd = 62.0
		trigger_santa_now()

	_grinch_cd -= delta
	if _grinch_cd <= 0.0 and cleared_ratio >= 0.12:
		_grinch_cd = 72.0
		trigger_grinch_now()

	# Progressive Blizzard cycle (triggered by work milestones + periodic later!)
	if blizzard_active:
		blizzard_timer -= delta
		if blizzard_timer <= 0.0:
			blizzard_active = false
			blizzard_intensity = 0
			_blizzard_repeat_cd = 48.0
			blizzard_changed.emit(false, 0)
			state_changed.emit()
	else:
		var pct := int(round(cleared_ratio * 100.0))
		if _blizzard_stage_triggered < 1 and pct >= 25:
			_trigger_blizzard(1, 14.0)
			_blizzard_stage_triggered = 1
		elif _blizzard_stage_triggered < 2 and pct >= 50:
			_trigger_blizzard(2, 18.0)
			_blizzard_stage_triggered = 2
		elif _blizzard_stage_triggered < 3 and pct >= 75:
			_trigger_blizzard(3, 20.0)
			_blizzard_stage_triggered = 3
		elif _blizzard_stage_triggered >= 1:
			_blizzard_repeat_cd -= delta
			if _blizzard_repeat_cd <= 0.0:
				_trigger_blizzard(maxi(1, _blizzard_stage_triggered), 16.0)
				_blizzard_repeat_cd = 50.0


func trigger_blizzard_now() -> void:
	var lvl := clampi(blizzard_intensity + 1, 1, 3) if blizzard_active else maxi(1, _blizzard_stage_triggered + 1)
	_trigger_blizzard(clampi(lvl, 1, 3), 16.0)


func trigger_santa_now() -> void:
	if game_phase != "playing": return
	emit_toast(tr_key("santa_flyby"), Color(1.0, 0.88, 0.42))
	santa_requested.emit()


func trigger_grinch_now() -> void:
	if game_phase != "playing": return
	emit_toast(tr_key("grinch_spawn"), Color(0.48, 0.96, 0.46))
	grinch_requested.emit()


func _trigger_blizzard(level: int, duration: float) -> void:
	blizzard_active = true
	blizzard_intensity = level
	blizzard_timer = duration
	var mult := get_blizzard_mult()
	emit_toast(tr_key("blizzard_start") % mult, Color(1.0, 0.88, 0.36))
	blizzard_changed.emit(true, level)
	state_changed.emit()


func get_blizzard_mult() -> float:
	if not blizzard_active:
		return 1.0
	return 1.4 + float(blizzard_intensity) * 0.4


func tr_key(key: String) -> String:
	var dict: Dictionary = I18N.get(locale, I18N["ru"])
	return str(dict.get(key, I18N["ru"].get(key, key)))


func cycle_locale() -> void:
	var order := ["ru", "kk", "en"]
	var idx := order.find(locale)
	locale = order[(idx + 1) % order.size()]
	locale_changed.emit(locale)
	state_changed.emit()


func set_ps1(enabled: bool) -> void:
	ps1_enabled = enabled
	ps1_toggled.emit(enabled)


func reset_run() -> void:
	elapsed_time = 0.0
	night_number = 1
	nuts = 0
	total_nuts_earned = 0
	_nut_accum = 0.0
	current_tool = ToolId.SPOON
	owned_tools = [ToolId.SPOON]
	cannon_owned = false
	cannon_equipped = false
	owned_outfits = ["scarf"]
	current_outfit = "scarf"
	upgrade_levels = {"speed": 0, "radius": 0, "value": 0, "spring": 0, "snowman": 0}
	windup_max = 100.0
	windup = 100.0
	warmth = 100.0
	is_frozen = false
	frozen_solo_timer = 0.0
	inside_shelter = false
	cocoa_timer = 0.0
	tea_timer = 0.0
	ginger_timer = 0.0
	cleared_ratio = 0.0
	gifts_found = 0
	lamps_lit = 0
	traps_disarmed = 0
	mice_bonked = 0
	king_active = false
	king_crowns = 7
	king_max_crowns = 7
	king_defeated_count = 0
	quest_index = 0
	_santa_cd = 38.0
	_grinch_cd = 52.0
	victory_shown = false
	blizzard_active = false
	blizzard_intensity = 0
	blizzard_timer = 0.0
	_blizzard_stage_triggered = 0
	_blizzard_repeat_cd = 55.0
	combo_count = 0
	combo_timer = 0.0
	game_phase = "playing"
	tool_changed.emit(current_tool)
	outfit_changed.emit(current_outfit, get_outfit_color())
	cannon_toggled.emit(false)
	shelter_changed.emit(false)
	state_changed.emit()
	reset_requested.emit()


func start_next_night() -> void:
	# Prestige loop: KEEP all purchased tools, upgrades & cosmetics; deepen snow & multiply rewards!
	night_number += 1
	cleared_ratio = 0.0
	gifts_found = 0
	lamps_lit = 0
	traps_disarmed = 0
	mice_bonked = 0
	king_active = false
	king_crowns = 7 + mini(3, night_number - 1)
	king_max_crowns = king_crowns
	king_defeated_count = 0
	quest_index = 0
	_santa_cd = 34.0
	_grinch_cd = 45.0
	victory_shown = false
	blizzard_active = false
	blizzard_intensity = 0
	_blizzard_stage_triggered = 0
	_blizzard_repeat_cd = 45.0
	windup = windup_max
	game_phase = "playing"
	night_started.emit(night_number)
	state_changed.emit()


func get_night_mult() -> float:
	return 1.0 + float(night_number - 1) * 0.8


func get_tool_cfg(tool_id: int = -1) -> Dictionary:
	var id := current_tool if tool_id < 0 else tool_id
	return TOOL_CONFIG.get(id, TOOL_CONFIG[ToolId.SPOON])


func get_radius_mult() -> float:
	return 1.0 + 0.18 * float(upgrade_levels.get("radius", 0))


func get_speed_mult() -> float:
	var g := 1.35 if ginger_timer > 0.0 else 1.0
	return (1.0 + 0.16 * float(upgrade_levels.get("speed", 0))) * g


func get_cold_mult() -> float:
	var sp: Dictionary = OUTFITS.get(current_outfit, OUTFITS["scarf"])
	return float(sp.get("cold_mult", 1.0))


func get_wind_mult() -> float:
	var sp: Dictionary = OUTFITS.get(current_outfit, OUTFITS["scarf"])
	return float(sp.get("wind_mult", 1.0))


func has_icy_outfit() -> bool:
	var sp: Dictionary = OUTFITS.get(current_outfit, OUTFITS["scarf"])
	return bool(sp.get("icy_shots", false))


func get_outfit_color() -> Color:
	var sp: Dictionary = OUTFITS.get(current_outfit, OUTFITS["scarf"])
	return sp.get("color", Color(0.76, 0.16, 0.22))


func _become_frozen() -> void:
	if is_frozen: return
	is_frozen = true
	frozen_solo_timer = 0.0
	combo_count = 0
	emit_toast(tr_key("frozen_alert"), Color(0.55, 0.90, 1.0))
	frozen_changed.emit(true)
	state_changed.emit()


func thaw_self(by_name: String = "") -> void:
	if not is_frozen: return
	is_frozen = false
	frozen_solo_timer = 0.0
	warmth = maxf(warmth, 65.0)
	var msg := ("%s отогрел тебя!" % by_name) if by_name != "" else tr_key("thawed_msg")
	emit_toast(msg, Color(1.0, 0.86, 0.42))
	frozen_changed.emit(false)
	state_changed.emit()


func set_shelter(inside: bool) -> void:
	if inside_shelter == inside: return
	inside_shelter = inside
	shelter_changed.emit(inside)
	state_changed.emit()


func buy_drink(drink_id: String) -> bool:
	if not DRINKS.has(drink_id): return false
	var sp: Dictionary = DRINKS[drink_id]
	var cost := int(sp["cost"])
	if nuts < cost:
		emit_toast("%s: %d" % [tr_key("nuts"), cost], Color(1.0, 0.56, 0.48))
		return false
	nuts -= cost
	warmth = 100.0
	if is_frozen: thaw_self()
	var dur := float(sp["dur"])
	if drink_id == "cocoa": cocoa_timer = dur
	elif drink_id == "tea": tea_timer = dur; windup = windup_max
	elif drink_id == "ginger": ginger_timer = dur
	emit_toast("%s!" % tr_key(str(sp["key"])), Color(1.0, 0.86, 0.44))
	state_changed.emit()
	return true


func buy_or_equip_outfit(oid: String) -> bool:
	if not OUTFITS.has(oid): return false
	if oid in owned_outfits:
		current_outfit = oid
		outfit_changed.emit(oid, get_outfit_color())
		state_changed.emit()
		return true
	var cost := int(OUTFITS[oid]["cost"])
	if nuts < cost:
		emit_toast("%s: %d" % [tr_key("nuts"), cost], Color(1.0, 0.56, 0.48))
		return false
	nuts -= cost
	owned_outfits.append(oid)
	current_outfit = oid
	outfit_changed.emit(oid, get_outfit_color())
	emit_toast("%s!" % tr_key(str(OUTFITS[oid]["key"])), Color(1.0, 0.86, 0.44))
	state_changed.emit()
	return true


func buy_or_toggle_cannon() -> bool:
	if cannon_owned:
		cannon_equipped = not cannon_equipped
		cannon_toggled.emit(cannon_equipped)
		state_changed.emit()
		return true
	if nuts < CANNON_COST:
		emit_toast("%s: %d" % [tr_key("nuts"), CANNON_COST], Color(1.0, 0.56, 0.48))
		return false
	nuts -= CANNON_COST
	cannon_owned = true
	cannon_equipped = true
	emit_toast(tr_key("cannon_name") + "!", Color(1.0, 0.86, 0.44))
	cannon_toggled.emit(true)
	state_changed.emit()
	return true


func get_value_mult() -> float:
	return (1.0 + 0.35 * float(upgrade_levels.get("value", 0))) * get_night_mult()


func get_combo_mult() -> float:
	return 1.0 + minf(2.0, float(combo_count) * 0.08)


func get_windup_recharge_rate() -> float:
	return 48.0 + float(upgrade_levels.get("spring", 0)) * 18.0


func get_upgrade_cost(upg_id: String) -> int:
	var spec: Dictionary = UPGRADES.get(upg_id, {})
	if spec.is_empty():
		return 9999
	var lvl: int = int(upgrade_levels.get(upg_id, 0))
	return int(round(float(spec["base_cost"]) * pow(float(spec["step_mult"]), float(lvl))))


func get_cosmetic_color() -> Color:
	var spec: Dictionary = COSMETICS.get(current_cosmetic, COSMETICS["amber"])
	return spec["light"]


func consume_windup(cost: float) -> bool:
	if cost <= 0.0 or tea_timer > 0.0:
		return true
	if windup < cost:
		return false
	windup = maxf(0.0, windup - cost)
	return true


func recharge_windup(amount: float) -> void:
	var prev := windup
	windup = minf(windup_max, windup + amount)
	if absf(windup - prev) > 0.2:
		state_changed.emit()


func add_snow_reward(weighted_volume: float) -> int:
	if weighted_volume <= 0.0001:
		return 0
	combo_count = mini(25, combo_count + 1)
	combo_timer = 2.0
	# Properly scaled by cell area so progression feels genuinely rewarding over 5-7 min (not 30s!)
	var mult := get_value_mult() * get_combo_mult() * get_blizzard_mult()
	_nut_accum += weighted_volume * 0.26 * mult
	var whole := int(floor(_nut_accum))
	if whole > 0:
		_nut_accum -= float(whole)
		add_nuts(whole, "", true)
	else:
		state_changed.emit()
	return whole


func add_nuts(amount: int, reason: String = "", pop: bool = false) -> void:
	if amount <= 0:
		return
	nuts += amount
	total_nuts_earned += amount
	if pop:
		nut_popped.emit(amount)
	if reason != "":
		emit_toast(reason, Color(1.0, 0.85, 0.42))
	state_changed.emit()


func record_lamp_lit() -> void:
	lamps_lit = mini(lamps_total, lamps_lit + 1)
	add_nuts(int(round(45.0 * get_night_mult())), tr_key("lamp_lit"), true)
	_check_quests()


func record_lamp_extinguished() -> void:
	lamps_lit = maxi(0, lamps_lit - 1)
	emit_toast(tr_key("lamp_extinguished"), Color(1.0, 0.52, 0.44))
	state_changed.emit()


func record_trap_disarmed() -> void:
	traps_disarmed += 1
	var rew := int(round(55.0 * get_night_mult()))
	add_nuts(rew, tr_key("trap_disarmed"), true)
	_check_quests()


func apply_trap_hit(knock_dir: Vector3) -> void:
	windup = maxf(0.0, windup - windup_max * 0.22)
	combo_count = 0
	combo_timer = 0.0
	emit_toast(tr_key("trap_triggered"), Color(1.0, 0.44, 0.44))
	player_damaged.emit(1.0)
	player_stunned.emit(knock_dir)
	state_changed.emit()


func apply_king_wave_hit(knock_dir: Vector3) -> void:
	windup = maxf(0.0, windup - windup_max * 0.26)
	combo_count = 0
	combo_timer = 0.0
	emit_toast(tr_key("king_wave_hit"), Color(1.0, 0.36, 0.42))
	player_damaged.emit(1.0)
	player_stunned.emit(knock_dir * 1.25)
	state_changed.emit()


func apply_mouse_steal() -> int:
	var stolen := mini(nuts, int(round(24.0 * get_night_mult())))
	nuts = maxi(0, nuts - stolen)
	windup = maxf(0.0, windup - windup_max * 0.18)
	combo_count = 0
	emit_toast(tr_key("mouse_stole"), Color(1.0, 0.55, 0.40))
	player_damaged.emit(0.75)
	state_changed.emit()
	return stolen


func record_gift_found(base_nuts: int, label: String) -> void:
	gifts_found += 1
	var total := int(round(float(base_nuts) * get_night_mult() * get_blizzard_mult()))
	add_nuts(total, "%s (+%d)" % [label, total], true)
	_check_quests()


func record_mouse_bonked(stolen_bonus: int = 0) -> void:
	mice_bonked += 1
	var total := int(round(50.0 * get_night_mult() * get_blizzard_mult())) + stolen_bonus
	add_nuts(total, "%s +%d" % [tr_key("mouse_bonk"), total], true)
	_check_quests()


func spawn_mouse_king_now() -> void:
	if king_active or king_defeated_count > 0 or game_phase != "playing":
		return
	king_active = true
	king_max_crowns = 7 + mini(3, night_number - 1)
	king_crowns = king_max_crowns
	emit_toast(tr_key("king_spawn"), Color(1.0, 0.82, 0.34))
	mouse_king_spawned.emit()
	state_changed.emit()


func hit_mouse_king(damage_crowns: int = 1) -> bool:
	if not king_active:
		return false
	king_crowns = maxi(0, king_crowns - damage_crowns)
	var c_rew := int(round(85.0 * float(damage_crowns) * get_night_mult()))
	add_nuts(c_rew, "Корона сбита! +%d" % c_rew, true)
	if king_crowns <= 0:
		king_active = false
		king_defeated_count += 1
		add_nuts(int(round(650.0 * get_night_mult())), tr_key("king_defeated"), true)
		fireworks_triggered.emit()
		mouse_king_defeated.emit()
		_check_quests()
		return true
	state_changed.emit()
	return false


func get_quest_text() -> String:
	if quest_index >= QUESTS.size():
		return tr_key("q_done") % [night_number + 1, 1.0 + float(night_number) * 0.8]
	var q: Dictionary = QUESTS[quest_index]
	var cur := _get_quest_progress(str(q["id"]))
	var tgt := int(q["target"])
	var rew := int(round(float(q["reward"]) * get_night_mult()))
	return "%s (%d/%d)  ·  +%d" % [tr_key(str(q["key"])), mini(cur, tgt), tgt, rew]


func _get_quest_progress(qid: String) -> int:
	match qid:
		"lamps": return lamps_lit
		"traps": return traps_disarmed
		"gifts": return gifts_found
		"mice": return mice_bonked
		"king": return king_defeated_count
		"clear55": return int(round(cleared_ratio * 100.0))
		"clear88": return int(round(cleared_ratio * 100.0))
	return 0


func _check_quests() -> void:
	while quest_index < QUESTS.size():
		var q: Dictionary = QUESTS[quest_index]
		if _get_quest_progress(str(q["id"])) >= int(q["target"]):
			var rew := int(round(float(q["reward"]) * get_night_mult()))
			quest_index += 1
			add_nuts(rew, "Цель выполнена! +%d" % rew, true)
			fireworks_triggered.emit()
		else:
			break


func buy_or_equip_tool(tool_id: int) -> bool:
	if tool_id in owned_tools:
		current_tool = tool_id
		tool_changed.emit(tool_id)
		state_changed.emit()
		return true
	var cfg := get_tool_cfg(tool_id)
	var cost := int(cfg["cost"])
	if nuts < cost:
		emit_toast("%s: %d" % [tr_key("nuts"), cost], Color(1.0, 0.56, 0.48))
		return false
	nuts -= cost
	owned_tools.append(tool_id)
	current_tool = tool_id
	windup = windup_max
	emit_toast("%s!" % tr_key(str(cfg["key"])), Color(1.0, 0.86, 0.44))
	tool_changed.emit(tool_id)
	state_changed.emit()
	return true


func buy_upgrade(upg_id: String) -> bool:
	var spec: Dictionary = UPGRADES.get(upg_id, {})
	if spec.is_empty():
		return false
	var lvl: int = int(upgrade_levels.get(upg_id, 0))
	if lvl >= int(spec["max_lvl"]):
		return false
	var cost := get_upgrade_cost(upg_id)
	if nuts < cost:
		emit_toast("%s: %d" % [tr_key("nuts"), cost], Color(1.0, 0.56, 0.48))
		return false
	nuts -= cost
	upgrade_levels[upg_id] = lvl + 1
	if upg_id == "spring":
		windup_max = 100.0 * (1.0 + 0.40 * float(lvl + 1))
		windup = windup_max
	elif upg_id == "snowman":
		snowman_requested.emit()
	emit_toast("%s (ур. %d)!" % [tr_key(str(spec["key"])), lvl + 1], Color(0.64, 0.94, 0.78))
	state_changed.emit()
	return true


func buy_or_equip_cosmetic(cos_id: String) -> bool:
	if not COSMETICS.has(cos_id):
		return false
	if cos_id in owned_cosmetics:
		current_cosmetic = cos_id
		cosmetic_changed.emit(cos_id, get_cosmetic_color())
		state_changed.emit()
		return true
	var cost := int(COSMETICS[cos_id]["cost"])
	if nuts < cost:
		emit_toast("%s: %d" % [tr_key("nuts"), cost], Color(1.0, 0.56, 0.48))
		return false
	nuts -= cost
	owned_cosmetics.append(cos_id)
	current_cosmetic = cos_id
	cosmetic_changed.emit(cos_id, get_cosmetic_color())
	emit_toast(tr_key(str(COSMETICS[cos_id]["key"])), get_cosmetic_color())
	state_changed.emit()
	return true


func check_progress_milestones() -> void:
	if cleared_ratio >= 0.65 and not king_active and king_defeated_count == 0:
		spawn_mouse_king_now()
	_check_quests()
	if victory_shown or game_phase != "playing":
		return
	if cleared_ratio >= 0.88 and not king_active:
		victory_shown = true
		fireworks_triggered.emit()
		victory_reached.emit()
		state_changed.emit()


func emit_toast(text: String, color: Color = Color.WHITE) -> void:
	toast_emitted.emit(text, color)
