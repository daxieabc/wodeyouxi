extends RefCounted
## Evolution names and combat vocabulary are presentation only. Keep branch
## indices and combat numbers in evolutions.gd independent of the locale.
const INDEX := {"zh_CN": 0, "en": 1, "zh_TW": 2, "ru": 3, "es": 4, "pt_BR": 5, "de": 6}
const NAMES := {
	"orange_cat": [
		["烈焰灵猫", "Embercat", "烈焰靈貓", "Огнекот", "Gato de fuego", "Gato das Chamas", "Flammenkatze"],
		["迅雷灵猫", "Thunderpaw", "迅雷靈貓", "Громолап", "Gato del trueno", "Gato do Trovão", "Donnerpfote"],
	],
	"calico_cat": [
		["绯花焰猫", "Flamebloom", "緋花焰貓", "Огнецвет", "Flor de fuego", "Flor de Fogo", "Feuerblüte"],
		["月步花猫", "Moonstep", "月步花貓", "Лунолапка", "Paso lunar", "Passo Lunar", "Mondpfote"],
	],
	"ragdoll": [
		["梦纱布偶", "Dreamweaver", "夢紗布偶", "Ловец снов", "Tejesueños", "Tece-Sonhos", "Traumweber"],
		["晴光布偶", "Sunbeam", "晴光布偶", "Лучик", "Rayo de sol", "Raio de Sol", "Sonnenstrahl"],
	],
	"lion": [
		["耀日狮王", "Solar Lion", "耀日獅王", "Лев солнца", "León solar", "Leão Solar", "Sonnenlöwe"],
		["钢鬃狮王", "Steelmane", "鋼鬃獅王", "Стальная грива", "Melena de acero", "Juba de Aço", "Stahlmähne"],
	],
	"snow_leopard": [
		["霜爪雪豹", "Frostclaw", "霜爪雪豹", "Коготь стужи", "Garra de hielo", "Garra de Gelo", "Frostklaue"],
		["夜袭雪豹", "Nightstalker", "夜襲雪豹", "Ночной охотник", "Acechador", "Caçador Noturno", "Nachtjäger"],
	],
	"tiger": [
		["雷霆虎王", "Storm Tiger", "雷霆虎王", "Грозовой тигр", "Tigre del trueno", "Tigre do Trovão", "Gewittertiger"],
		["赤炎虎王", "Blaze Tiger", "赤炎虎王", "Огненный тигр", "Tigre en llamas", "Tigre de Fogo", "Flammentiger"],
	],
	"black_cat": [
		["鬼步灵猫", "Ghoststep", "鬼步靈貓", "Шаг призрака", "Paso espectral", "Passo Fantasma", "Geisterpfote"],
		["苍风灵猫", "Gale Cat", "蒼風靈貓", "Кот ветров", "Gato del viento", "Gato dos Ventos", "Windkatze"],
	],
	"beagle": [
		["钢牙猎犬", "Steelfang", "鋼牙獵犬", "Стальной клык", "Colmillo de acero", "Presa de Aço", "Stahlzahn"],
		["追风猎犬", "Windchaser", "追風獵犬", "Ловец ветра", "Cazavientos", "Caça-Ventos", "Windjäger"],
	],
	"shiba": [
		["赤心柴犬", "Fireheart", "赤心柴犬", "Пылкое сердце", "Corazón de fuego", "Coração de Fogo", "Feuerherz"],
		["晨露柴犬", "Dew Shiba", "晨露柴犬", "Сиба росы", "Shiba del rocío", "Shiba do Orvalho", "Morgentau"],
	],
	"corgi": [
		["曙光守卫", "Dawn Guard", "曙光守衛", "Страж зари", "Guardián del alba", "Guarda da Aurora", "Lichtwächter"],
		["赤焰猎犬", "Ember Hound", "赤焰獵犬", "Огненная гончая", "Sabueso ígneo", "Cão de Fogo", "Feuerhund"],
	],
	"fennec": [
		["月耳灵狐", "Moon Fennec", "月耳靈狐", "Лунный фенек", "Fénec lunar", "Feneco Lunar", "Mondfennek"],
		["砂岚灵狐", "Sandstorm Fox", "砂嵐靈狐", "Лис песков", "Zorro de arena", "Raposa da Areia", "Sandsturmfuchs"],
	],
	"wolf": [
		["霜原狼王", "Frost Wolf", "霜原狼王", "Волк стужи", "Lobo glacial", "Lobo Glacial", "Frostwolf"],
		["月影狼王", "Moon Wolf", "月影狼王", "Лунный волк", "Lobo lunar", "Lobo Lunar", "Mondwolf"],
	],
	"arctic_fox": [
		["冰川灵狐", "Glacier Fox", "冰川靈狐", "Ледяной лис", "Zorro glacial", "Raposa Glacial", "Gletscherfuchs"],
		["星火灵狐", "Spark Fox", "星火靈狐", "Искристый лис", "Zorro de chispas", "Raposa de Faísca", "Funkenfuchs"],
	],
	"husky": [
		["疾风雪犬", "Gale Husky", "疾風雪犬", "Хаски ветра", "Husky del viento", "Husky dos Ventos", "Sturmhusky"],
		["冰牙雪犬", "Icefang", "冰牙雪犬", "Ледяной клык", "Colmillo de hielo", "Presa de Gelo", "Eiszahn"],
	],
	"duck": [
		["冰晶灵鸭", "Crystal Duck", "冰晶靈鴨", "Ледяной утёнок", "Pato de hielo", "Pato de Gelo", "Kristallente"],
		["碧波灵鸭", "Ripple Duck", "碧波靈鴨", "Утёнок волны", "Pato de las olas", "Pato das Ondas", "Wellenente"],
	],
	"penguin": [
		["极夜企鹅", "Polar Night", "極夜企鵝", "Полярная ночь", "Noche polar", "Noite Polar", "Polarnacht"],
		["破冰企鹅", "Icebreaker", "破冰企鵝", "Ледокол", "Rompehielos", "Quebra-Gelo", "Eisbrecher"],
	],
	"crow": [
		["疫羽夜鸦", "Plague Wing", "疫羽夜鴉", "Чумное крыло", "Ala de peste", "Asa da Peste", "Pestflügel"],
		["摄魂夜鸦", "Soul Raven", "攝魂夜鴉", "Ворон душ", "Cuervo de almas", "Corvo das Almas", "Seelenrabe"],
	],
	"rooster": [
		["晨曦金鸡", "Dawn Caller", "晨曦金雞", "Певец зари", "Canto del alba", "Canto da Aurora", "Morgenrufer"],
		["焚羽赤鸡", "Blazing Crest", "焚羽赤雞", "Огненный гребень", "Cresta ígnea", "Crista de Fogo", "Feuerkamm"],
	],
	"owl": [
		["望月鸮", "Moonwatch Owl", "望月鴞", "Лунный филин", "Búho lunar", "Coruja Lunar", "Mondeule"],
		["金瞳鸮", "Goldeneye", "金瞳鴞", "Златоглаз", "Ojo de oro", "Olho de Ouro", "Goldauge"],
	],
	"parrot": [
		["回音灵鹦", "Echo Parrot", "回音靈鸚", "Попугай эха", "Loro del eco", "Papagaio do Eco", "Echopapagei"],
		["雷羽灵鹦", "Thunderwing", "雷羽靈鸚", "Громокрыл", "Ala del trueno", "Asa do Trovão", "Donnerflügel"],
	],
	"ostrich": [
		["裂岩鸵鸟", "Rocksplitter", "裂岩鴕鳥", "Камнелом", "Romperrocas", "Quebra-Rocha", "Felsbrecher"],
		["疾电鸵鸟", "Bolt Runner", "疾電鴕鳥", "Быстрая молния", "Pie de rayo", "Pé de Raio", "Blitzläufer"],
	],
	"red_crowned_crane": [
		["霞光仙鹤", "Sunlit Crane", "霞光仙鶴", "Журавль зари", "Grulla del alba", "Grou da Aurora", "Sonnenkranich"],
		["长青仙鹤", "Evergreen Crane", "長青仙鶴", "Журавль весны", "Grulla del bosque", "Grou da Floresta", "Waldkranich"],
	],
	"black_bear": [
		["山岳巨熊", "Mountain Bear", "山嶽巨熊", "Горный медведь", "Oso de montaña", "Urso da Serra", "Bergbär"],
		["狂怒巨熊", "Raging Bear", "狂怒巨熊", "Яростный медведь", "Oso furioso", "Urso Furioso", "Wutbär"],
	],
	"panda": [
		["翠竹灵熊", "Bamboo Panda", "翠竹靈熊", "Панда бамбука", "Panda de bambú", "Panda de Bambu", "Bambuspanda"],
		["玄铁灵熊", "Iron Panda", "玄鐵靈熊", "Железная панда", "Panda de hierro", "Panda de Ferro", "Eisenpanda"],
	],
	"brown_bear": [
		["林地棕熊", "Woodland Bear", "林地棕熊", "Лесной медведь", "Oso del bosque", "Urso da Mata", "Waldbär"],
		["山脊棕熊", "Ridge Bear", "山脊棕熊", "Медведь скал", "Oso de las cimas", "Urso dos Picos", "Gipfelbär"],
	],
	"polar_bear": [
		["极光冰熊", "Aurora Bear", "極光冰熊", "Медведь сияния", "Oso de la aurora", "Urso da Aurora", "Polarlichtbär"],
		["银铠冰熊", "Silverhide", "銀鎧冰熊", "Сереброшкур", "Piel de plata", "Pele de Prata", "Silberpelz"],
	],
	"mouse": [
		["剧毒鼠", "Venom Mouse", "劇毒鼠", "Ядовитая мышь", "Ratón venenoso", "Rato Venenoso", "Giftmaus"],
		["暗影鼠", "Shadow Mouse", "暗影鼠", "Мышь теней", "Ratón sombrío", "Rato das Sombras", "Schattenmaus"],
	],
	"squirrel": [
		["风铃松鼠", "Wind Chime", "風鈴松鼠", "Музыка ветра", "Campana al viento", "Sino dos Ventos", "Windspiel"],
		["钢果松鼠", "Steelnut", "鋼果松鼠", "Стальной орех", "Nuez de acero", "Noz de Aço", "Stahlnuss"],
	],
	"chinchilla": [
		["沙丘龙猫", "Dune Chinchilla", "沙丘龍貓", "Шиншилла дюн", "Chinchilla dunar", "Chinchila da Duna", "Dünenchinchilla"],
		["夜露龙猫", "Night Dew", "夜露龍貓", "Ночная роса", "Rocío nocturno", "Orvalho Noturno", "Nachttau"],
	],
	"capybara": [
		["温泉水豚", "Hot Spring", "溫泉水豚", "Тёплый ключ", "Aguas termales", "Águas Termais", "Thermalquelle"],
		["莲叶水豚", "Lotus Leaf", "蓮葉水豚", "Лист лотоса", "Hoja de loto", "Folha de Lótus", "Lotusblatt"],
	],
	"beaver": [
		["铁坝河狸", "Iron Dam", "鐵壩河狸", "Железная дамба", "Dique de hierro", "Dique de Ferro", "Eisendamm"],
		["清泉河狸", "Clearwater", "清泉河狸", "Чистый родник", "Aguas claras", "Águas Claras", "Quellwasser"],
	],
	"rabbit": [
		["森灵玉兔", "Forest Rabbit", "森靈玉兔", "Лесной кролик", "Conejo del bosque", "Coelho da Mata", "Waldkaninchen"],
		["月辉玉兔", "Moon Rabbit", "月輝玉兔", "Лунный кролик", "Conejo lunar", "Coelho Lunar", "Mondkaninchen"],
	],
	"lop_rabbit": [
		["山茶垂耳", "Camellia Lop", "山茶垂耳", "Камелия", "Orejas de camelia", "Coelho Camélia", "Kamelienhase"],
		["银铃垂耳", "Silverbell", "銀鈴垂耳", "Серебряный звон", "Cascabel de plata", "Sino de Prata", "Silberglocke"],
	],
	"goat": [
		["岩角山羊", "Stonehorn", "岩角山羊", "Каменный рог", "Cuerno de roca", "Chifre de Pedra", "Steinhorn"],
		["荆棘山羊", "Briar Goat", "荊棘山羊", "Терновый козёл", "Cabra de espinas", "Cabra de Espinhos", "Dornenziege"],
	],
	"zebra": [
		["迅风斑马", "Windrunner", "迅風斑馬", "Ветробег", "Correveloz", "Corre-Vento", "Windläufer"],
		["雷纹斑马", "Stormstripe", "雷紋斑馬", "Грозополос", "Raya de trueno", "Listra do Trovão", "Blitzstreif"],
	],
	"pig": [
		["金库福猪", "Golden Bank", "金庫福豬", "Золотой запас", "Hucha de oro", "Cofre de Ouro", "Goldschwein"],
		["丰收福猪", "Harvest Hog", "豐收福豬", "Хрюшка урожая", "Cerdito de otoño", "Porco da Colheita", "Ernteferkel"],
	],
	"deer": [
		["新芽灵鹿", "Spring Deer", "新芽靈鹿", "Весенний олень", "Ciervo de brotes", "Cervo dos Brotos", "Frühlingshirsch"],
		["月华灵鹿", "Moonlit Deer", "月華靈鹿", "Лунный олень", "Ciervo lunar", "Cervo Lunar", "Mondhirsch"],
	],
	"alpaca": [
		["云绒羊驼", "Cloudfluff", "雲絨羊駝", "Облачный пух", "Lana de nube", "Lã de Nuvem", "Wolkenvlies"],
		["焰舌羊驼", "Flametongue", "焰舌羊駝", "Язык пламени", "Lengua de fuego", "Língua de Fogo", "Flammenzunge"],
	],
	"sheep": [
		["日绒绵羊", "Sunwool", "日絨綿羊", "Солнечное руно", "Lana solar", "Lã Solar", "Sonnenwolle"],
		["雪绒绵羊", "Snowwool", "雪絨綿羊", "Снежное руно", "Lana de nieve", "Lã de Neve", "Schneewolle"],
	],
	"cow": [
		["泉涌乳牛", "Springwater Cow", "泉湧乳牛", "Бурёнка родника", "Vaca del arroyo", "Vaca da Fonte", "Quellkuh"],
		["丰草乳牛", "Meadow Cow", "豐草乳牛", "Луговая бурёнка", "Vaca del prado", "Vaca do Prado", "Wiesenkuh"],
	],
	"rhino": [
		["断岳犀牛", "Cragbreaker", "斷嶽犀牛", "Горокрушитель", "Rompecumbres", "Quebra-Serra", "Bergbrecher"],
		["重甲犀牛", "Iron Rhino", "重甲犀牛", "Броненосорог", "Rino de hierro", "Rino de Ferro", "Eisennashorn"],
	],
	"hippo": [
		["激流河马", "River Rush", "激流河馬", "Быстрый поток", "Torrente", "Correnteza", "Stromschnelle"],
		["磐石河马", "Rockhide", "磐石河馬", "Скальная шкура", "Piel de roca", "Pele de Rocha", "Felshaut"],
	],
	"elephant": [
		["大地巨象", "Earth Elephant", "大地巨象", "Слон земли", "Elefante de tierra", "Elefante da Terra", "Erdelefant"],
		["森林巨象", "Forest Elephant", "森林巨象", "Лесной слон", "Elefante del bosque", "Elefante da Mata", "Waldelefant"],
	],
	"giraffe": [
		["天雷长颈鹿", "Storm Giraffe", "天雷長頸鹿", "Грозовой жираф", "Jirafa del trueno", "Girafa do Trovão", "Donnergiraffe"],
		["疾风长颈鹿", "Gale Giraffe", "疾風長頸鹿", "Жираф ветров", "Jirafa del viento", "Girafa dos Ventos", "Windgiraffe"],
	],
	"gorilla": [
		["铁拳猩王", "Iron Fist", "鐵拳猩王", "Стальной кулак", "Puño de hierro", "Punho de Ferro", "Eisenfaust"],
		["烈火猩王", "Blaze Ape", "烈火猩王", "Огненный примат", "Simio de fuego", "Símio de Fogo", "Feueraffe"],
	],
	"macaque": [
		["翠枝猕猴", "Greenbough", "翠枝獼猴", "Зелёная ветвь", "Rama verde", "Ramo Verde", "Grünzweig"],
		["闪电猕猴", "Bolt Macaque", "閃電獼猴", "Макака грозы", "Macaco del rayo", "Macaco do Raio", "Blitzmakak"],
	],
	"golden_monkey": [
		["日冕金猴", "Sun Crown", "日冕金猴", "Венец солнца", "Corona solar", "Coroa Solar", "Sonnenkrone"],
		["月华金猴", "Moon Mantle", "月華金猴", "Лунный покров", "Manto lunar", "Manto Lunar", "Mondmantel"],
	],
	"turtle": [
		["岩甲玄龟", "Stone Shell", "岩甲玄龜", "Каменный панцирь", "Coraza de roca", "Casco de Pedra", "Steinpanzer"],
		["潮汐灵龟", "Tide Turtle", "潮汐靈龜", "Черепаха прилива", "Tortuga de marea", "Tartaruga da Maré", "Flutschildkröte"],
	],
	"frog": [
		["霜潭灵蛙", "Frost Frog", "霜潭靈蛙", "Морозная жаба", "Rana glacial", "Sapo Glacial", "Frostfrosch"],
		["沼泽灵蛙", "Marsh Frog", "沼澤靈蛙", "Болотная жаба", "Rana del pantano", "Sapo do Brejo", "Sumpffrosch"],
	],
	"gecko": [
		["暗巷壁虎", "Shade Gecko", "暗巷壁虎", "Геккон тени", "Geco sombrío", "Geco Sombrio", "Schattengecko"],
		["碧尾壁虎", "Jadetail", "碧尾壁虎", "Нефритохвост", "Cola de jade", "Cauda de Jade", "Jadeschwanz"],
	],
	"crocodile": [
		["沼毒巨鳄", "Venom Croc", "沼毒巨鱷", "Ядовитый крок", "Cocodrilo tóxico", "Jacaré Venenoso", "Giftkrokodil"],
		["血月巨鳄", "Blood Moon", "血月巨鱷", "Кровавая луна", "Luna de sangre", "Lua de Sangue", "Blutmond"],
	],
	"otter": [
		["涌潮海獭", "Tide Otter", "湧潮海獺", "Выдра прилива", "Nutria de marea", "Lontra da Maré", "Flutotter"],
		["晨曦海獭", "Dawn Otter", "晨曦海獺", "Выдра зари", "Nutria del alba", "Lontra da Aurora", "Morgenotter"],
	],
	"crab": [
		["钢钳巨蟹", "Steelpincer", "鋼鉗巨蟹", "Стальная клешня", "Pinza de acero", "Pinça de Aço", "Stahlschere"],
		["冰甲巨蟹", "Frost Crab", "冰甲巨蟹", "Ледяной краб", "Cangrejo glacial", "Siri Glacial", "Eiskrabbe"],
	],
	"seal": [
		["浪涌海豹", "Surf Seal", "浪湧海豹", "Тюлень прибоя", "Foca del oleaje", "Foca das Ondas", "Wellenrobbe"],
		["冰川海豹", "Glacier Seal", "冰川海豹", "Ледовый тюлень", "Foca glacial", "Foca Glacial", "Gletscherrobbe"],
	],
	"dolphin": [
		["晴岚海豚", "Breeze Dolphin", "晴嵐海豚", "Дельфин бриза", "Delfín de brisa", "Golfinho da Brisa", "Winddelfin"],
		["月泉海豚", "Moon Dolphin", "月泉海豚", "Лунный дельфин", "Delfín lunar", "Golfinho Lunar", "Monddelfin"],
	],
	"manatee": [
		["礁石海牛", "Reef Manatee", "礁石海牛", "Рифовый ламантин", "Manatí de arrecife", "Peixe-Boi do Recife", "Riffseekuh"],
		["海草海牛", "Kelp Manatee", "海草海牛", "Морской травник", "Manatí de algas", "Peixe-Boi das Algas", "Tangseekuh"],
	],
	"orca": [
		["深渊虎鲸", "Abyss Orca", "深淵虎鯨", "Косатка бездны", "Orca abisal", "Orca Abissal", "Tiefseeorca"],
		["极浪虎鲸", "Breaker Orca", "極浪虎鯨", "Косатка прибоя", "Orca del oleaje", "Orca das Ondas", "Wellenorca"],
	],
	"blue_whale": [
		["星海蓝鲸", "Star Whale", "星海藍鯨", "Звёздный кит", "Ballena estelar", "Baleia Estelar", "Sternenwal"],
		["霜海蓝鲸", "Frost Whale", "霜海藍鯨", "Морозный кит", "Ballena glacial", "Baleia Glacial", "Frostwal"],
	],
	"red_panda": [
		["风行小熊猫", "Wind Panda", "風行小熊貓", "Ветропанда", "Panda del viento", "Panda do Vento", "Windpanda"],
		["绯焰小熊猫", "Flame Panda", "緋焰小熊貓", "Огнепанда", "Panda de fuego", "Panda de Fogo", "Feuerpanda"],
	],
	"raccoon": [
		["夜行浣熊", "Night Raccoon", "夜行浣熊", "Ночной енот", "Mapache nocturno", "Guaxinim Noturno", "Nachtwaschbär"],
		["雷尾浣熊", "Thundertail", "雷尾浣熊", "Громохвост", "Cola de trueno", "Cauda do Trovão", "Donnerschweif"],
	],
	"sloth": [
		["古木树懒", "Ancient Oak", "古木樹懶", "Древний дуб", "Roble ancestral", "Carvalho Ancestral", "Alte Eiche"],
		["银藤树懒", "Silvervine", "銀藤樹懶", "Серебряная лоза", "Liana de plata", "Cipó de Prata", "Silberranke"],
	],
	"koala": [
		["桉林考拉", "Eucalyptus Koala", "桉林考拉", "Лесная коала", "Koala del bosque", "Coala da Floresta", "Waldkoala"],
		["月眠考拉", "Moondream Koala", "月眠考拉", "Лунная коала", "Koala lunar", "Coala Lunar", "Mondkoala"],
	],
	"kangaroo": [
		["日光袋鼠", "Sun Kangaroo", "日光袋鼠", "Кенгуру солнца", "Canguro solar", "Canguru Solar", "Sonnenkänguru"],
		["磐岩袋鼠", "Rock Kangaroo", "磐岩袋鼠", "Кенгуру скал", "Canguro de roca", "Canguru de Pedra", "Felskänguru"],
	],
	"hedgehog": [
		["钢刺刺猬", "Steelspine", "鋼刺刺蝟", "Стальная игла", "Púa de acero", "Espinho de Aço", "Stahlstachel"],
		["荆毒刺猬", "Venomspine", "荊毒刺蝟", "Ядовитая игла", "Púa venenosa", "Espinho Venenoso", "Giftstachel"],
	],
	"meerkat": [
		["黄沙哨兵", "Dune Sentry", "黃沙哨兵", "Страж дюн", "Vigía de las dunas", "Vigia das Dunas", "Dünenwächter"],
		["日炙哨兵", "Sun Sentry", "日炙哨兵", "Страж солнца", "Vigía del sol", "Vigia do Sol", "Sonnenwächter"],
	],
}

