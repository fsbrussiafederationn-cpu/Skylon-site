extends "res://verification/map_test.gd"
## Resource budgets and geometry tests. Also runnable with an extracted,
## trusted release pack. These checks do not measure a device's frame rate.
const Model=preload("res://sortie/airframe.gd")
const District=preload("res://sortie/frontier.gd")
const Fleet=preload("res://fleet/catalog.gd")

func _airframe(id:int):
    var m=Model.new()
    root.add_child(m)
    m.setup(id)
    var title:String=Fleet.NAMES[id]
    var count:=0
    var surfaces:=0
    var tex:=0
    var models=m.find_children("*","MeshInstance3D",true,false)
    for node in models:
        var mesh:Mesh=node.mesh
        if not mesh:continue
        count+=floori(mesh.get_faces().size()/3.)
        surfaces+=mesh.get_surface_count()
        for i in mesh.get_surface_count():
            var material=node.get_active_material(i)
            if material is BaseMaterial3D and material.albedo_texture:
                var t:Texture2D=material.albedo_texture
                tex=maxi(tex,maxi(t.get_width(),t.get_height()))
    print(title,"  triangles=",count,"  surfaces=",surfaces,"  texture=",tex,
        "  moving parts=",models.size()-1)
    check(count>1000 and count<=25000,"mobile mesh budget "+title)
    check(tex>0 and tex<=1024,"textured with max 1024 px "+title)
    check(m.hull!=null and not m.tyres.is_empty(),"body and wheels "+title)
    m.deflect(Vector2(.5,.2),.2,.9,0.)
    for leg in m.legs:check(not leg.visible,"retracted gear "+title)
    m.deflect(Vector2.ZERO,0.,0.,1.)
    for leg in m.legs:check(leg.visible,"extended gear "+title)
    m.ground_pose(440.,true,0.)
    m.catching=true
    m.vector=1.
    m.aim(.83,.19)
    for tick in 240:m.animate(1./60.,true,.92,.3,.2,.1)
    match id:
        13:
            check(m.hook!=null and m.hook.rotation.x>.6,"moving tailhook")
            check(m.wing_panels.size()==2 and m.sweep>.99,"swept wings")
            m.ground_pose(90.,true,0.)
            for tick in 240:m.animate(1./60.,true,.2,.0,.0,.0)
            check(m.sweep<.01 and absf(m.wing_panels.front().rotation.y)>.75,"wings extend at low speed")
        14:
            check(m.engines.size()==2,"paired nozzles")
            for n in m.engines:check(n.rotation.x>1.49,"nozzle deflection")
        15:
            check(m.propellers.size()==4 and m.turret!=null,"four propellers and defensive gunner")
            if m.turret:check(m.turret.rotation.y>.7,"turret traverses")
        16:
            check(m.propellers.size()==2,"two propellers")
    m.free()

func _layout(region:int):
    var d:=District.new()
    d.configure(null,region)
    check(d.sites.size()==20,"twenty bases in region %d"%region)
    var shortest:=INF
    var longest:=0.
    # Measure distance to the nearest other base and connectivity via short legs.
    var seen:={0:true}
    var visit:=[0]
    while not visit.is_empty():
        var i:int=visit.pop_back()
        var nearest:=INF
        var here:Vector3=d.sites[i]
        check(maxf(absf(here.x),absf(here.z))<District.HALF-2000.,"base fits in theatre")
        var home_km:=Vector2(here.x,here.z).length()*.001
        check(home_km>=50.,"does not overlap home airspace")
        for j in d.sites.size():
            if j==i:continue
            var delta:Vector3=d.sites[j]-here
            var km:=Vector2(delta.x,delta.z).length()*.001
            check(km>=50.,"minimum base spacing")
            nearest=minf(nearest,km)
            if km<=100. and not seen.has(j):
                seen[j]=true
                visit.append(j)
        check(nearest<=100.,"neighbour within 100 km")
        shortest=minf(shortest,nearest)
        longest=maxf(longest,nearest)
    check(seen.size()==20,"connected by legs shorter than 100 km")
    print("Region %d  /  nearest bases %.2f – %.2f km"%[region,shortest,longest])
    d.free()

func _test():
    for id in range(13,17):_airframe(id)
    for region in 5:_layout(region)
    await process_frame
    print("[Mobile limits] ",checks," checks, ",errors," errors")
    quit(int(errors>0))
