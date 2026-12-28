extends RefCounted
# Small two-digit mask generated only when a new number is chosen.
const SHAPES:=[63,6,91,79,102,109,125,7,127,111]
const BARS:=[Rect2i(3,0,35,7),Rect2i(34,3,7,26),Rect2i(34,31,7,26),Rect2i(3,53,35,7),Rect2i(0,31,7,26),Rect2i(0,3,7,26),Rect2i(3,26,35,8)]
static func make(value:int)->Texture2D:
    var im:=Image.create(128,80,false,Image.FORMAT_R8)
    im.fill(Color.BLACK)
    for i in 2:
        var digit:=value%10 if i else floori(value/10.)
        for k in 7:
            if (SHAPES[digit]&(1<<k))==0:continue
            var r:Rect2i=BARS[k]
            for j in r.size.y:
                var offset:=Vector2i(i*53+13+(60-r.position.y-j)/10,10+j)
                im.fill_rect(Rect2i(r.position+offset,Vector2i(r.size.x,1)),Color.WHITE)
    im.generate_mipmaps()
    return ImageTexture.create_from_image(im)