const TRIGGERS := {
	"hit": ["普攻每命中{n}次", "Every {n} basic hits", "普攻每命中{n}次", "После {n} попаданий", "Cada {n} golpes básicos", "A cada {n} acertos básicos", "Alle {n} Standardtreffer"],
	"hit1": ["每次普攻命中", "On basic hit", "每次普攻命中", "При попадании", "Con cada golpe básico", "A cada acerto básico", "Bei jedem Standardtreffer"],
	"hurt": ["每受{n}次普攻", "Every {n} basic hits taken", "每受{n}次普攻", "После {n} полученных атак", "Cada {n} ataques básicos recibidos", "A cada {n} ataques básicos sofridos", "Nach {n} erlittenen Standardtreffern"],
	"start": ["开战时", "At battle start", "開戰時", "В начале боя", "Al iniciar la batalla", "No início do combate", "Bei Kampfbeginn"],
	"cast": ["每次施法后", "After each skill", "每次施法後", "После навыка", "Tras cada habilidad", "Após cada habilidade", "Nach jeder Fähigkeit"],
	"heal": ["每完成{n}次有效治疗", "Every {n} effective heals", "每完成{n}次有效治療", "После {n} исцелений", "Cada {n} curas efectivas", "A cada {n} curas efetivas", "Alle {n} wirksamen Heilungen"],
	"timer": ["每{n}秒", "Every {n}s", "每{n}秒", "Каждые {n} с", "Cada {n} s", "A cada {n} s", "Alle {n} s"],
	"kill": ["击杀非召唤敌人时", "On non-summon kill", "擊殺非召喚敵人時", "Убийство врага, кроме призванных", "Al abatir a un no invocado", "Ao derrotar não invocados", "Bei Abschuss, außer Beschworenen"],
	"half": ["自身首次降至半血", "First drop to half HP", "自身首次降至半血", "Впервые осталось 50% ОЗ", "Al caer al 50% de vida", "Ao cair a 50% de vida", "Erstmals bei halben LP"],
	"rescue": ["我方首次有人降至半血", "First ally to reach half HP", "我方首次有人降至半血", "Первый союзник с 50% ОЗ", "Primer aliado al 50% de vida", "Primeiro aliado a 50% de vida", "Erster Verbündeter bei 50% LP"],
}

