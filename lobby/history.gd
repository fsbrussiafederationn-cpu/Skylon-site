extends RefCounted
## A page in the hangar, sharing its viewport, controls and saved livery.
const History=preload("res://sortie/service_history.gd")
const Tags=preload("res://lobby/patches.gd")
const Panels=preload("res://sortie/spars.gd")
const Fleet=preload("res://fleet/catalog.gd")
const SHADE:=Color("0a141f")
const SKY:=Color("a3cfea")
const LINE:=Color("2a3c4c")
const ALIGN:=HORIZONTAL_ALIGNMENT_CENTER
const VISIBLE:=4
var decal:=Tags.new()
var record:Dictionary={}
var first:=0
var index:=0
var near:=false
var elevation:=.56
var saved_yaw:=0.

func open(s):
    record=History.entry(s.game,s.game.vehicle_id())
    s.panel="maintenance"
    index=0
    first=0
    near=false
    saved_yaw=s.yaw
    s.yaw=-.69
    elevation=.56
    s._paint_requested=true

func close(s):
    s.panel="hangar"
    s.yaw=saved_yaw
    s._paint_requested=true

func pose(s):
    var id:int=s.game.vehicle_id()
    if near and decal.marks.has(index):
        var m:MeshInstance3D=decal.marks[index]
        var r:=m.global_basis.orthonormalized()
        var at:=m.global_position
        var distance:=maxf(1.,m.global_basis.x.length()*3.05)
        var up:Vector3=r.y
        var axis:=r.z.rotated(r.y,s.yaw)
        var angle:=clampf(elevation,.35,1.48)
        s.orbit.position=at+(up*sin(angle)+axis*cos(angle))*distance
        s.orbit.look_at(at,up)
        return
    var focus:=Vector3.UP*float(Fleet.HEIGHT[id])*.475
    var span:=maxf(float(Fleet.SPAN[id]),float(Fleet.LENGTH[id]))
    var dist:float=span*(1.9+minf(1.3,elevation)*.96)+Fleet.HEIGHT[id]*.53
    var eye:=Vector3(cos(s.yaw),elevation,sin(s.yaw)).normalized()
    s.orbit.position=focus+eye*dist
    s.orbit.look_at(focus)

func _reset(s):
    near=false
    s.yaw=-.69
    elevation=.56

func action(s,k:String):
    if k=="back":
        close(s)
    elif k=="stamps":
        s.game.sortie.data.patches=not s.game.sortie.data.patches
        decal.update(s.game,s.display_plane)
        if not s.game.sortie.data.patches:_reset(s)
        s.game.save_state()
    elif k=="inspect" and decal.marks.has(index):
        if near:_reset(s)
        else:
            near=true
            s.yaw=0.
            elevation=1.27
    elif k in ["next","prev"]:
        first=clampi(first+(VISIBLE if k=="next" else -VISIBLE),0,(record.list.size()-1)/VISIBLE*VISIBLE)
        index=first
        _reset(s)
    elif k.begins_with("row"):
        index=clampi(k.substr(3).to_int(),0,record.list.size()-1)
        _reset(s)
    s._paint_requested=true

func _note(e:Dictionary)->String:
    if e.mask==0:return "Аварийный заход" if e.landings else "Обслуживание"
    var parts:=[]
    for i in [2,3,0,1,6,8,9,10,12,4,5,7,11,13,14,15]:
        if not (e.mask & (1<<i)):continue
        parts.append(Panels.LABELS[i])
    return parts[0]+("  +%d"%(parts.size()-1) if parts.size()>1 else "")

