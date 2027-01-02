extends RefCounted
## The slot table follows the existing traffic array, never an instance ID.
## Project every frame for smooth camera motion, rank and format at 8 Hz.
const Fleet=preload("res://fleet/catalog.gd")
const CAP:=4
const ENTER:=3000.
const EXIT:=3200.
const ENEMY:=Color("ff9880")
const FRIEND:=Color("87d9ff")
const SHIFTS:=[Vector2(0,-1),Vector2(0,1),Vector2(1,0),Vector2(-1,0),
    Vector2(1,-1),Vector2(-1,-1),Vector2(1,1),Vector2(-1,1),
    Vector2(0,-2),Vector2(0,2),Vector2(1,-2),Vector2(-1,-2),Vector2(1,2),Vector2(-1,2)]
class Card:
    var plane:Node3D
    var rank:=INF
    var name:=""
    var info:=""
    var team:=1
    var box:=Rect2()
    var anchor:=-1
    var arrow:=Vector2.ZERO
    var point:=Vector2.ZERO
    var chosen:=false
    var sample:=Vector3.ZERO
    var age:=0.

var cards:Array[Card]=[]
var order:Array[Card]=[]
var count:=0
var _refresh:=0.
var _focus:Node3D
var avoid:=Rect2()
var cue_area:=Rect2()

func setup(traffic):
    for plane in traffic.bots:
        var c:=Card.new()
        c.plane=plane
        c.team=plane.get_meta("team",1)
        c.name=Fleet.NAMES[int(plane.get_meta("vehicle_id",plane.get_meta("kind",0)))]
        cards.append(c)
    order.resize(CAP)

func refresh(h,dt:float,focus:Node3D=null):
    if cards.is_empty():return
    _refresh-=dt
    if _refresh>0. and focus==_focus:return
    _refresh=.125
    _focus=focus
    count=0
    var at:Vector3=h.game.player.position
    var live=h.game.sortie.live if h.game.get("sortie") else null
    if live and live.cfg.realism==2:
        for card in cards:
            card.chosen=false
            card.box=Rect2()
        return
    for card in cards:
        var actor:=card.plane
        var keep:=card.chosen
        card.chosen=false
        if not actor.visible or actor.get_meta("round_hp",3)<=0:continue
        card.age=0.
        card.sample=actor.position
        if live and (live.sensors.sampled or live.cfg.realism>0):
            var contact=live.sensors.read(actor)
            if not contact:continue
            card.age=contact.age
            card.sample=contact.at
        var d:=at.distance_to(card.sample)
        if actor!=focus and d>(EXIT if keep else ENTER):continue
        card.rank=-1. if actor==focus else d-(175. if keep else 0.)
        var n:=count
        while n>0 and order[n-1].rank>card.rank:
            if n<CAP:order[n]=order[n-1]
            n-=1
        if n>=CAP:continue
        order[n]=card
        count=mini(CAP,count+1)
    for i in count:
        var card:=order[i]
        card.chosen=true
        card.team=card.plane.get_meta("team",1)
        card.info=str(card.plane.get_meta("callsign","Борт"))+"   ·   "+h._format_distance(at.distance_to(card.sample),true)
        if card.age>0.:card.info="Потерян  ·  %.1f с"%card.age
    for card in cards:
        if not card.chosen:
            card.box=Rect2()
            card.anchor=-1

func _clear(h,box:Rect2,i:int)->bool:
    if not h._clear_label(box.grow(4.)) or box.intersects(avoid):return false
    if box.intersects(cue_area) or box.intersects(h._reserved[5].grow(-8.)):return false
    for j in i:
        if order[j].box.has_area() and order[j].box.grow(6.).intersects(box):return false
    return true

