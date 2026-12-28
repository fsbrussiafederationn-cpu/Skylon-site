extends RefCounted
## The hangar and the shop share one 3D viewport. Browsing never changes selection.
const Fleet=preload("res://fleet/catalog.gd")
const Metal=preload("res://lobby/metal.gd")
const NOTES:=[
    "","","","Устойчивое зависание","Быстрый набор высоты","Плавный полёт",
    "Короткий разбег","Быстрый крен","Обзор с высоты","Неспешный полёт","Высокая скорость",
    "Плавные развороты","Быстрый отклик на крен",
    "Подвижное крыло и гак","Режим висения","Четыре мотора и турель","Посадка на воду"]
const GOLD:=Color("ffd093")
const WHITE:=Color("f1f3f6")
const LIGHT:=Color("bdc9db")
const GREEN:=Color("81e3ba")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const RIGHT:=HORIZONTAL_ALIGNMENT_RIGHT
var preview:=3
var confirm:=false
var from_hangar:=false
var message:=""
var page:=0
var images:Dictionary={}

func inspect(s,id:int):
    preview=clampi(id,3,Fleet.COUNT-1)
    confirm=false
    message=""
    s.reset_view()
    s.display_plane.setup(preview)
    s.display_plane.show_slots()
    if Fleet.flanker(preview):s.game.career.decorate(s.game,s.display_plane)
    s.update_quality()
    s._pose()
    s._paint_requested=true

func close(s):
    if confirm:
        confirm=false
        return
    s.panel="hangar" if from_hangar else ""
    s._select(s.game.vehicle_id())

func browse(s,dir:int):
    inspect(s,3+posmod(preview-3+dir,Fleet.COUNT-3))

func tap(s,k:String):
    var g=s.game
    if k=="back" or k=="cancel":
        close(s)
    elif confirm:
        if k!="buy":return
        confirm=false
        if g.buy_vehicle(preview):
            s.panel="hangar"
            s._select(preview)
            g.sound.cue("score")
        else:message="Недостаточно G" if g.gold<g.sortie.price(preview) else "Покупка не сохранена"
    elif k=="helis":inspect(s,3)
    elif k=="props":inspect(s,5)
    elif k=="jets":inspect(s,11)
    elif k.begins_with("lot"):inspect(s,int(k.trim_prefix("lot")))
    elif k=="test":g.test_flight(preview)
    elif k=="match" and (Fleet.rotor(preview) or Fleet.jet(preview)):g.test_flight(preview,true)
    elif k=="equip" and g.owns_vehicle(preview):
        s.panel="hangar"
        s._select(preview)
        g.save_state()
    elif k=="purchase" and not g.owns_vehicle(preview) and g.gold>=g.sortie.price(preview):confirm=true

static func amount(v:int)->String:
    return ("%d %03d"%[v/1000,v%1000]) if v>=1000 else str(v)

func picture(s,r:Rect2,id:int):
    if not images.has(id):
        var path:="res://fleet/cards/%02d.webp"%id
        if ResourceLoader.exists(path):images[id]=load(path)
    if images.has(id):
        var width:=minf(r.size.x*.97,r.size.y*2.35)
        var size:=Vector2(width,width*.44)
        s.draw_texture_rect(images[id],Rect2(r.get_center()-size*.5,size),false)

func apron(s,r:Rect2):
    # The entire selection row shares one strip of airfield. Thumbnails are
    # baked from the actual flight meshes, no extra live viewports here.
    s.draw_rect(r,Color("080e17"))
    var src:=Vector2(s.PLATE.get_size())
    var slice:=Vector2(src.x,src.x*r.size.y/r.size.x)
    var sky:=Rect2(Vector2(0,src.y*.629-slice.y*.62),slice)
    s.draw_texture_rect_region(s.PLATE,r,sky,Color(.65,.72,.83,.57))
    s.fade(r,Color("070c15ac"),Color("08101bcc"))
    s.draw_line(r.position,Vector2(r.end.x,r.position.y),Color("adbac974"))
    s.draw_line(Vector2(r.position.x,r.end.y),r.end,Color("899ab64a"))

