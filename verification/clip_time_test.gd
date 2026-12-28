extends SceneTree
const Clip=preload("res://flight/score_clip.gd")
const Rules=preload("res://systems/match_rules.gd")
class Actor extends Node3D:
    var speed:=250.
var bad:=0
var checks:=0
func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        bad+=1
        push_error(msg)
func _initialize():
    var pilot:=Actor.new()
    var obj:=Node3D.new()
    var clip:=Clip.new()
    for fps in [30,60,120]:
        var dt:float=1./fps
        pilot.basis=Basis.IDENTITY
        clip.begin(pilot,null,Vector3.ZERO)
        check(clip.rate==pilot.speed,"inherited rate")
        var peak:=pilot.speed*Rules.CLIP_MULTIPLIER
        for t in fps*9:
            var prev:=clip.rate
            clip.advance(dt,null)
            if t==5:pilot.rotate_y(1.)
            check(clip.rate>=prev and clip.rate<=peak and clip.point.x==0.,"ramp and fixed world direction")
            if t<fps*1.5:check(clip.rate<peak,"no early peak")
            if t>=fps*2:check(clip.rate==peak,"maximum")
            if t<fps*9-1:check(clip.active,"life")
        check(not clip.active and not clip.complete,"expiration")
        pilot.basis=Basis.IDENTITY
        obj.position=Vector3(45,0,-410)
        clip.begin(pilot,obj,Vector3.ZERO)
        for t in fps*3:
            var before:=clip.facing
            clip.advance(dt,obj)
            check(before.angle_to(clip.facing)<=dt*Rules.CLIP_TURN+.0002,"art turn limit")
            if not clip.active:break
        check(clip.complete and clip.point.is_equal_approx(obj.position),"end pose")
    pilot.speed=0.
    clip.begin(pilot,null,Vector3.ZERO)
    clip.advance(.3,null)
    check(clip.point.z<0.,"hover starts")
    pilot.free()
    obj.free()
    print("[Clip time] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