func arrange(h):
    if count==0:return
    var camera:Camera3D=h.game.camera
    var scale:Vector2=h.size/Vector2(h.game.surface.size)
    var center:Vector2=h.size*.5
    var area:Rect2=h._area.grow_individual(-7.,-72.,-7.,-6.)
    var large:bool=h._option6("text",100)>110
    for i in count:
        var c:=order[i]
        var prior:=c.box
        c.box=Rect2()
        if not c.plane.visible or c.plane.get_meta("round_hp",3)<=0:continue
        var fix:=c.sample if c.age>0. else c.plane.global_position
        var rel:=camera.to_local(fix)
        var outside:=rel.z>=-.05
        var p:=center if outside else camera.unproject_position(fix)*scale
        var d:=Vector2(rel.x,-rel.y) if outside else p-center
        if d.length_squared()<.001:d=Vector2.DOWN
        d=d.normalized()
        var dims:=Vector2(184. if large else 158.,54. if large else 49.)
        if c.plane==_focus:dims.y+=24.
        var margin:=dims*.5
        var bounds:=area.grow_individual(-margin.x,-margin.y,-margin.x,-margin.y)
        if outside or not area.has_point(p):
            var edge:=Vector2(bounds.end.x if d.x>0 else bounds.position.x,bounds.end.y if d.y>0 else bounds.position.y)
            p=center+d*minf(absf((edge.x-center.x)/d.x) if absf(d.x)>.001 else INF,
                absf((edge.y-center.y)/d.y) if absf(d.y)>.001 else INF)
            outside=true
        c.arrow=d if outside else Vector2.ZERO
        c.point=p
        var offset:=Vector2(margin.x+25.,margin.y+29.)
        if outside:offset=Vector2(dims.x+7.,dims.y+7.)
        # Keep the same side of the aircraft even when two captions cross.
        for j in range(-2,SHIFTS.size()):
            var index:=c.anchor if j==-2 else j
            if index<0 and (not outside or j==-2):continue
            if j>=0 and index==c.anchor:continue
            var point:Vector2=p if index<0 else p+SHIFTS[index]*offset
            var r:=Rect2(point.round()-margin,dims)
            if not _clear(h,r,i):continue
            c.box=r
            c.anchor=index
            break
        if not c.box.has_area() and prior.has_area() and prior.get_center().distance_to(p)<240. and _clear(h,prior,i):
            c.box=prior
        if c.box.has_area():continue
        # A dense custom layout can cover the desired edge with touch keys.
        # Slide toward a free shoulder without covering the central crosshair.
        var step:=Vector2(dims.x+9.,dims.y+10.)
        var best:=INF
        for n in 14:
            # From the projected edge, try both sides and ways around a button.
            var side:=1. if n%2==0 else -1.
            var slide:=side*float(1+n/2%3)
            var xy:=Vector2(slide,0.) if n<6 else Vector2(0.,slide)
            if n>11:xy=Vector2(1.65*side,-signf(d.y)*2.6)
            var pos:Vector2=(p+step*xy).clamp(bounds.position,bounds.end)
            var distance:=p.distance_squared_to(pos)
            if distance>=best:continue
            var r:=Rect2(pos.round()-margin,dims)
            if _clear(h,r,i):
                c.box=r
                c.anchor=-1
                best=distance
        if c.box.has_area():continue
        for j in 24:
            var u:=(j/2+1)*.26*(1. if j%2==0 else -1.)
            var t:=d.rotated(u)
            var room:=bounds.size*.5
            var pos:=bounds.get_center()+t*minf(room.x/maxf(.01,absf(t.x)),room.y/maxf(.01,absf(t.y)))
            var r:=Rect2(pos.round()-margin,dims)
            if _clear(h,r,i):
                c.box=r
                c.arrow=d
                c.anchor=-1
                break

func paint(h):
    arrange(h)
    for i in count:
        var c:=order[i]
        var box:=c.box
        if not box.has_area():continue
        var color:=FRIEND if c.team==0 else ENEMY
        if c.age>0.:color=Color(h.DIM,clampf(1.-c.age/5.6,.18,.84))
        var mid:=box.get_center()
        if c.arrow==Vector2.ZERO:
            var end:=c.point+(mid-c.point).normalized()*9.
            h.draw_line(mid,end,Color(color,.62),1.25,true)
            h.draw_circle(end,2.,color)
    for i in count:
        var c:=order[i]
        var box:=c.box
        if not box.has_area():continue
        var mid:=box.get_center()
        var color:=FRIEND if c.team==0 else ENEMY
        if c.age>0.:color=Color(h.DIM,clampf(1.-c.age/5.6,.18,.84))
        h._plate(box,h.GOLD if c.plane==_focus else Color(color,.65),c.plane==_focus)
        var selected:=c.plane==_focus
        var title:=mid-Vector2(0,12 if selected else 0)
        var height:=box.size.y-(24. if selected else 0.)
        h._text(c.name,title-Vector2(0,height*.213),17,color)
        h._text(c.info,title+Vector2(0,height*.185),14,h.WHITE if c.age==0. else color)
        if selected and h.game.focus_ring:
            var ring=h.game.focus_ring
            var accent:Color=Color("95f2cf") if ring.ready else h.GOLD
            h._text("ЗАХВАЧЕН" if ring.ready else "ЗАХВАТ…",Vector2(mid.x,box.end.y-17.),14,accent)
            var a:=Vector2(box.position.x+14.,box.end.y-6.)
            h.draw_line(a,a+Vector2(maxf(.5,(box.size.x-28.)*ring.time/ring.Rules.CHARGE),0.),accent,2.)
            if ring.ready and c.arrow==Vector2.ZERO and h._clear_label(Rect2(c.point-Vector2.ONE*20.,Vector2.ONE*40.)):
                for j in 4:
                    var x:=Vector2.RIGHT*(1. if j%2 else -1.)
                    var y:=Vector2.DOWN*(1. if j>1 else -1.)
                    var v:=c.point+(x+y)*18.
                    h.draw_line(v,v-x*10.,accent,2.4,true)
                    h.draw_line(v,v-y*10.,accent,2.4,true)
        if c.arrow!=Vector2.ZERO:
            var pt:=box.position+Vector2(16,box.size.y*.29)
            var tip:=pt+c.arrow*7.
            var tail:=pt-c.arrow*5.
            var side:=c.arrow.orthogonal()*6.
            h.draw_line(tail+side,tip,color,2.4,true)
            h.draw_line(tail-side,tip,color,2.4,true)
        var hp:=int(c.plane.get_meta("round_hp",3))
        if c.age==0. and hp>0 and hp<3:
            h.draw_rect(Rect2(box.position.x,box.end.y-2.,box.size.x*hp/3.,2.),color)