func draw(s):
    var x:float=s.left+20.
    var w:float=s.right-x-20.
    var rhs:float=clampf(w*.39,388.,576.)
    var split:=x+w-rhs
    var bh:float=s.h-20.
    var rect:=Rect2(x,89.,split-x-16.,bh-156.)
    var lines:Array=record.list
    s.draw_rect(Rect2(Vector2.ZERO,s.size),Color("070e17"))
    s.fade(Rect2(0,0,s.w,72),Color("172537"),Color("0c1724"))
    s._keycap(Rect2(x,12,128,48),"back","В АНГАР",false,17)
    s.txt(x+150.,46.,"ЖУРНАЛ БОРТА",26,s.WHITE,825)
    s.txt(split,45.,s.game.vehicle_name(),27,s.GOLD,800,true,rhs-6,HORIZONTAL_ALIGNMENT_RIGHT)
    s.draw_rect(rect,SHADE)
    s.fade(rect,Color("162b40"),Color("080e16"))
    var mid:=rect.get_center()
    for i in 12:
        var a:=rect.position.x+rect.size.x*(i+.5)/12.
        s.draw_line(Vector2(a,rect.position.y),Vector2(a,rect.end.y),Color("7090a410"))
    if not near:
        s.draw_arc(mid,minf(rect.size.y*.422,rect.size.x*.284),0.,TAU,92,LINE,1.,true)
        s.draw_line(Vector2(x,mid.y),Vector2(rect.end.x,mid.y),LINE,1.)
    # Crop instead of stretching the shared 1080:460 image.
    var crop:=Rect2(Vector2.ZERO,Vector2(s.stage.size))
    var factor:=minf(crop.size.x/rect.size.x,crop.size.y/rect.size.y)
    crop.size=rect.size*factor
    crop.position=(Vector2(s.stage.size)-crop.size)*.5
    s.draw_texture_rect_region(s.stage.get_texture(),rect,crop)
    s.fade(Rect2(x,rect.end.y-80.,rect.size.x,80.),Color("070f1700"),Color("070f17ed"))
    s.draw_rect(rect,LINE,false,1.)
    var subtitle:="Проведи по модели для осмотра"
    if not lines.is_empty():subtitle=_note(lines[index])+"   /   "+History.local_date(lines[index].date)
    s.txt(x+18.,rect.end.y-20.,subtitle,18,s.WHITE,600,false,rect.size.x-32.)
    var active:bool=s.game.sortie.data.patches
    var ww:=rect.size.x*.5-5.
    s._keycap(Rect2(x,bh-52.,ww,52.),"stamps","ЗАПЛАТЫ   /   "+("ВКЛ" if active else "ВЫКЛ"),active,17)
    if decal.marks.has(index):
        s._keycap(Rect2(x+ww+10.,bh-52.,ww,52.),"inspect","ВЕСЬ БОРТ" if near else "ПРИБЛИЗИТЬ",false,17)
    else:
        s.txt(x+ww+10.,bh-19.,"Последние три ремонта",16,s.SILVER,590,false,ww,ALIGN)
    var a:=rhs/3.
    var cols:=[["ВЫЛЕТЫ",record.runs],["АВАР. ПОСАДКИ",record.landings],["РЕМОНТЫ",record.repairs]]
    for i in 3:
        var px:float=split+a*i
        s.draw_rect(Rect2(px+1.,89.,a-2.,81.),Color("132231"))
        s.txt(px,125.,str(cols[i][1]),26,s.WHITE,760,false,a,ALIGN)
        s.txt(px,153.,cols[i][0],14,SKY,690,false,a,ALIGN)
    s.txt(split,207.,"ПОСАДКИ И РЕМОНТЫ",17,s.GOLD,750)
    if not lines:
        s.txt(split,bh*.57,"Нет записей",24,s.WHITE,700,false,rhs,ALIGN)
        s.txt(split,bh*.57+34.,"Здесь появится история этого борта.",17,s.SILVER,550,false,rhs,ALIGN)
        return
    var has_more:=lines.size()>VISIBLE
    var step:=minf((bh-221.-(64. if has_more else 0.))/VISIBLE,91.)
    for j in mini(lines.size()-first,VISIBLE):
        var i:=first+j
        var r:=Rect2(split,221.+step*j,rhs,step-4.)
        var e:Dictionary=lines[i]
        s.plate(r,"row"+str(i),index==i,true)
        var x1:=split+16.
        var y:=r.get_center().y
        s.txt(x1,y-4.,History.local_date(e.date),19,s.WHITE,695)
        s.txt(x1+128.,y-4.,History.Regions.NAMES[e.region],17,SKY,620)
        s.txt(split+rhs-99.,y-4.,"%02d:%02d"%[e.seconds/60,e.seconds%60],16,s.SILVER,605,false,82.,HORIZONTAL_ALIGNMENT_RIGHT)
        var text:="Аварийная посадка" if e.landings else ""
        if e.repairs>0:text+=("   /   " if e.landings else "")+"Ремонт"+("  ×%d"%e.repairs if e.repairs>1 else "")
        s.txt(x1,y+20.,text,16,s.SILVER,580)
    if has_more:
        var page:=first/VISIBLE+1
        var count:=(lines.size()-1)/VISIBLE+1
        if page>1:s._keycap(Rect2(split,bh-51.,115.,51.),"prev","НОВЕЕ",false,16)
        s.txt(split+116.,bh-19.,"%d   /   %d"%[page,count],18,s.SILVER,530,false,rhs-232.,ALIGN)
        if page<count:s._keycap(Rect2(split+rhs-115.,bh-51.,115.,51.),"next","СТАРШЕ",false,16)
