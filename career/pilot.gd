extends RefCounted
## Local progress only. Cosmetics are account-wide unlocks, with independent
## aircraft presets. All G rewards are claimed explicitly, never at launch.
const RANKS:=[["Курсант",0],["Пилот",100],["Ведущий",300],["Инструктор",600],["Испытатель",1000],["Мастер",1500],["Ас",2200],["Легенда",3200]]
# Name, base, trim, pattern, G price (-1 = season item).
const PAINT:=[
    ["Заводская","8093a7","c7d7e8",0,0],["Сапфир","194b87","8ce7fc",1,0],
    ["Киноварь","b42633","fff3cc",2,120],["Полярная","b7d9de","27516d",3,150],
    ["Медная","414756","ff8838",1,175],["Малахит","0e6761","eaf6bb",2,240],
    ["Фиалка","704592","ffc5c8",3,-1],["Победная","1a222f","edb855",4,-1]]
const BANNERS:=[
    ["Плато","143249","8dd9fa",0],["Дюны","442821","fbb96a",0],
    ["Север","163f41","84dace",85],["Неон","402559","eeadf2",120],
    ["Восход","491d2a","fd9b83",140],["Зенит","1e202b","ecc067",-1]]
const EMBLEMS:=[["Крылья",0],["Компас",0],["Стрела",60],["Орбита",90],["Звезда",140],["Венок",-1]]
const CATALOG:=[PAINT,BANNERS,EMBLEMS]
# Track 01 has no deadline. Prices and progress never use real currency.
const REWARDS:=[
    ["100 G",100],["150 G",150],["Венок",0,2,5],["200 G",200],["Фиалка",0,0,6],
    ["250 G",250],["Зенит",0,1,5],["300 G",300],["400 G",400],["Победная",0,0,7]]
const GOALS:=[
    ["Пролетите 15 км",15],["Минута в воздухе",60],["Совершите посадку",1],
    ["Две бочки",2],["Наберите 4 200 м над рельефом",4200],["Выполните петлю",1],
    ["Ночью пролетите 5 км",5],["По 1 км на двух бортах",2],["10 км в осадках",10],
    ["По 1 км в 4 регионах",4],["Пять минут в воздухе",300],["Три посадки",3],
    ["Пролетите 120 км",120],["Пять бочек",5],["Две победы",2],
    ["Налетайте по 1 км на трёх бортах",3],["Петля и бочка за один вылет",1],["Два рейса по 25 км",2]]
const Fleet=preload("res://fleet/catalog.gd")
const NAMES:=Fleet.NAMES
const METRICS:=["m","s","n","land","best","speed","alt","wins","loops","rolls"]
const WEATHER:=preload("res://weather/scenarios.gd").NAMES
const REGIONS:=preload("res://maps/registry.gd").NAMES
var _last:Dictionary
var _service:Dictionary

func _safe(v,max_value:=1000000000)->int:
    return clampi(int(v),0,max_value) if (v is int or v is float) and is_finite(v) else 0

func _restore_list(key:String,count:int,initial:Array):
    var saved=_service.get(key,[])
    var fresh:=initial.duplicate()
    if saved is Array:
        for i in saved:
            if i is int and i>=0 and i<count and i not in fresh:fresh.append(i)
    _service[key]=fresh

# Keep the three original workshop/backup slots intact. Every additional
# model has its own statistics keyed by the stable catalogue ID.
static func stats(service:Dictionary,id:int)->Dictionary:
    return service.fleet[id] if id<3 else service.airframes[id]

func _prepare_stats(slot:Dictionary):
    for key in METRICS:
        slot[key]=_safe(slot.get(key))
    slot.dust=clampf(slot.get("dust",0.),0.,1.) if slot.get("dust") is float and is_finite(slot.dust) else 0.
    if slot.get("first") is not String:slot.erase("first")

