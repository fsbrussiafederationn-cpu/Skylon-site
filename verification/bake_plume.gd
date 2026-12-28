extends SceneTree
# Tileable cloud density for the sprite shader. Built offline and shared by all events.
func _initialize():
    var noise:=FastNoiseLite.new()
    noise.seed=287621
    noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    noise.frequency=.026
    noise.fractal_octaves=6
    noise.fractal_gain=.56
    var im:=noise.get_seamless_image(256,256,false,false,.35,true)
    im.generate_mipmaps()
    var t=ImageTexture.create_from_image(im)
    var err:=ResourceSaver.save(t,"res://systems/billow.res",ResourceSaver.FLAG_COMPRESS)
    print("Noise ",im.get_size(), " ",err)
    quit(err)
