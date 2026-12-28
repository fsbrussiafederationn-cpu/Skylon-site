extends SceneTree
# Exercise full travel and mixed axes on both sides of the stall.
func _initialize():
    var p=load("res://flight/player.gd").new()
    root.add_child(p)
    var failures:=0
    var ticks:=0
    for k in 3:
        for mode in 3:
            p.air_start(k,Vector3(0,2000,0),0.)
            p.stability_assist=mode==0
            p.acro=mode==2
            var maxp:=0.
            var minp:=0.
            var maxroll:=0.
            var excess:=0.
            var worstjump:=0.
            var last:Basis=p.basis
            for f in 120*60:
                var command:=Vector2(0.,1.) if f<60*20 else (Vector2(1.,0.) if f<60*40 else Vector2(sin(f*.013),sin(f*.015)))
                var braking:=mode==2 and f%1200>900
                p.tick(1./60.,command,.06,.12 if braking else .94,braking,-40000.)
                ticks+=1
                maxp=maxf(maxp,p.pitch)
                minp=minf(minp,p.pitch)
                maxroll=maxf(maxroll,absf(p.roll))
                worstjump=maxf(worstjump,last.get_rotation_quaternion().angle_to(p.basis.get_rotation_quaternion()))
                excess=maxf(excess,absf(1.-p.basis.determinant()))
                last=p.basis
                if not p.position.is_finite() or not p.basis.is_finite() or not p.velocity.is_finite() or p.crashed:
                    failures+=1
                    break
            print(k," mode=",mode," pitch range ",rad_to_deg(minp)," ",rad_to_deg(maxp)," worst delta ",rad_to_deg(worstjump)," roll=",rad_to_deg(maxroll)," err=",excess)
            if excess>.00001 or rad_to_deg(worstjump)>5. or maxroll<deg_to_rad(170.): failures+=1
    print("[Stress] ",ticks," ticks, ",failures," failures")
    p.free()
    quit(1 if failures>0 else 0)
