extends SceneTree
# In-memory pilot.cfg round-trip, including integer dictionary keys.
const Career=preload("res://career/pilot.gd")
const Hangar=preload("res://career/hangar.gd")
const Model=preload("res://planes/aircraft.gd")
var checks:=0
var failures:=0
class Game extends RefCounted:
    var service:Dictionary={}
    var records=preload("res://flight/records.gd").new()
    var career=Career.new()
    var kind:=0
    var weather:=0
    var region:=0
    var gold:=0
    var xp:=0
    var quality:=1
    var sound
    var player={"crashed":false}
    var callsign:="Сокол"
    var saved:=""
    func save_state():
        var conf:=ConfigFile.new()
        conf.set_value("pilot","service",service)
        conf.set_value("pilot","gold",gold)
        records.write(conf)
        saved=conf.encode_to_text()
    func restore(s:String):
        var conf:=ConfigFile.new()
        conf.parse(s)
        service=conf.get_value("pilot","service",{})
        gold=conf.get_value("pilot","gold",0)
        records.read(conf)
        career.setup(self)
    func fly(k:int,t:int=80,metres:int=30000):
        region=k%5
        weather=[3,6,0,1,7,5,4,8,2,9][k%10]
        kind=k%3
        records.begin(kind)
        var row:Dictionary=records._flight
        row.seconds=t
        row.distance=metres
        row.max_speed=410.
        row.max_altitude=4880.
        row.landings=1
        row.rolls=2
        row.loops=1
        records.finish(0,true)
        career.finish(self,true)

func expect(ok:bool,what:String):
    checks+=1
    if not ok:
        push_error(what)
        failures+=1

func _initialize():call_deferred("_start")

func _career():
    var g:=Game.new()
    g.career.setup(g)
    var d:=g.service
    var c=g.career
    expect(d.serial.length()==10 and int(d.serial)>0,"local serial")
    var other:=Game.new()
    other.career.setup(other)
    expect(d.serial!=other.service.serial,"different offline pilots")
    for n in Career.RANKS.size():expect(c.rank_index(Career.RANKS[n][1])==n,"rank thresholds")
    expect(not c.apply_fit(g,0,2,33,1),"no overspending")
    g.gold=120
    expect(not c.apply_fit(g,0,7,33,1),"season-only paint")
    expect(c.apply_fit(g,0,2,33,1) and g.gold==0 and d.fleet[1].skin==0,"pay once + isolation")
    expect(c.apply_fit(g,1,2,98,1,true) and g.gold==0 and d.fleet[2].number==98,"fleet licence")
    expect(not c.apply_fit(g,2,2,132,1) and not c.apply_fit(g,2,2,32,8),"invalid inputs")
    expect(not c.season(g,1) and not c.claim(g,0),"no unearned rewards")
    for k in 10:g.fly(k)
    expect(d.atlas.size()==5 and d.skies.size()==10,"passport")
    expect(d.chain==10 and d.returns==10 and d.streak==1,"streaks")
    expect(d.stars==450 and d.sorties==10 and d.fleet[0].s==320 and d.fleet[0].m==120000,"payout and metrics")
    expect(d.fleet[1].loops==3 and d.fleet[1].rolls==6 and d.fleet[1].best==30000,"manoeuvres")
    g.career.finish(g,false)
    expect(d.stars==450 and d.sorties==10,"duplicate credit guard")
    for i in 6:
        expect(c.claim(g,i) and not c.claim(g,i),"single daily/weekly reward")
    expect(d.stars==780 and g.gold==825,"claim amounts")
    for i in 5:g.fly(i)
    for i in 10:
        expect(c.season(g,i) and not c.season(g,i),"season unlock "+str(i))
    expect(g.gold==2225 and c.owns(0,7) and c.owns(2,5) and c.owns(1,5),"cash and exclusive unlocks")
    expect(c.dress(g,1,3) and c.dress(g,2,3) and g.gold==2015,"banner + patch")
    expect(d.ledger.size()==15,"last debits and credits")
    g.save_state()
    other.restore(g.saved)
    other.career.finish(other,false)
    expect(other.service.serial==d.serial and other.service.stars==d.stars,"restore and taxi guard")
    expect(other.service.fleet[1].number==98 and other.service.ledger==d.ledger,"preset and wallet persist")
    expect(not other.career.claim(other,5) and not other.career.season(other,9),"reload pays nothing twice")
    var today:int=d.day
    c.refresh(today-1)
    expect(d.redeemed.size()==6,"offline clock backwards")
    c.refresh(today+1)
    expect(not d.redeemed.has(0),"change of day")
    c.refresh(today+7)
    expect(d.redeemed.is_empty(),"change of week")
    g.fly(6)
    expect(d.streak==1 and d.longest==1,"streak interrupted")
    g.service={"serial":-1,"board":[8],"fleet":[true,{"skin":27,"number":300}],"owned0":[7,-2,7,"oops"],"skies":[""],"progress":{1:INF}}
    g.career.setup(g)
    expect(g.service.serial.length()==10 and g.service.fleet[1].skin==0 and g.service.fleet[1].number==99 and g.service.owned0==[0,1,7],"invalid partial saves repaired")

