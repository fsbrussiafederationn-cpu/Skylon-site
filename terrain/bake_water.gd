extends SceneTree
# Offline-only bathymetry from the actual collision triangles and nine
# horizon profiles over the lake. Run with godot --headless --script
# res://terrain/bake_water.gd after changing the elevation data.
func _initialize(): call_deferred("_start")
func _start():
    var terrain=load("res://terrain/terrain.tscn").instantiate()
    root.add_child(terrain)
    var bed:=Image.create(384,960,false,Image.FORMAT_R8)
    for y in 960:
        for x in 384:
            var h:float = terrain.ground_height(-5000.+(x+.5)*5000./384.,-6000.+(y+.5)*12500./960.)
            bed.set_pixel(x,y,Color(clampf((-12.-h+6.)/60.,0.,1.),0.,0.))
    bed.generate_mipmaps()
    ResourceSaver.save(ImageTexture.create_from_image(bed),"res://terrain/bed.res",ResourceSaver.FLAG_COMPRESS)
    # Rows correspond to world Z. R encodes the sine of the angle to
    # the highest ridge. G carries distance for the blue haze.
    var ridges:=Image.create(512,9,false,Image.FORMAT_RG8)
    for y in 9:
        var z:=-4000.+y*1000.
        var cx:=-1570.-580.*sin((-z+1350.)*.00084)+.14*z
        for x in 512:
            var a:=(x+.5)/512.*TAU
            var dir:=Vector2(sin(a),-cos(a))
            var peak:=0.
            var range_m:=0.
            for j in 128:
                var d:=300.+j*119.
                var h:float=terrain.ground_height(cx+dir.x*d,z+dir.y*d)+12.
                if h/d>peak:
                    peak=h/d
                    range_m=d
            ridges.set_pixel(x,y,Color(peak/sqrt(1.+peak*peak),range_m/16000.,0.))
    ResourceSaver.save(ImageTexture.create_from_image(ridges),"res://terrain/ridges.res",ResourceSaver.FLAG_COMPRESS)
    quit()