const TARGETS := {
	"victim": ["目标", "Target", "目標", "Цель", "Objetivo", "Alvo", "Ziel"],
	"victim_hurt": ["攻击者", "Attacker", "攻擊者", "Атакующий", "Atacante", "Atacante", "Angreifer"],
	"victim_heal": ["受疗者", "Healed ally", "受療者", "Исцелённый союзник", "Aliado curado", "Aliado curado", "Geheilter Verbündeter"],
	"victim_rescue": ["该伙伴", "That ally", "該夥伴", "Этот союзник", "Ese aliado", "Esse aliado", "Dieser Verbündete"],
	"self": ["自身", "Self", "自身", "На себя", "Sobre sí", "Em si", "Selbst"],
	"ally": ["最近的{c}名队友", "{c} nearest allies", "最近的{c}名隊友", "{c} ближайших союзника", "{c} aliados más cercanos", "{c} aliados mais próximos", "{c} nächste Verbündete"],
	"ally1": ["最近队友", "Nearest ally", "最近隊友", "Ближайший союзник", "Aliado más cercano", "Aliado mais próximo", "Nächster Verbündeter"],
	"weak": ["我方生命比例最低的{c}名", "{c} allies with lowest HP%", "我方生命比例最低的{c}名", "{c} союзника с мин. % ОЗ", "{c} aliados con menor % de vida", "{c} aliados com menor % de vida", "{c} Verbündete mit niedrigstem LP-Anteil"],
	"weak1": ["我方生命比例最低者", "Ally with lowest HP%", "我方生命比例最低者", "Союзник с мин. % ОЗ", "Aliado con menor % de vida", "Aliado com menor % de vida", "Verbündeter mit niedrigstem LP-Anteil"],
	"near": ["最近的{c}名敌人", "{c} nearest foes", "最近的{c}名敵人", "{c} ближайших врага", "{c} enemigos más cercanos", "{c} inimigos mais próximos", "{c} nächste Gegner"],
	"near1": ["最近敌人", "Nearest foe", "最近敵人", "Ближайший враг", "Enemigo más cercano", "Inimigo mais próximo", "Nächster Gegner"],
	"far": ["最远的{c}名敌人", "{c} farthest foes", "最遠的{c}名敵人", "{c} дальних врага", "{c} enemigos más lejanos", "{c} inimigos mais distantes", "{c} fernste Gegner"],
	"far1": ["最远敌人", "Farthest foe", "最遠敵人", "Дальний враг", "Enemigo más lejano", "Inimigo mais distante", "Fernster Gegner"],
	"back": ["最远的{c}名队友", "{c} farthest allies", "最遠的{c}名隊友", "{c} дальних союзника", "{c} aliados más lejanos", "{c} aliados mais distantes", "{c} fernste Verbündete"],
	"back1": ["最远队友", "Farthest ally", "最遠隊友", "Дальний союзник", "Aliado más lejano", "Aliado mais distante", "Fernster Verbündeter"],
	"friends": ["自己和最近的{x}名队友", "Self + {x} nearest allies", "自己和最近的{x}名隊友", "Вы и {x} ближних союзника", "Tú y {x} aliados cercanos", "Você e {x} aliados próximos", "Selbst + {x} nächste Verbündete"],
	"friends2": ["自己和最近队友", "Self + nearest ally", "自己和最近隊友", "Вы и ближайший союзник", "Tú y el aliado más cercano", "Você e o aliado mais próximo", "Selbst + nächster Verbündeter"],
	"wounded": ["敌方生命比例最低者", "Foe with lowest HP%", "敵方生命比例最低者", "Враг с мин. % ОЗ", "Enemigo con menor % de vida", "Inimigo com menor % de vida", "Gegner mit niedrigstem LP-Anteil"],
	"cluster": ["目标及近邻，最多{c}名敌人", "Up to {c} foes including target", "目標及近鄰，最多{c}名敵人", "{c} врага у цели, включая её", "{c} enemigos junto al objetivo, incluido este", "{c} inimigos ao redor, incluindo o alvo", "Ziel und Nachbarn, bis zu {c} Gegner"],
	"cluster_hurt": ["攻击者和最近的另一名敌人", "Attacker and its nearest ally", "攻擊者和最近的另一名敵人", "Атакующий и его ближний союзник", "Atacante y su aliado más cercano", "Atacante e seu aliado mais próximo", "Angreifer und nächster Gegner"],
	"splash": ["目标旁的另{c}名敌人", "{c} other foes near target", "目標旁的另{c}名敵人", "{c} других врага рядом с целью", "Otros {c} enemigos cercanos", "Outros {c} inimigos próximos", "{c} weitere Gegner beim Ziel"],
	"splash1": ["目标旁的另一名敌人", "Another foe near target", "目標旁的另一名敵人", "Другой враг рядом с целью", "Otro enemigo cercano", "Outro inimigo próximo", "Ein weiterer Gegner beim Ziel"],
}