func _tasks():
    var g:=Game.new()
    g.career.setup(g)
    var d:=g.service
    var seen:={}
    var start:int=d.day
    for day in 22:
        g.career.refresh(start+day)
        for k in 5:g.fly(k)
        for n in 6:
            var goal:int=d.board[n]
            if seen.has(goal):continue
            seen[goal]=true
            expect(g.career.ready(n),"objective "+str(goal))
    expect(seen.size()==18,"18 objectives rotate")
    print("[Hangar] checked objectives ",seen.keys())

func _showroom():
    var g:=Game.new()
    g.career.setup(g)
    g.gold=800
    var panel=Hangar.new()
    panel.game=g
    root.add_child(panel)
    await process_frame
    panel._action("category/2")
    panel._action("select/4")
    panel._action("save")
    expect(panel._confirm and g.gold==800,"purchase confirmation")
    panel.back()
    expect(not panel._confirm and g.service.emblem==0,"cancel without billing")
    panel._action("tab/1")
    panel._action("paint/2")
    panel._action("number/10")
    panel._action("number/1")
    panel._action("finish")
    expect(g.gold==800 and g.service.fleet[0].skin==0,"preview independent of save")
    panel._action("batch")
    panel._action("save")
    panel._action("save")
    expect(g.gold==680 and g.service.fleet[1].skin==2,"bulk purchase")
    var b=panel.bay
    for k in 3:
        var m=Model.new()
        root.add_child(m)
        m.setup(k)
        g.career.decorate(g,m)
        for grade in [0,2,3,1]:
            m.set_quality(grade)
            var mat:ShaderMaterial=m._paint
            expect(mat.get_shader_parameter("pattern")==2 and mat.get_shader_parameter("finish_type")==1 and mat.get_shader_parameter("registration") and mat.get_shader_parameter("marking").get_width()==128,"quality switch "+str(grade))
        m.free()
        for i in 6:
            b.set_view(i)
            b.rotate_by(Vector2(10,20))
            b.zoom(.94)
            expect(b._camera.transform.is_finite() and b._camera.position.y>0.,"safe camera")
        panel._action("plane/1")
    panel._action("camera")
    panel._action("spin")
    panel._action("demo")
    b._process(.56)
    expect(b.moving and b.orbit and b.aircraft._parts["AileronL"].basis!=Basis.IDENTITY,"animation test")
    panel._action("light")
    expect(b.light==1,"sunset")
    panel._action("crew")
    expect(not b.crew.visible,"hide crew")
    panel._action("full")
    panel.back()
    expect(not panel._full and not panel.is_queued_for_deletion(),"back from fullscreen")
    for i in [2,3,4,0]:
        panel._action("tab/"+str(i))
        await process_frame
        expect(panel.page==i,"tab "+str(i))
    panel.back()
    await process_frame
    expect(not is_instance_valid(panel) and not is_instance_valid(b),"release workshop and viewport")

func _start():
    _career()
    _tasks()
    await _showroom()
    print("[Hangar] ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
