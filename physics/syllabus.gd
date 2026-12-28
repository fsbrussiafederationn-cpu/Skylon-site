extends RefCounted
## Append-only IDs. The first seven are shared with older flight bookmarks.
const TITLES:=["Выкл","Колокол Квочура","Падающий лист","Чакра Фролова","Штопор","Программа 90 с","Посадка","Вернуться домой","Петля","Бочка","Боевой разворот","Висение","Разворот на месте","Боковой сдвиг","Вертикальный набор"]
const HINTS:=["","Остановка и горизонт","Снижение и четыре смены крена","Полный оборот носа","Виток с выходом","Связка разных фигур","Остановка на полосе","ВПП 01 с отказом прибора","Полный оборот по тангажу","Полный оборот по крену","Смена курса на 180° с набором","Три секунды неподвижно","Поворот на 180° без разгона","Смещение на 25 м и остановка","Подъём на 35 м и висение"]
# Per-vehicle curriculum. Explicit allow-lists also gate old preferences
# restored for a new aircraft. A showcase manoeuvre is specific to its rig.
const OPTIONS:=[
    [1,2,4,8,9,10,5,6,7],
    [1,2,3,4,8,9,10,5,6,7],
    [6,9,4,7],
    [11,12,13,14],
    [11,14,12,13],
    [6,7],
    [6,9,7],
    [8,9,4,10,6,7],
    [6,7],
    [6,9,7],
    [6,9,10,7],
    [1,2,4,8,9,10,5,6,7],
    [1,2,3,4,8,9,10,5,6,7],
    [8,9,10,4,5,6,7],[9,10,6,7],[6,7],[6,7]
]
const Cues=preload("res://physics/instruction.gd")
const Fleet=preload("res://fleet/catalog.gd")
const Pilot=preload("res://flight/player.gd")
const STEPS=Cues.LABEL
# The lesson browser has its own beginner-first order. Stored IDs never move.
const PROGRESSION:=[9,8,10,2,1,3,4,5,6,7,11,12,13,14]
static func ordered(id:int)->Array:
    var order:=[]
    for ex in PROGRESSION:
        if ex in available(id):order.append(ex)
    return order

static func entry_height(ex:int)->int:
    return 52 if ex==6 else 320 if ex==7 else 3600

static func entry_speed(id:int,ex:int)->float:
    var rotate:=Pilot.base_rotation(id)
    if ex>=11:return 9. if ex==11 else 0.
    if ex in [8,9,10,5]:return minf(rotate*2.7,Fleet.TOP_KMH[id]/4.1)
    if ex==7:return rotate*1.52
    if ex==6:return rotate*1.25
    if ex==1:return rotate*2.1
    if ex==4:return rotate*(.62 if id in [2,7,13] else .75)
    return rotate*1.28

const XP:=25
const GOLD:=50

static func available(id:int)->Array:
    return OPTIONS[id] if id>=0 and id<OPTIONS.size() else OPTIONS[0]

static func pick(id:int,wanted:int)->int:
    var allowed:=available(id)
    return wanted if wanted in allowed else int(allowed[0])

static func grade(score:int)->int:
    return 3 if score>=88 else 2 if score>=65 else 1 if score>0 else 0

static func key(id:int,index:int)->String:
    return "skill_%02d_%02d"%[id,index]

static func help(id:int)->Array:
    var pages:=[]
    for i in available(id):pages.append([TITLES[i]]+STEPS[i])
    return pages
