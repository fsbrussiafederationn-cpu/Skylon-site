extends SceneTree
# Precompute density and self-shadowing. Reuse one small tile instead of tracing
# through a volume at phone resolution.
func _initialize():
    var source:=FastNoiseLite.new()
    source.seed=5871
    source.frequency=.016
    source.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    source.fractal_octaves=7
    source.fractal_gain=.57
    source.domain_warp_enabled=true
    source.domain_warp_frequency=.017
    source.domain_warp_amplitude=21.
    var field:=source.get_seamless_image(512,512,false,false,.35,true)
    var tile:=Image.create(512,512,false,Image.FORMAT_RGB8)
    for y in 512:
        for x in 512:
            var h:=field.get_pixel(x,y).r
            var light:=.45
            var scatter:=.0
            var step:=1
            for i in 6:
                var near:=field.get_pixel((x-step)&511,(y-step*2)&511).r
                light+=clampf((h-near)*1.32,-.18,.18)
                scatter+=maxf(near-h,.0)*.59
                step*=2
            tile.set_pixel(x,y,Color(h,clampf(light,.0,1.),clampf(scatter,.0,1.)))
    tile.generate_mipmaps()
    var err:=ResourceSaver.save(ImageTexture.create_from_image(tile),"res://systems/smoke_relief.res",ResourceSaver.FLAG_COMPRESS)
    print("Baked relief ",err)
    quit(err)
