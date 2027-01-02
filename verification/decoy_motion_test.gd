extends SceneTree
var checks:=0
var failed:=0
var breeze:=Vector3(1.,0.,0.)
class Jet extends Node3D:
    var velocity:=Vector3(0.,0.,-210.)
func line(_a,_b,_c,_d,_e):pass
func star(_a,_b,_c,_d):pass
func check(ok:bool,key:String):
    checks+=1
    if not ok:
        failed+=1
        push_error(key)
func _initialize():call_deferred("run")
func run():
    var jet=Jet.new()
    root.add_child(jet)
    for hz in [30,60,120]:
        var dt:float=1./hz
        for slow in [false,true]:
            jet.position=Vector3(21,4200,18)
            jet.basis=Basis.IDENTITY
            jet.velocity=Vector3.FORWARD*(14. if slow else 210.)
            var f=preload("res://flight/cinders.gd").new()
            f.open(jet,true)
            for i in hz:
                jet.position+=jet.velocity*dt
                if i==roundi(.31*hz):
                    jet.velocity=Vector3.RIGHT*jet.velocity.length()
                    jet.rotate_y(-PI*.5)
                f.draw(self,dt,jet,Basis.IDENTITY,slow)
            check(f.active==(10 if slow else 16),"pair count")
            check(f.launch[0].x<21. and f.launch[1].x>21.,"two sides")
            check(f.pos[0].x<f.launch[0].x and f.pos[0].z> -125.,"detached after turn")
            check(f.launch[8].z<f.launch[0].z and absf(f.launch[8].z-f.launch[9].z)>3.2 and absf(f.launch[8].x-f.launch[9].x)<.02,"later pairs follow dispenser")
            var first:Vector3=f.pos[0]
            f.open(jet,true)
            f.draw(self,dt,jet,Basis(Vector3.UP,PI),true)
            check(first.distance_to(f.pos[0])<4. and f.active>10,"overlap does not snap old pairs")
            for i in 6*hz:f.draw(self,dt,jet,Basis.IDENTITY,false)
            check(f.active==0 and f.age>=f.LIFE,"expired")
    jet.free()
    print("[Decoys] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