const EFFECTS := {
	"burn": ["灼烧{d}秒，每秒造成攻击力{p}%的魔法伤害。", "Burn for {d}s. Magic damage per second equals {p}% ATK.", "灼燒{d}秒，每秒造成攻擊力{p}%的魔法傷害。", "Горение на {d} с. В секунду {p}% атаки магическим уроном.", "Quemadura de {d} s. Daño mágico por segundo del {p}% del ataque.", "Queima por {d} s. Dano mágico por segundo de {p}% do ataque.", "Brennt {d} s. Magieschaden pro Sekunde in Höhe von {p}% des Angriffs."],
	"burn_ap": ["灼烧{d}秒，每秒造成法强{p}%的魔法伤害。", "Burn for {d}s. Magic damage per second equals {p}% spell power.", "灼燒{d}秒，每秒造成法強{p}%的魔法傷害。", "Горение на {d} с. Магический урон в секунду равен {p}% силы магии.", "Quemadura de {d} s. Daño mágico por segundo del {p}% del poder mágico.", "Queima por {d} s. Dano mágico por segundo de {p}% do poder mágico.", "Brennt {d} s. Magieschaden pro Sekunde in Höhe von {p}% der Zauberkraft."],
	"poison": ["中毒{d}秒，每层每秒造成攻击力{p}%的魔法伤害。最多3层。", "Poison for {d}s. Each stack deals {p}% ATK as magic damage per second. Max 3 stacks.", "中毒{d}秒，每層每秒造成攻擊力{p}%的魔法傷害。最多3層。", "Яд на {d} с. Каждый слой наносит {p}% атаки магическим уроном в секунду. До 3 слоёв.", "Veneno de {d} s. Cada carga causa un {p}% del ataque como daño mágico por segundo. Máx. 3 cargas.", "Veneno por {d} s. Cada acúmulo causa {p}% do ataque em dano mágico por segundo. Até 3 acúmulos.", "Gift für {d} s. Je Stapel und Sekunde {p}% des Angriffs als Magieschaden. Max. 3 Stapel."],
	"magic": ["造成攻击力{p}%的魔法伤害。", "Magic damage equal to {p}% ATK.", "造成攻擊力{p}%的魔法傷害。", "Магический урон в размере {p}% атаки.", "Daño mágico del {p}% del ataque.", "Dano mágico de {p}% do ataque.", "{p}% des Angriffs als Magieschaden."],
	"arcane": ["造成法强{p}%的魔法伤害。", "Magic damage equal to {p}% spell power.", "造成法強{p}%的魔法傷害。", "Магический урон в размере {p}% силы магии.", "Daño mágico del {p}% del poder mágico.", "Dano mágico de {p}% do poder mágico.", "{p}% der Zauberkraft als Magieschaden."],
	"physical": ["造成攻击力{p}%的物理伤害。", "Physical damage equal to {p}% ATK.", "造成攻擊力{p}%的物理傷害。", "Физический урон в размере {p}% атаки.", "Daño físico del {p}% del ataque.", "Dano físico de {p}% do ataque.", "{p}% des Angriffs als physischer Schaden."],
	"pierce": ["造成攻击力{p}%的物理伤害，对护盾翻倍。", "Physical damage equal to {p}% ATK. Double against shields.", "造成攻擊力{p}%的物理傷害，對護盾翻倍。", "Физический урон в размере {p}% атаки, вдвое больше по щитам.", "Daño físico del {p}% del ataque. El doble contra escudos.", "Dano físico de {p}% do ataque. Dobra contra escudos.", "{p}% des Angriffs als physischer Schaden. Doppelt gegen Schilde."],
	"heal": ["恢复目标最大生命的{p}%。", "Restore {p}% of target’s max HP.", "恢復目標最大生命的{p}%。", "Лечение на {p}% от макс. ОЗ цели.", "Recupera un {p}% de la vida máxima del objetivo.", "Recupera {p}% da vida máxima do alvo.", "Heilt {p}% der max. LP des Ziels."],
	"shield": ["获得目标最大生命{p}%的护盾，持续{d}秒。", "Shield for {p}% of target’s max HP for {d}s.", "獲得目標最大生命{p}%的護盾，持續{d}秒。", "Щит на {p}% от макс. ОЗ цели на {d} с.", "Escudo del {p}% de la vida máxima del objetivo durante {d} s.", "Escudo de {p}% da vida máxima do alvo por {d} s.", "Schild in Höhe von {p}% der max. LP des Ziels für {d} s."],
	"regen": ["每秒恢复目标最大生命的{p}%，持续{d}秒。", "Restore {p}% of target’s max HP per second for {d}s.", "每秒恢復目標最大生命的{p}%，持續{d}秒。", "Восстанавливает {p}% макс. ОЗ цели каждую секунду в течение {d} с.", "Recupera un {p}% de la vida máxima del objetivo por segundo durante {d} s.", "Recupera {p}% da vida máxima do alvo por segundo por {d} s.", "Heilt {d} s lang pro Sekunde {p}% der max. LP des Ziels."],
	"guard": ["受到的伤害降低{p}%，持续{d}秒。", "Take {p}% less damage for {d}s.", "受到的傷害降低{p}%，持續{d}秒。", "Получаемый урон снижен на {p}% на {d} с.", "Recibe un {p}% menos de daño durante {d} s.", "Recebe {p}% menos dano por {d} s.", "{d} s lang {p}% weniger erlittener Schaden."],
	"fury": ["造成的伤害提高{p}%，持续{d}秒。", "Deal {p}% more damage for {d}s.", "造成的傷害提高{p}%，持續{d}秒。", "Наносимый урон повышен на {p}% на {d} с.", "Inflige un {p}% más de daño durante {d} s.", "Causa {p}% mais dano por {d} s.", "{d} s lang {p}% mehr verursachter Schaden."],
	"haste": ["攻速提高{p}%，持续{d}秒。", "Gain {p}% attack speed for {d}s.", "攻速提高{p}%，持續{d}秒。", "Скорость атаки повышена на {p}% на {d} с.", "Velocidad de ataque +{p}% durante {d} s.", "Velocidade de ataque +{p}% por {d} s.", "Angriffstempo +{p}% für {d} s."],
	"swift": ["攻速和移速提高{p}%，持续{d}秒。", "Gain {p}% attack and move speed for {d}s.", "攻速和移速提高{p}%，持續{d}秒。", "Скорость атак и движения повышена на {p}% на {d} с.", "Velocidad de ataque y movimiento +{p}% durante {d} s.", "Velocidade de ataque e movimento +{p}% por {d} s.", "Angriffs- und Lauftempo +{p}% für {d} s."],
	"evade": ["获得{p}%的普攻闪避机会，持续{d}秒。", "Gain a {p}% chance to dodge basic attacks for {d}s.", "獲得{p}%的普攻閃避機會，持續{d}秒。", "Шанс уклониться от обычной атаки {p}% на {d} с.", "Un {p}% de probabilidad de esquivar ataques básicos durante {d} s.", "{p}% de chance de esquivar de ataques básicos por {d} s.", "{d} s lang {p}% Chance, Standardangriffen auszuweichen."],
	"leech": ["普攻实际伤害的{p}%转为自身治疗，持续{d}秒。", "For {d}s, heal for {p}% of basic attack damage dealt.", "普攻實際傷害的{p}%轉為自身治療，持續{d}秒。", "В течение {d} с восстанавливает {p}% урона обычных атак в виде ОЗ.", "Durante {d} s, recupera un {p}% del daño de ataques básicos como vida.", "Por {d} s, recupera {p}% do dano de ataques básicos como vida.", "{d} s lang heilen Standardangriffe um {p}% des verursachten Schadens."],
	"weaken": ["造成的伤害降低{p}%，持续{d}秒。", "Deals {p}% less damage for {d}s.", "造成的傷害降低{p}%，持續{d}秒。", "Наносимый урон снижен на {p}% на {d} с.", "Inflige un {p}% menos de daño durante {d} s.", "Causa {p}% menos dano por {d} s.", "{d} s lang {p}% weniger verursachter Schaden."],
	"slow": ["攻速降低{p}%，持续{d}秒。首领最多降低15%。", "Attack speed −{p}% for {d}s. Capped at 15% on bosses.", "攻速降低{p}%，持續{d}秒。首領最多降低15%。", "Скорость атаки снижена на {p}% на {d} с. Для боссов максимум 15%.", "Velocidad de ataque −{p}% durante {d} s. Máximo contra jefes del 15%.", "Velocidade de ataque −{p}% por {d} s. Limite de 15% contra chefes.", "Angriffstempo −{p}% für {d} s. Bei Bossen höchstens 15%."],
	"frost": ["攻速和移速降低{p}%，持续{d}秒。首领最多降低15%。", "Attack and move speed −{p}% for {d}s. Capped at 15% on bosses.", "攻速和移速降低{p}%，持續{d}秒。首領最多降低15%。", "Скорость атак и движения снижена на {p}% на {d} с. Для боссов максимум 15%.", "Velocidad de ataque y movimiento −{p}% durante {d} s. Máximo del 15% contra jefes.", "Velocidade de ataque e movimento −{p}% por {d} s. Limite de 15% contra chefes.", "Angriffs- und Lauftempo −{p}% für {d} s. Bei Bossen höchstens 15%."],
	"sunder": ["护甲和魔抗降低{p}%，持续{d}秒。", "Armor and magic resist −{p}% for {d}s.", "護甲和魔抗降低{p}%，持續{d}秒。", "Броня и сопротивление магии снижены на {p}% на {d} с.", "Armadura y resistencia mágica −{p}% durante {d} s.", "Armadura e resistência mágica −{p}% por {d} s.", "Rüstung und Magieresistenz −{p}% für {d} s."],
	"wound": ["受到的治疗降低{p}%，持续{d}秒。", "Healing received −{p}% for {d}s.", "受到的治療降低{p}%，持續{d}秒。", "Эффективность входящего лечения снижена на {p}% на {d} с.", "Curación recibida −{p}% durante {d} s.", "Cura recebida −{p}% por {d} s.", "Erhaltene Heilung −{p}% für {d} s."],
	"cleanse": ["净化负面效果并免疫控制{d}秒。", "Cleanse debuffs and gain control immunity for {d}s.", "淨化負面效果並免疫控制{d}秒。", "Снимает ослабления и даёт иммунитет к контролю на {d} с.", "Elimina efectos negativos y otorga inmunidad al control durante {d} s.", "Remove efeitos negativos e concede imunidade a controle por {d} s.", "Entfernt Schwächungen und schützt {d} s vor Kontrolle."],
	"mana": ["立即恢复{p}点法力。", "Restore {p} mana immediately.", "立即恢復{p}點法力。", "Сразу восстанавливает {p} маны.", "Recupera {p} de maná al instante.", "Recupera {p} de mana na hora.", "Sofort {p} Mana wiederherstellen."],
	"stun": ["眩晕{d}秒。对首领改为降低15%攻速。", "Stun for {d}s. Bosses lose 15% attack speed instead.", "暈眩{d}秒。對首領改為降低15%攻速。", "Оглушение на {d} с. У боссов вместо этого скорость атаки падает на 15%.", "Aturde {d} s. A los jefes les reduce la velocidad de ataque un 15%.", "Atordoa por {d} s. Em chefes, reduz a velocidade de ataque em 15%.", "Betäubt {d} s. Bei Bossen sinkt stattdessen das Angriffstempo um 15%."],
	"heal_self": ["恢复自身最大生命的{p}%。", "Restore {p}% of own max HP.", "恢復自身最大生命的{p}%。", "Восстанавливает {p}% своих макс. ОЗ.", "Recupera un {p}% de su vida máxima.", "Recupera {p}% da própria vida máxima.", "Heilt {p}% der eigenen max. LP."],
	"regen_self": ["每秒恢复自身最大生命的{p}%，持续{d}秒。", "Restore {p}% of own max HP per second for {d}s.", "每秒恢復自身最大生命的{p}%，持續{d}秒。", "Восстанавливает {p}% своих макс. ОЗ каждую секунду в течение {d} с.", "Recupera un {p}% de su vida máxima por segundo durante {d} s.", "Recupera {p}% da própria vida máxima por segundo por {d} s.", "Heilt {d} s lang pro Sekunde {p}% der eigenen max. LP."],
	"shield_self": ["获得自身最大生命{p}%的护盾，持续{d}秒。", "Shield for {p}% of own max HP for {d}s.", "獲得自身最大生命{p}%的護盾，持續{d}秒。", "Щит на {p}% от своих макс. ОЗ на {d} с.", "Escudo del {p}% de su vida máxima durante {d} s.", "Escudo de {p}% da própria vida máxima por {d} s.", "Schild in Höhe von {p}% der eigenen max. LP für {d} s."],
}

