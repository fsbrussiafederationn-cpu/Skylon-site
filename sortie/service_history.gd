extends RefCounted
## Aircraft-specific service history. Only cosmetic data crosses flights.
## An entry aggregates all recoveries of this airframe in one live sortie.
const Fleet=preload("res://fleet/catalog.gd")
const Regions=preload("res://maps/registry.gd")
const CAP:=12
const MAX_TOTAL:=999999
const LIMITS:={"runs":MAX_TOTAL,"repairs":MAX_TOTAL,"landings":MAX_TOTAL}
const FIELDS:={"region":4,"repairs":999,"landings":999,"mask":65535,"seconds":86400}

static func _filter(row:Dictionary,limits:Dictionary)->Dictionary:
    var v:={}
    for key in limits:
        var n=row.get(key,0)
        v[key]=clampi(n,0,limits[key]) if n is int else 0
    return v

static func _date(key)->bool:
    if key is not String or key.length()!=10 or key[4]!="-" or key[7]!="-":return false
    return key.replace("-","").is_valid_int() and key.substr(5,2).to_int() in range(1,13) and key.right(2).to_int() in range(1,32)

static func read(saved:Dictionary)->Dictionary:
    var result:={}
    for id in Fleet.NAMES.size():
        if saved.get(id) is not Dictionary:continue
        var item:=_filter(saved[id],LIMITS)
        item.list=[]
        if saved[id].get("list") is Array:
            for e in saved[id].list:
                if item.list.size()==CAP:break
                if e is not Dictionary or not _date(e.get("date")):continue
                var clean:=_filter(e,FIELDS)
                if clean.repairs+clean.landings==0:continue
                clean.date=e.date
                item.list.append(clean)
        result[id]=item
    return result

static func entry(g,id:int)->Dictionary:
    return g.sortie.data.logbook.get(id,{"runs":0,"repairs":0,"landings":0,"list":[]})

static func local_date(stamp:String)->String:
    return stamp.right(2)+"."+stamp.substr(5,2)+"."+stamp.left(4)

static func commit(g):
    if not g.sortie.live or g.demo_id>=0 or g.recovery:return
    var live=g.sortie.live
    var b=live.logbook
    if b.logged:return
    b.logged=true
    if g.clock<1. and b.repairs+b.emergency_landings==0:return
    var id:int=g.vehicle_id()
    var record:=entry(g,id)
    record.runs=mini(MAX_TOTAL,record.runs+1)
    g.sortie.data.logbook[id]=record
    if b.repairs+b.emergency_landings==0:return
    record.repairs=mini(MAX_TOTAL,record.repairs+b.repairs)
    record.landings=mini(MAX_TOTAL,record.landings+b.emergency_landings)
    record.list.push_front({"date":Time.get_date_string_from_system(false),
        "region":clampi(g.region,0,Regions.NAMES.size()-1),"seconds":clampi(roundi(g.clock),0,86400),
        "repairs":mini(b.repairs,999),"landings":mini(b.emergency_landings,999),"mask":b.sortie_damage & 65535})
    if record.list.size()>CAP:record.list.pop_back()