func setup(g):
    _service=g.service
    var d:=_service
    if d.get("serial") is not String or not d.serial.is_valid_int() or d.serial.length()!=10 or int(d.serial)<1000000000:
        var bytes:=Crypto.new().generate_random_bytes(8)
        d.serial=str(1000000000+(bytes.decode_u64(0)&0x7fffffffffffffff)%9000000000)
    _last=g.records.recent.front() if not g.records.recent.is_empty() else {}
    for which in 3:
        _restore_list("owned"+str(which),CATALOG[which].size(),[0,1])
    _restore_list("collected",10,[])
    _restore_list("atlas",5,[])
    _restore_list("skies",10,[])
    for k in ["banner","emblem","stars","sorties","chain","longest","streak","returns"]:
        d[k]=_safe(d.get(k,0))
    for k in ["day","week","visit"]:
        if d.get(k) is not int:d[k]=-1
    for k in ["board","progress","redeemed","history","zones"]:
        if d.get(k) is not Dictionary:d[k]={}
    for k in d.progress:
        d.progress[k]=maxf(0.,d.progress[k]) if d.progress[k] is float and is_finite(d.progress[k]) else _safe(d.progress[k])
    if not owns(1,d.banner):d.banner=0
    if not owns(2,d.emblem):d.emblem=0
    var fleet=d.get("fleet",[])
    d.fleet=[]
    for k in 3:
        var slot:Dictionary=fleet[k] if fleet is Array and k<fleet.size() and fleet[k] is Dictionary else {}
        _prepare_stats(slot)
        for key in ["skin","number","polish"]:
            slot[key]=_safe(slot.get(key))
        if not owns(0,slot.skin):slot.skin=0
        slot.number=clampi(slot.number,0,99)
        slot.polish=clampi(slot.polish,0,2)
        if slot.get("looks") is not Dictionary:slot.looks={}
        slot.preset=_safe(slot.get("preset"),3)
        if not slot.looks.has(slot.preset):
            slot.looks[slot.preset]={"skin":slot.skin,"number":slot.number,"polish":slot.polish}
        d.fleet.append(slot)
    var extras:Dictionary=d.airframes if d.get("airframes") is Dictionary else {}
    d.airframes={}
    for id in range(3,Fleet.COUNT):
        var slot:Dictionary=extras[id] if extras.get(id) is Dictionary else {}
        _prepare_stats(slot)
        slot.number=_safe(slot.get("number"),99)
        if Fleet.flanker(id):
            slot.skin=_safe(slot.get("skin"))
            if not owns(0,slot.skin):slot.skin=0
        d.airframes[id]=slot
    if d.get("pins") is not Array or d.pins.size()!=3:d.pins=[-1,-1,-1]
    var awards:Array=g.records.medals()
    for i in 3:
        var n=d.pins[i]
        if n is not int or n<0 or n>=awards.size() or not awards[n].earned:d.pins[i]=-1
    if d.get("ledger") is not Array:d.ledger=[]
    d.ledger=d.ledger.filter(func(x):return x is String).slice(0,20)
    refresh()

func rank_index(xp:int)->int:
    for i in range(RANKS.size()-1,0,-1):
        if xp>=RANKS[i][1]:return i
    return 0

func refresh(day:int=int(Time.get_unix_time_from_system()/86400.)):
    var d:=_service
    # Unix epoch was Thursday. Weeks start Monday, UTC. Do not rewind on clock changes.
    var week:=floori((day+3.)/7.)
    for period in 2:
        var key:String=["day","week"][period]
        var stamp:int=[day,week][period]
        if d[key]>=stamp and _valid_board(period):continue
        d[key]=stamp
        for n in 3:
            var i:=period*3+n
            d.board[i]=9*period+n*3+posmod(stamp*(1+n%2)+n,3)
            d.redeemed.erase(i)
            d.progress[i]=0
    for i in 6:
        if not d.progress.has(i):d.progress[i]=0

func _valid_board(period:int)->bool:
    for n in 3:
        var index:int=_service.board.get(period*3+n,-1) if _service.board.get(period*3+n) is int else -1
        if index<9*period+n*3 or index>=9*period+n*3+3:return false
    return true

func owns(category:int,index:int)->bool:
    return index in _service["owned"+str(category)]

func _entry(title:String,amount:int):
    var date:=Time.get_date_dict_from_system()
    _service.ledger.push_front("%02d.%02d    %s    %+d G"%[date.day,date.month,title,amount])
    if _service.ledger.size()>20:_service.ledger.resize(20)

func buy(g,category:int,index:int)->bool:
    if category<0 or category>=3 or index<0 or index>=CATALOG[category].size():return false
    if owns(category,index):return true
    var price:int=CATALOG[category][index].back()
    if price<0 or price>g.gold:return false
    _service["owned"+str(category)].append(index)
    g.gold-=price
    _entry(CATALOG[category][index][0],-price)
    return true

func dress(g,category:int,index:int)->bool:
    if category<1 or category>2 or not buy(g,category,index):return false
    _service["banner" if category==1 else "emblem"]=index
    g.save_state()
    return true

func apply_fit(g,k:int,skin:int,number:int,polish:int,all_planes:=false,selected:=-1,style_data:Dictionary={})->bool:
    if selected>3 or k<0 or k>=3 or number<0 or number>99 or polish<0 or polish>2:return false
    if not buy(g,0,skin):return false
    for i in 3:
        if not all_planes and i!=k:continue
        var item:Dictionary=_service.fleet[i]
        item.skin=skin
        item.number=number
        item.polish=polish
        if selected>=0:item.preset=selected
        var style:Dictionary=style_data.duplicate(true) if selected>=0 else item.looks.get(item.preset,{})
        style.merge({"skin":skin,"number":number,"polish":polish},true)
        item.looks[item.preset]=style
    g.save_state()
    return true

func preview(model,skin:int,number:int,polish:int):
    var swatch:Array=PAINT[skin]
    model.custom_paint(Color(swatch[1]),Color(swatch[2]),swatch[3],number,polish)