const CATS := {
	"ember_cat": ["普攻点燃目标{d}秒，每秒造成攻击力{p}%的魔法伤害。每{n}击溅射至多2名敌人，各受攻击力30%的魔法伤害。目标燃烧中阵亡会引燃最近敌人。", "Hits burn for {p}% ATK as magic damage per second for {d}s. Every {n} hits, splash 30% ATK as magic to 2 foes. Death spreads fire to the nearest foe.", "普攻點燃目標{d}秒，每秒造成攻擊力{p}%的魔法傷害。每{n}擊濺射至多2名敵人，各受攻擊力30%的魔法傷害。目標燃燒中陣亡會引燃最近敵人。", "Горение от ударов на {d} с, {p}% атаки в секунду. Каждый {n}-й удар задевает ещё 2 врагов на 30%. Урон магический. При гибели огонь переходит на ближайшего врага.", "Cada golpe quema {d} s por el {p}% del ataque por segundo. Cada {n} golpes, un 30% a otros 2 enemigos. Daño mágico. Al morir, arde el enemigo más próximo.", "Golpes queimam por {d} s com {p}% do ataque por segundo. A cada {n} golpes, 30% em mais 2 alvos. Dano mágico. Ao morrer, incendeia o inimigo mais próximo.", "Treffer entzünden für {d} s mit {p}% Angriff pro Sekunde. Jeder {n}. trifft 2 weitere Gegner mit 30%. Magieschaden. Beim Tod springt Feuer auf den nächsten Gegner über."],
	"volt_cat": ["连续命中同一敌人，每击攻速提高4%，最多20%。击杀非召唤敌人后换目标保留{d}秒。每{n}击追加攻击力{p}%的魔法伤害。", "Each hit on the same foe grants 4% attack speed, up to 20%. Keep it for {d}s after a non-summon kill. Every {n} hits add {p}% ATK as magic damage.", "連續命中同一敵人，每擊攻速提高4%，最多20%。擊殺非召喚敵人後換目標保留{d}秒。每{n}擊追加攻擊力{p}%的魔法傷害。", "Удары в одну цель дают по 4% скорости атаки до 20%. После убийства держится {d} с, кроме призывов. Каждый {n}-й удар добавляет {p}% атаки магией.", "Mismo rival, +4% de velocidad de ataque por golpe, máx. 20%. Dura {d} s tras matar salvo invocados. Cada {n} golpes, {p}% del ataque en daño mágico.", "Mesmo alvo, +4% de velocidade de ataque por golpe, até 20%. Dura {d} s após abate, exceto invocações. A cada {n} golpes, {p}% do ataque em dano mágico.", "Gleiches Ziel gibt je Treffer +4% Angriffstempo bis 20%. Hält {d} s nach Abschuss, außer bei Beschworenen. Jeder {n}. Treffer gibt {p}% Angriff als Magie."],
}