func tile(s,r:Rect2,id:int,active:bool,pressed:bool,in_shop:=false):
    var slim:=r.size.x<205.
    var pad:=10. if slim else 18.
    var p:=r.position
    var e:=r.end
    var x:=p.x+pad
    var free:=r.size.x-2.*pad
    var held:bool=not in_shop or s.game.owns_vehicle(id)
    var title_size:=25 if not slim else 19
    var side:=r.size.x>258.
    var y:=roundf(e.y-42.)
    var sep:=Color("bac6d438")
    s.draw_line(p+Vector2(0,11),Vector2(p.x,e.y-12),sep,1.,true)
    if active or pressed:
        s.fade(r,Color("ffce7e35") if not pressed else Color("ffce7e60"),Color("cd86371a"))
        s.draw_rect(Rect2(p,Vector2(r.size.x,3.)),GOLD)
        var notch:=Vector2(r.get_center().x,p.y+2)
        s.draw_colored_polygon(PackedVector2Array([notch+Vector2(-7,0),notch+Vector2(7,0),notch+Vector2(0,6)]),GOLD)
    var image:=Rect2(p.x+3.,p.y+5.,r.size.x-6.,y-p.y-15.)
    var ground:=Vector2(image.get_center().x,image.get_center().y+minf(image.size.y,image.size.x*.44)*.35)
    s.draw_set_transform(ground,0.,Vector2(1.,.095))
    for k in 3:s.draw_circle(Vector2.ZERO,minf(image.size.x*.39,image.size.y*.84)*(1.-k*.22),Color("00061246"))
    s.draw_set_transform(Vector2.ZERO)
    picture(s,image,id)
    var name:String=Fleet.NAMES[id]
    while title_size>14 and s._font(790,true).get_string_size(name,0,-1,title_size).x>free-(95. if side else 0.):title_size-=1
    s.txt(x,y+5.,name,title_size,GOLD if active else WHITE,790,true,free)
    if side:s.txt(x,y+4.,"%d км/ч"%Fleet.TOP_KMH[id],16,LIGHT,570,false,free,RIGHT)
    var detail:String=s.TYPES[id] if id<3 else Fleet.CLASSES[id]
    if in_shop:detail="В ангаре" if held else amount(s.game.sortie.price(id))+" G"
    var fs:=16
    while fs>12 and s._font(560).get_string_size(detail,0,-1,fs).x>free:fs-=1
    s.txt(x,e.y-13.,detail,fs,LIGHT if held else GOLD,560,false,free)

func _card(s,id:int,r:Rect2):
    var key:="lot"+str(id)
    s.zone(key,r)
    tile(s,r,id,preview==id,s.down==key,true)