func decorate(g,model):
    if not is_instance_valid(model) or not model.has_method("custom_paint") or not g.service.has("fleet"):return
    if model.get("model_id")!=null and Fleet.flanker(model.model_id):
        var jet:Dictionary=g.service.airframes[model.model_id]
        preview(model,jet.skin,jet.number,0)
        model.personalization({},g.callsign,g.service.emblem,jet.dust)
        return
    var item:Dictionary=g.service.fleet[model._kind]
    preview(model,item.skin,item.number,item.polish)
    if model.has_method("personalization"):
        model.personalization(item.looks.get(item.preset,{}),g.callsign,g.service.emblem,item.dust)

func finish(g,win:bool):
    # records.finish() appends only flights with airtime. The identity guard
    # skips taxi cancellations and protects the last flight from double credit.
    if g.records.recent.is_empty():return
    var f:Dictionary=g.records.recent[0]
    if is_same(_last,f):return
    _last=f
    refresh()
    var d:=_service
    if f.seconds<1.:return
    var k:int=f.get("airframe",f.kind)
    var slot:=stats(d,k)
    _journal(g,f,win,slot,k)
    slot.n+=1
    slot.s+=roundi(f.seconds)
    slot.m+=roundi(f.distance)
    slot.speed=maxi(slot.speed,roundi(f.max_speed))
    slot.alt=maxi(slot.alt,roundi(f.max_altitude))
    slot.best=maxi(slot.best,roundi(f.distance))
    slot.land+=f.landings
    slot.loops+=f.loops
    slot.rolls+=f.rolls
    if win:slot.wins+=1
    if f.distance>=1000.:
        if g.region not in d.atlas:d.atlas.append(g.region)
        if g.weather not in d.skies:d.skies.append(g.weather)
        d.sorties+=1
        if d.day>d.visit:
            d.streak=d.streak+1 if d.visit==d.day-1 else 1
            d.visit=d.day
            d.longest=maxi(d.longest,d.streak)
    d.chain=d.chain+1 if f.landings>0 and not g.player.crashed else 0
    d.returns=maxi(d.chain,d.returns)
    d.stars+=mini(55,floori(f.distance/1500.))+mini(30,f.landings*10)+(15 if win else 0)
    var km:float=f.distance/1000.
    for i in 6:
        var id:int=d.board[i]
        var v:float=d.progress[i]
        match id:
            0,12:v+=km
            1,10:v+=f.seconds
            2,11:v+=f.landings
            3,13:v+=f.rolls
            4:v=maxf(v,f.max_altitude)
            5:v+=f.loops
            6:if g.weather==3:v+=km
            7,9,15:
                if km>=1.:v=int(v)|(1<<(g.region if id==9 else k))
            8:if g.weather in [6,7,8]:v+=km
            14:if win:v+=1.
            16:if f.loops>0 and f.rolls>0:v+=1.
            17:if km>=25.:v+=1.
        d.progress[i]=v

func amount(i:int)->float:
    var v:float=_service.progress[i]
    if _service.board[i] not in [7,9,15]:return v
    var count:=0
    for j in (REGIONS.size() if _service.board[i]==9 else Fleet.COUNT):count+=(int(v)>>j)&1
    return count

func ready(i:int)->bool:
    return not _service.redeemed.has(i) and amount(i)>=GOALS[_service.board[i]][1]

func claim(g,i:int)->bool:
    if i<0 or i>=6:return false
    refresh()
    if not ready(i):return false
    var cash:=75 if i<3 else 200
    _service.redeemed[i]=true
    _service.stars+=30 if i<3 else 80
    g.gold+=cash
    _entry(GOALS[_service.board[i]][0],cash)
    g.save_state()
    return true

func season(g,i:int)->bool:
    var d:=_service
    if i<0 or i>=10 or i in d.collected or d.stars<(i+1)*100:return false
    var row:Array=REWARDS[i]
    if row[1]>0:
        g.gold+=row[1]
        _entry("Сезон 01 • %02d"%(i+1),row[1])
    else:
        d["owned"+str(row[2])].append(row[3])
    d.collected.append(i)
    g.save_state()
    return true

func _journal(g,f:Dictionary,win:bool,slot:Dictionary,id:int):
    var today:=int(Time.get_unix_time_from_system()/86400.)
    var date:=Time.get_date_string_from_unix_time(today*86400)
    if not slot.has("first"):slot.first=date
    var day:Dictionary=_service.history.get(date,{})
    var k:=str(id)
    var add:={"flights":1,"wins":int(win),"sec":roundi(f.seconds),"land":f.landings,"m":roundi(f.distance)}
    add["s"+k]=roundi(f.seconds)
    add["n"+k]=1
    for field in add:day[field]=day.get(field,0)+add[field]
    day.last=NAMES[id]+"  /  "+REGIONS[g.region]
    _service.history[date]=day
    var target=_service.get("personal")
    if target is Dictionary and today<=target.get("deadline",-1):
        target.air=target.get("air",0)+f.seconds
        target.landed=target.get("landed",0)+f.landings
        target.achieved=target.air>=target.min*60. and target.landed>=target.land
