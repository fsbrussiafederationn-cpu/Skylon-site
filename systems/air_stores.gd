extends RefCounted
## Stable local catalogue keys. Hundreds identify a family, units a variant
## starting at 1. Zero preserves the old thermal / radar / alternating racks.
## Only fictional balance values for the solo round, in its existing scale.
const Fleet=preload("res://fleet/catalog.gd")
const Rules=preload("res://systems/match_rules.gd")
enum { IR, SEMI, MIXED, ACTIVE, MANUAL, BEAM, SALVO }
const TYPES:=["Тепловая","Полуактивная РЛ","Смешанная","Активная РЛ","Ручное управление","По лучу","Неуправляемая"]
const FAMILIES:={
    0:["Р-27Р","Р-27ЭР"],
    1:["Р-27Т","Р-27ЭТ"],
    2:["Р-77","Р-77-1"],
    3:["Р-73"],
    4:["AIM-9M"],
    5:["AIM-120A","AIM-120B","AIM-120C-5","AIM-120D"],
    6:["AIM-7D","AIM-7E","AIM-7E-2","AIM-7F","AIM-7M","AIM-7P"],
    7:["AIM-9B","AIM-9E","Р-3С","PL-2","Firestreak","Shafrir"],
    8:["AIM-9D","AIM-9G","AIM-9J","AIM-9P","Р-60","SRAAM","Red Top","R550 Magic 1"],
    9:["Р-60М","AIM-9L"],
    10:["R550 Magic 2","Mistral","AIM-92 Stinger","9М39 Игла"],
    11:["Р-3Р","AIM-9C"],
    12:["Р-23Р","Р-24Р"],
    13:["Р-23Т","Р-24Т"],
    14:["Matra R530","Super 530F","Super 530D"],
    15:["Matra R530E"],
    16:["AIM-54A Phoenix","AIM-54C Phoenix","Fakour-90"],
    17:["MICA EM","PL-12","PL-12A","AAM-4","Derby","R-Darter"],
    18:["AIM-9X Block II"],
    19:["Р-74М2"],
    20:["Р-74М","РВВ-МД","РВВ-МД2","PL-10","Python 4","Python 5","MICA IR","IRIS-T","RB98","ASRAAM"],
    21:["AA.20 Nord"],
    22:["Fireflash"],
    23:["Skyflash","Skyflash SuperTEMP"],
    34:["С-8КО","С-13ОФ","С-25О","С-25ОФ","С-25ОФМ","HVAR","Hydra 70"],
}
const SHORT:={503:"120C-5",805:"Р-60",808:"Magic 1",1001:"Magic 2",1003:"Stinger",1004:"Игла",1401:"R530",1402:"530F",1403:"530D",1501:"R530E",1601:"AIM-54A",1602:"AIM-54C",1603:"Fakour-90",1801:"9X Bl.II",2101:"AA.20",2302:"SuperTEMP"}
const EAST:=[301,2,102,202,1901,2001]
const WEST:=[902,401,605,503,1801,1602]
const HELI:=[3401,3407,3402,1004,1003,1002]
# Game tiers for each variant, in catalogue order. Indexed only at selection
# or launch. The player and all repeat slots use the same balance table.
const TIER:={
    0:[2,4], 1:[2,4], 2:[3,4], 3:[3], 4:[3], 5:[1,2,3,4],
    6:[0,1,2,3,3,4], 7:[0,1,0,0,1,0], 8:[0,1,2,2,1,1,1,2],
    9:[1,2], 10:[3,1,2,2], 11:[0,1], 12:[1,2], 13:[1,2],
    14:[0,2,3], 15:[1], 16:[2,3,4], 17:[3,2,3,3,2,2],
    18:[4], 19:[4], 20:[3,2,4,3,2,3,3,4,4,4], 21:[1], 22:[1],
    23:[2,3], 34:[2,1,1,0,1,1,2]
}
const ACCEL:=[2.,1.9,Rules.CLIP_RAMP,1.64,1.5]
const PACE:=[1.6,1.7,Rules.CLIP_MULTIPLIER,1.9,2.]
const TURN:=[1.38,1.72,Rules.CLIP_TURN,2.38,2.68]
const NAMES:=["ИК","РЛ","ИК + РЛ","АРЛ","РУЧН.","ЛУЧ","НАР"]

static func allowed(craft:int,key:int)->bool:
    if key<=0 or not FAMILIES.has(key/100):return false
    var i:=key%100
    if i<1 or i>FAMILIES[key/100].size():return false
    if key/100==34 or key in [1002,1003,1004]:return Fleet.rotor(craft)
    return Fleet.jet(craft)

static func standard(craft:int,radio:=false)->int:
    match craft:
        3:return 3407
        4:return 3401
        1:return 2 if radio else 301
        11:return 2 if radio else 102
        12:return 2 if radio else 2001
        14:return 1 if radio else 901
    return 605 if radio else 902

static func resolve(craft:int,cfg:Dictionary,left:=0)->int:
    if cfg.get("round_id",0)>0:return cfg.round_id
    return standard(craft,cfg.seek==1 or (cfg.seek==2 and left%2==1))

static func second(craft:int,cfg:Dictionary)->int:
    return standard(craft,true) if cfg.get("round_id",0)==0 and cfg.seek==2 and Fleet.jet(craft) else 0

static func title(key:int)->String:
    if key==0:return "ИК + РЛ"
    return FAMILIES[key/100][key%100-1]

static func caption(key:int)->String:
    return SHORT.get(key,title(key))

static func mode(key:int)->int:
    if key==0:return MIXED
    match key/100:
        0,6,11,12,14,23:return SEMI
        2,5,16,17:return ACTIVE
        21:return MANUAL
        22:return BEAM
        34:return SALVO
    return IR

static func linked(key:int)->bool:
    return mode(key)==ACTIVE or key==1801 or key==1901

static func radio(key:int)->bool:
    return mode(key)==SEMI or mode(key)==ACTIVE

static func grade(key:int)->int:
    if key==0:return 2
    return TIER[key/100][key%100-1]

static func haze(key:int)->float:
    if key==401:return .21
    if key==0:return 1.
    if mode(key)==SALVO:return .66 if key in [3401,3407] else .93
    if key/100 in [16,0,5]:return 1.12
    if key/100 in [18,19,20]:return .72
    return 1.

static func reach(key:int)->float:
    var tier:=grade(key)
    match key/100:
        7:return 1650.+200.*tier
        8,15:return 1950.+270.*tier
        10:return 2450.+190.*tier
        11,12,13,14,23:return 2150.+350.*tier
        0,1,6:return 2450.+300.*tier
        2,5,17,18,19:return 2950.+450.*tier
        16:return 3400.+500.*tier
        21,22,34:return 0.
    return Rules.TAG_RANGE

static func break_chance(key:int)->float:
    match key/100:
        7:return .5
        8,11,15:return .38
        3,18,19,20:return .13
        10:return .32-.04*grade(key)
        9:return Rules.BREAK_CHANCE
    return .34-.048*grade(key)
