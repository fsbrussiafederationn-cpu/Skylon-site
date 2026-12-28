extends SceneTree
# Regenerate the offline shaded relief after editing terrain/ridge.bin:
# godot --headless --script res://verification/chart_bake.gd
const N := 672
const PITCH := 30000. / N
const LEVELS := [0.,100.,460.,1000.,1550.,1880.,2300.,2900.,3700.]
const COLORS := [Color("365550"), Color("314c47"), Color("3c554e"),
    Color("536360"), Color("667273"), Color("7b8282"), Color("939fa5"),
    Color("afc1cb"), Color("d4e4ea")]

func _initialize():
    call_deferred("_build")

func _build():
    var terrain = preload("res://terrain/terrain.gd").new()
    root.add_child(terrain)
    var heights := PackedFloat32Array()
    var side := N+4
    heights.resize(side*side)
    for y in side:
        var z := ((y-1.5)*PITCH)-15000.
        for x in side:
            heights[y*side+x] = terrain.ground_height((x-1.5)*PITCH-15000.,z)
    var relief := Image.create_empty(N,N,false,Image.FORMAT_RGB8)
    var sun := Vector3(-.69,.55,-.67).normalized()
    for y in N:
        for x in N:
            var i := (y+2)*side+x+2
            var h := heights[i]
            var d := Vector2(heights[i+1]-heights[i-1],heights[i+side]-heights[i-side])
            var gradient := (d+Vector2(heights[i+2]-heights[i-2],heights[i+side*2]-heights[i-side*2])*.25)/(3.*PITCH)
            var normal := Vector3(-gradient.x*1.35,1.,-gradient.y*1.35).normalized()
            var brightness := .58+normal.dot(sun)*.81
            var color := COLORS[0] as Color
            for j in range(1,LEVELS.size()):
                color=color.lerp(COLORS[j],smoothstep(LEVELS[j-1],LEVELS[j],h))
            # Light contours on slopes. Keep the low flat land free of lines.
            var slope := maxf(1.,d.length()*.5)
            var contour := absf(fposmod(h+125.,250.)-125.)/slope
            if h>100.:
                brightness += .155*(1.-smoothstep(.0,.8,contour))
            color = Color("101e2b").lerp(color,clampf(brightness,.12,1.42))
            if h< -12.:
                color=Color("498c9e").lerp(Color("153a55"),smoothstep(-12.,-88.,h))
                if h> -16.: color=color.lightened(.23)
            relief.set_pixel(x,y,color)
    relief.generate_mipmaps()
    var texture := ImageTexture.create_from_image(relief)
    var result := ResourceSaver.save(texture,"res://flight/chart.res",ResourceSaver.FLAG_COMPRESS)
    print("Relief bake ",error_string(result))
    quit(result)