func draw(s):
    var g=s.game
    var l:float=s.left+26.
    var r:float=s.right-26.
    var h:float=s.h
    var span:=r-l
    var rotor:=Fleet.rotor(preview)
    var owned:bool=g.owns_vehicle(preview)
    var dims:=Vector2(1280,720)*maxf(h/720.,s.w/1280.)
    var cards_y:=h-clampf(h*.225,156.,190.)-20.
    var bottom:=cards_y-16.
    var horizon:=(bottom+72.)*.5
    s.draw_texture_rect(s.PLATE,Rect2(s.cx-dims.x*.5,horizon-.598*dims.y,dims.x,dims.y),false)
    s.fade(Rect2(0,0,s.w,h),Color("08101dc2"),Color("08101d16"))
    s.fade(Rect2(0,0,s.w*.42,h),Color("070d18eb"),Color("080e1800"),false)
    s.fade(Rect2(0,cards_y-110,s.w,h-cards_y+110),Color("04071000"),Color("04070bfe"))
    # Main display, with a reflection on the same runway used by the hangar.
    var side:=clampf(span*.285,343.,404.)
    var size:=minf((span-side+74.)/1080.,(bottom-106.)/460.)
    var mid:=(l+side+r)*.5
    var centre:=Vector2(mid,horizon-12.)
    var dest:=Rect2(centre-Vector2(540.,230.)*size,Vector2(1080.,460.)*size)
    var ground:float=dest.position.y+dest.size.y*s.orbit.unproject_position(Vector3.ZERO).y/s.stage.size.y
    var tex=s.stage.get_texture()
    s.draw_set_transform(Vector2(0,2.*ground),0,Vector2(1,-1))
    s.draw_texture_rect(tex,dest,false,Color(.76,.72,.84,.21))
    s.draw_set_transform(Vector2.ZERO)
    s._shadow(mid,ground+3,377*size,41*size)
    s.draw_texture_rect(tex,dest,false)
    s.draw_rect(Rect2(0,0,s.w,78),Color("080c14e8"))
    s.draw_line(Vector2(0,78),Vector2(s.w,78),Color("8294ae77"))
    s._keycap(Rect2(l,12,68,54),"back","")
    s.ico("chevron-left",l+34,39,29)
    s.txt(l+89,51,"МАГАЗИН",32,WHITE,870,true)
    var tx:float=s.cx-254.
    var section:=0 if rotor else 2 if Fleet.jet(preview) else 1
    for i in 3:
        var hot:=section==i
        var x:=tx+i*170.
        s.zone(["helis","props","jets"][i],Rect2(x,5,168,73))
        s.txt(x,48,["ВЕРТОЛЁТЫ  02","ВИНТОВЫЕ  08","РЕАКТИВНЫЕ  04"][i],17,GOLD if hot else LIGHT,750,true,168,CENTER)
        if hot:
            s.draw_line(Vector2(x+8.,76),Vector2(x+160,76),GOLD,3.)
            s.fade(Rect2(x+8,40,152,35),Color("f6b45400"),Color("f6b45422"))
    var space:float=r-(tx+510.)
    var code_width:=minf(158.,space*.47)
    s._keycap(Rect2(tx+510.+8.,14.,code_width,50.),"promo","ПРОМОКОД",false,18)
    var balance_width:=space-code_width-18.
    s.txt(r-balance_width,50,amount(g.gold)+"  G",23 if balance_width<162 else 27,GOLD,760,false,balance_width,RIGHT)
    var y:float=98.
    var data:=Rect2(l,y,side,bottom-y)
    s.plate(data,"",false,true)
    s.draw_line(Vector2(l+23,y+2),Vector2(l+88,y+2),GOLD,3)
    var x:=l+21.
    var ww:=side-42.
    s.txt(x,y+33.,"В АНГАРЕ" if owned else "КАТАЛОГ    /    %02d   ИЗ   14"%(preview-2),16,GREEN if owned else GOLD,680)
    s.txt(x,y+83.,Fleet.NAMES[preview].to_upper(),42,WHITE,880,true)
    s.txt(x,y+111.,Fleet.CLASSES[preview]+"   ·   "+NOTES[preview] if rotor else Fleet.CLASSES[preview],16,LIGHT,570)
    if not rotor:s.txt(x,y+136.,NOTES[preview],16,GOLD,620)
    var labels:=["Макс. скорость","Крейсерская"]
    var values:=[Fleet.TOP_KMH[preview],Fleet.CRUISE_KMH[preview]]
    for i in 2:
        var line:=y+149.+i*37.
        s.draw_line(Vector2(x,line),Vector2(x+ww,line),Color("9da9b143"))
        s.txt(x,line+26.,labels[i],18,LIGHT,550)
        s.txt(x,line+26.,str(values[i])+" км/ч",19,WHITE,740,false,ww,RIGHT)
    if section!=1:
        s._keycap(Rect2(x,bottom-196.,ww,51.),"test","ПРОБНЫЙ ВЫЛЕТ",false,18,"play")
        s._keycap(Rect2(x,bottom-137.,ww,51.),"match","ПРОБНЫЙ БОЙ",false,18,"chevrons-right")
    else:
        s._keycap(Rect2(x,bottom-138.,ww,53.),"test","ПРОБНЫЙ ВЫЛЕТ",false,19,"play")
    var purchase:=Rect2(x,bottom-76.,ww,57.)
    if owned:
        s._keycap(purchase,"equip","ВЫБРАТЬ В АНГАРЕ",true,19,"warehouse")
    elif g.gold>=g.sortie.price(preview):
        s._keycap(purchase,"purchase","КУПИТЬ   /   "+amount(g.sortie.price(preview))+" G",true,21)
    else:
        s.plate(purchase,"",false,true)
        s.txt(x,bottom-51,amount(g.sortie.price(preview))+" G",21,GOLD,780,false,ww,CENTER)
        s.txt(x,bottom-31,"Не хватает "+amount(g.sortie.price(preview)-g.gold)+" G",15,LIGHT,600,false,ww,CENTER)
    var hint:="Проведи по модели для осмотра" if message=="" else message
    s.txt(mid-290,bottom-5,hint,18,WHITE,560,false,580,CENTER)
    s.ico("orbit",mid-160,bottom-11,23,GOLD)
    var lots:Array=[[3,4],[5,6,7,8,9,10,15,16],[11,12,13,14]][section]
    var count:=lots.size()
    var width:=span/count
    if count==2:width=minf(width,384.)
    var start:float=(l+r-count*width)*.5
    apron(s,Rect2(start,cards_y,count*width,h-20.-cards_y))
    for i in count:
        var rect:=Rect2(start+i*width,cards_y,width,h-20.-cards_y)
        _card(s,lots[i],rect)
    if confirm:
        s.buttons.clear()
        s.draw_rect(Rect2(0,0,s.w,h),Color("03070cbe"))
        var box:=Rect2(s.cx-278,s.cy-144,556,288)
        s.plate(box,"",false,true)
        s.txt(box.position.x,s.cy-90,"ПОДТВЕРЖДЕНИЕ ПОКУПКИ",18,GOLD,700,false,556,CENTER)
        s.txt(box.position.x,s.cy-29,Fleet.NAMES[preview]+"    /    "+amount(g.sortie.price(preview))+" G",32,WHITE,800,true,556,CENTER)
        s.txt(box.position.x,s.cy+15,"Остаток после покупки — "+amount(g.gold-g.sortie.price(preview))+" G",20,LIGHT,580,false,556,CENTER)
        s._keycap(Rect2(s.cx-246,s.cy+56,237,58),"cancel","ОТМЕНА",false,20)
        s._keycap(Rect2(s.cx+9,s.cy+56,237,58),"buy","КУПИТЬ",true,20)
