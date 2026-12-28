extends Node3D
## Island landing challenge. One static mesh at the same origin as the
## surface sampler and the moving map. The visible cables and scoring line
## are built from the same interval.
const Kit=preload("res://cockpit/shell.gd")
const PLAN:=Vector3(-24600.,5.,1500.)
const DECK:=Vector2(29.,178.)
const STRIP:=-6.5
const WIRES:=Vector2(39.,117.)
const WHITE:=Color("e5e3d7")
const YELLOW:=Color("efb94d")
const PAINT:=Color("727e87")
const SHADE:=Color("3c464f")
const BLUE:=Color("1c303c")
const ORANGE:=Color("c75b37")
const Y:=Vector3.UP
const Z:=Vector3.BACK
var game
var completed:=false
var landing:=false
var previous:=0.
var _stop:=0.
var _touchdown:=false
var _hold:=0.

static func on_deck(p:Vector3)->bool:
    return absf(p.x-PLAN.x)<DECK.x and absf(p.z-PLAN.z)<DECK.y

func setup(g):
    game=g
    position=PLAN
    var kit=Kit.new()
    kit.box(Vector3(0.,-2.22,0.),Vector3(DECK.x*2.,4.44,DECK.y*2.),SHADE)
    kit.box(Vector3(0.,-11.,3.),Vector3(45.,15.2,331.),Color("4b5967"))
    kit.box(Vector3(0.,-14.,2.),Vector3(45.2,1.44,331.1),ORANGE)
    for s in [-1.,1.]:
        kit.quad(Vector3(22.5*s,-17.,-161.),Vector3(22.5*s,-4.,-161.),Vector3(0.,-4.,-178.),Vector3(0.,-16.,-175.),SHADE)
        kit.beam(Vector3(27.*s,.05,-173.),Vector3(27.*s,.05,172.),.35,.04,YELLOW)
        for i in 24:
            var z:float=-165.+i*14.15
            kit.box(Vector3(28.1*s,-2.62,z),Vector3(3.21,1.03,8.48),PAINT)
            kit.box(Vector3(29.*s,-1.7,z),Vector3(.34,.44,.47),YELLOW)
            kit.box(Vector3(22.6*s,-7.41,z),Vector3(.16,.88,6.45),BLUE)
        kit.box(Vector3(STRIP+s*12.,.014,0.),Vector3(.37,.036,338.),WHITE)
        kit.box(Vector3(STRIP+s*11.,.014,0.),Vector3(.27,.036,338.),YELLOW)
        for n in 19:kit.box(Vector3(STRIP+13.*s,.086,162.-n*18.),Vector3(.55,.17,1.82),Color("c0ffe0"))
        for n in 4:kit.box(Vector3(STRIP+s*(2.44+n*1.83),.05,153.),Vector3(.65,.04,13.),WHITE)
    for n in 21:
        kit.box(Vector3(STRIP,.032,166.-n*16.4),Vector3(.7,.042,10.),YELLOW)
    for n in 4:
        kit.box(Vector3(STRIP,.069,lerpf(WIRES.x,WIRES.y,float(n)/3.)),Vector3(27.,.123,.192),BLUE)
    kit.box(Vector3(18.,-1.,-10.),Vector3(13.46,7.,49.),SHADE)
    for n in 4:
        var y:=3.6+n*4.12
        kit.box(Vector3(18.,y,-9.),Vector3(11.25,4.2,36.-n*3.4),PAINT)
        kit.box(Vector3(18.,y+1.18,-9.),Vector3(11.62,1.32,36.4-n*3.4),BLUE)
        kit.box(Vector3(18.,y+2.01,-9.),Vector3(12.07,.23,37.-n*3.4),SHADE)
    for n in 7:
        var origin:=Vector3(17.,18.,4.-n*4.4)
        kit.tube(origin,origin+Y*(11.+n%3*3.),.46,.136,PAINT)
        kit.box(origin+Y*(10.+n%3*3.),Vector3(6.,.4,.61),SHADE)
    for n in 2:
        var at:=Vector3(18.,21.12,2.-n*18.)
        kit.ellipsoid(at,Vector3.ONE*2.7,WHITE,Basis.IDENTITY,14)
    for n in 8:
        var c:=Vector3(16.,.13,150.-n*15.)
        kit.beam(c-Vector3(6.,0.,5.),c+Vector3(6.,0.,5.),.48,.06,ORANGE)
    var mat:=StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo=true
    mat.vertex_color_is_srgb=true
    mat.cull_mode=BaseMaterial3D.CULL_DISABLED
    kit.finished(self,"Deck",mat)
    var p=g.player
    p.air_start(g.kind,PLAN+Vector3(STRIP,191.,3350.),0.)
    g.gear_down=true
    g.flap_down=true
    p.flap=1.
    p.gear=1.
    p.speed=77.
    p.engine=.36
    p.velocity=Vector3(0.,-4.,-77.)
    g.phase="flight"
    g.altitude=208.
    g.throttle=.36
    g.last_air=true
    previous=3350.
    g._say("Палуба   /   выпусти гак, держи осевую")

func tick(dt:float,rig):
    if completed:return
    var p=game.player
    var v:Vector3=p.position-PLAN
    if v.x>10.9 and v.x<25.5 and v.z>-34. and v.z<14. and v.y<20.:
        game._finish("Касание надстройки")
        return
    if not p.airborne and on_deck(p.position):
        if not landing:
            _touchdown=rig.hook_down and rig.model.hook and rig.model.hook.rotation.x>.5
            landing=true
        if _touchdown and rig.hook_down and v.z<=WIRES.y and previous>=WIRES.x and absf(v.x-STRIP)<13.4 and p.velocity.z<-.5:
            if not rig.hooked:game._say("Гак поймал трос   /   тяга 0%")
            rig.hooked=true
        if rig.hooked and p.speed<1.:
            _stop+=dt
            if _stop>1.3:
                completed=true
                game.score+=1
                game._finish("Посадка на авианосец",true)
        if not rig.hooked and v.z<WIRES.x and not _hold:
            game._say("Тросы пройдены   /   уходи на второй круг")
            _hold=1.
    else:
        _hold=0.
        _stop=0.
        landing=false
        rig.hooked=false
    previous=v.z
