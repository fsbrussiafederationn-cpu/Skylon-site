extends RefCounted
## Additive section of the local pilot profile. All old aircraft and lesson
## numbers retain their indices. A demo never writes or spends pilot funds.
const Fleet=preload("res://fleet/catalog.gd")
const Stores=preload("res://systems/air_stores.gd")
const FAB:=["ФАБ-500","ФАБ-1000","ФАБ-5000"]
const STOCK:=[20,10,2]
const MIXED:=[4,2,1]
const DAMAGE:=[1,2,4]
const LOSS:=[90.,400.,0.]
const BELTS:=["Обычная","Трассирующая","Скрытая"]
const MISSILES:=["ИК","РЛ","Вместе"]
const LABELS:=["Полный","Дальний","Лёгкий"]
const SKILLS:=["Выносливость","Техники","Стрелки"]
const MODULES:=["Двигатель","Планер","Управление","Защита баков"]
const TECH:=["ОКБ • Восток","Заводы • Запад","Винтовая авиация","Вертолёты"]
const TREE:=[[1,11,12,14],[0,13],[2,5,6,7,8,9,10,16,15],[3,4]]
const REALISM:=["Аркада","Реализм","Симулятор"]
const MODES:=["Ручка","Указатель"]
const VIEWS:=["Обычный","Из кабины","VR • телефон"]
const OPTICS:=["Обычный","Ночное видение","Тепловизор"]
const LIMITS:={"fab":2,"belt":2,"fuel":3,"tanks":1,"seek":2,"hardpoints":7,"radar":2,"visor":1,"counter":2}
const DEFAULT:={"fab":0,"belt":0,"fuel":3,"tanks":0,"seek":0,"round_id":0,"hardpoints":7,"radar":0,"visor":0,"counter":2}
const COST:=[250,550,900]
const SKILL_COST:=[180,330,550]
var data:={}
var active:={}
var scenario:={}
var current:={}
var ui
var field
var live
var airframe:=-1
var custom:Dictionary={}
var pending_sector:=-1
var _preview_texture:Texture2D
var _preview_hash:=""

func restore(saved):
    data={"schema":2,"realism":0,"logbook":{},"patches":false,"presets":{},"slot":{},"skills":[0,0,0],"mods":{},"research":{},
        "loadout_seen":false,"strict":0,"steer":0,"wear":false,"ipd":64,"motion":1,
        "campaign":{},"editor":{},"maps":{},"paint":{},"campaigns":{},"arena":{}}
    if not saved is Dictionary:return
    for k in data:
        if not saved.has(k) or typeof(data[k])!=typeof(saved[k]):continue
        data[k]=saved[k]
    # Schema 1 stored independent view/physics choices. Keep those, with
    # arcade assistance by default, and start with empty per-aircraft records.
    data.schema=2
    data.logbook=preload("res://sortie/service_history.gd").read(data.logbook)
    data.realism=clampi(data.realism,0,2)
    data.strict=clampi(data.strict,0,2)
    data.steer=clampi(data.steer,0,1)
    data.ipd=clampi(data.ipd,54,74)
    data.motion=clampi(data.motion,0,2)
    data.skills=_levels(data.skills,3)

func _levels(a,n:int)->Array:
    var out:=[]
    for i in n:out.append(clampi(a[i],0,3) if a is Array and a.size()>i and a[i] is int else 0)
    return out

func slot(id:int)->int:
    var n=data.slot.get(id,0)
    return clampi(n,0,2) if n is int else 0

func preset(id:int,which:=-1)->Dictionary:
    var n:=slot(id) if which<0 else which
    var key:=str(id)+"/"+str(n)
    var cfg=data.presets.get(key)
    var result:=DEFAULT.duplicate()
    if n==1:
        result.tanks=1
        result.hardpoints=3
        result.fab=1
    elif n==2:
        result.fuel=1
        result.fab=2
        result.hardpoints=5
    if cfg is Dictionary:
        for k in LIMITS:
            if cfg.get(k) is int:result[k]=clampi(cfg[k],0,LIMITS[k])
        # A hole in the catalogue must not turn into a different item on read.
        var rid=cfg.get("round_id",0)
        if rid is int and Stores.allowed(id,rid):result.round_id=rid
    if not Fleet.jet(id):
        result.tanks=0
        result.hardpoints=0
        result.seek=0
        result.visor=0
    if result.tanks and result.hardpoints&4:result.hardpoints &= 3
    if not cfg is Dictionary or result!=cfg:data.presets[key]=result
    return data.presets[key]

func set_slot(id:int,n:int):
    data.slot[id]=clampi(n,0,2)

func modules(id:int)->Array:
    if data.mods.get(id) is not Array or data.mods[id].size()!=4:
        data.mods[id]=[0,0,0,0]
    else:data.mods[id]=_levels(data.mods[id],4)
    return data.mods[id]

func branch(id:int)->int:
    for i in TREE.size():
        if id in TREE[i]:return i
    return 0

func research_value(row:int)->int:
    var v=data.research.get(row,0)
    return clampi(v,0,99999999) if v is int else 0

func price(id:int)->int:
    # Old purchases never become locked. Research unlocks discounted licences.
    var b:=branch(id)
    var tier:int=TREE[b].find(id)
    if tier<0:return Fleet.PRICE
    return Fleet.PRICE-(2500 if research_value(b)>=gate(id) else 0)

func gate(id:int)->int:
    return maxi(1,TREE[branch(id)].find(id))*140

func award_research(g,win:bool):
    if g.demo_id>=0 or g.clock<15. and not win:return
    var b:=branch(g.vehicle_id())
    var pts:=mini(180,int(g.clock/8.)+g.score*5+(40 if win else 0))
    data.research[b]=research_value(b)+pts

func upgrade(g,crew:bool,i:int)->String:
    if g.phase!="menu" or g.demo_id>=0:return "Доступно в ангаре"
    var id:int=g.vehicle_id()
    var row:Array=data.skills if crew else modules(id)
    if i<0 or i>=row.size():return "Выбери улучшение"
    var old:int=row[i]
    if old>=3:return "Достигнут максимальный уровень"
    var price_g:int=(SKILL_COST if crew else COST)[old]
    if not crew and old>0 and research_value(branch(id))<old*90:return "Нужно ещё %d очков ветки"%(old*90-research_value(branch(id)))
    if g.gold<price_g:return "Не хватает %d G"%(price_g-g.gold)
    var prev:Array=g.service.ledger.duplicate(true)
    row[i]+=1
    g.gold-=price_g
    g.career._entry((SKILLS if crew else MODULES)[i],-price_g)
    if g.save_state()==OK:return "Уровень %d   /   −%d G"%[row[i],price_g]
    row[i]=old
    g.gold+=price_g
    g.service.ledger=prev
    return "Изменения не сохранены"

func begin(g):
    airframe=g.vehicle_id()
    current=scenario.duplicate(true)
    scenario.clear()
    active=preset(airframe).duplicate(true)
    active.mods=modules(airframe).duplicate()
    active.skills=data.skills.duplicate()
    active.view=data.strict
    active.point=data.steer==1
    if g.demo_id>=0:
        active.view=0
        active.point=false
        active.mods=[0,0,0,0]
    active.realism=0 if g.demo_id>=0 else data.realism
    if active.realism==2:
        active.view=maxi(1,active.view)
        active.point=false
    active.wear=data.wear or active.realism>0
    active.external=active.tanks!=0 and not g.range_mode
    pending_sector=-1

static func count_slots(mask:int)->int:
    return 2*((mask&1)+((mask>>1)&1)+((mask>>2)&1))