static func branch_name(id: String, branch: int) -> String:
	return NAMES[id][branch][INDEX.get(GameLocale.get_language(), 1)]

static func describe(data: Dictionary) -> String:
	var lang := GameLocale.get_language()
	var index: int = INDEX.get(lang, 1)
	var trigger: String = data.trigger
	var value: float = data.power if data.effect == "mana" else data.power * 100.0
	var duration := String.num(data.duration, 0 if is_equal_approx(data.duration, roundf(data.duration)) else 1)
	if lang in ["ru", "es", "pt_BR", "de"]:
		duration = duration.replace(".", ",")
	var values := {
		"n": data.every, "c": data.count, "x": data.count - 1,
		"d": duration, "p": roundi(value)
	}
	if CATS.has(trigger):
		return CATS[trigger][index].format(values)
	var event := trigger + str(data.every)
	if not TRIGGERS.has(event):
		event = trigger
	var target := "%s_%s" % [data.target, trigger]
	if not TARGETS.has(target):
		target = data.target + str(data.count)
	if not TARGETS.has(target):
		target = data.target
	var effect: String = data.effect
	if target == "self" and EFFECTS.has(effect + "_self"):
		effect += "_self"
	var heading: String = TRIGGERS[event][index]
	if not (trigger == "half" and target == "self"):
		heading += " · " + TARGETS[target][index]
	var description := "%s\n%s" % [heading, EFFECTS[effect][index]]
	return description.format(values)
