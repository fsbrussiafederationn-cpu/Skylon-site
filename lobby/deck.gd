extends RefCounted
## Angular glass controls for the home screen and flight planner. Artwork
## uses the current 3D viewport, so it follows the actual vehicle and livery.
const Metal=preload("res://lobby/metal.gd")
const Fleet=preload("res://fleet/catalog.gd")
const Regions=preload("res://maps/registry.gd")
const Maps:=[0,2,1,4,3]
const ICE:=Color("e9f1ff")
const BLUE:=Color("abbfd6")
const HOT:=Color("ffc67c")
const LIGHT:=Color("97dcff")
const RED:=Color("fb413a")
const TITLES:=["Воздушное превосходство","Свободный полёт","Горный слалом","Военные базы","Миссии","Сопровождение Boeing"]
const Rules=preload("res://systems/match_rules.gd")
const HINTS:=["20 ботов   /   4 базы","Своя точка старта","На время   /   Альпы","Истребители и B-17G","Выбрать задание","500 км   /   Два города"]
const ROUTES:=[["Вереск","Вальден"],["Северный","Полярный"],["Рифей","Мираж"],["Лагуна","Сантора"],["Приморск","Лазурный"]]
var choice:=0
var region:=0
var last_region:=0
var return_to:=""
var craft:=-1
var start_point:=0

static func _slab(r:Rect2,shear:float,cut:float)->PackedVector2Array:
    var pts:=Metal.outline(Rect2(r.position,r.size-Vector2(shear,0)),cut)
    for i in pts.size():
        pts[i].x+=shear*(1.-(pts[i].y-r.position.y)/r.size.y)
    return pts

static func panel(s,r:Rect2,lit:=false,press:=false,red:=false,shear:=16.,cut:=9.):
    var pts:=_slab(r,shear,cut)
    var upper:=Color("323d4ced") if lit else Color("1e2735e0")
    var lower:=Color("131b28ed") if lit else Color("080d16ed")
    var rim:=Color("ebc494f2") if lit else Color("bbcee66b")
    if red:
        upper=Color("942624f5")
        lower=Color("380b10f6")
        rim=Color("ffa094")
        var border:=_slab(r.grow(1.),shear,cut)
        border.append(border[0])
        s.draw_polyline(border,Color("f3332c50"),4.,true)
    if press:
        upper=upper.darkened(.22)
        lower=lower.darkened(.24)
    Metal.finish(s,pts,upper,lower,rim)
    if lit:
        var a:=pts[0]
        var b:=pts[1]
        var accent:=Color("ffefe0") if red else Color("ffe1ad")
        s.draw_line(a,a.lerp(b,.24),accent,1.8,true)
        s.draw_line(pts[4],pts[4].lerp(pts[5],.26),accent,1.6,true)

static func _silver(s,pts:Array):
    var shape:=PackedVector2Array()
    var colors:=PackedColorArray()
    for pt in pts:
        shape.append(pt)
        colors.append(Color("eef4fd").lerp(Color("69768d"),clampf(.42+pt.y*.023,0.,1.)))
    s.draw_polygon(shape,colors)

static func insignia(s,c:Vector2,scale_:float):
    for d in [-1,1]:
        s.draw_set_transform(c,0.,Vector2(scale_*d,scale_))
        for i in 3:
            var y:float=-10.+i*8
            var start:float=11.+i
            _silver(s,[Vector2(start,y+3),Vector2(45-i*6,y),Vector2(39-i*6,y+5),Vector2(start,y+6)])
        _silver(s,[Vector2(0,-24),Vector2(13,15),Vector2(5,10),Vector2(0,23)])
        s.draw_colored_polygon(PackedVector2Array([Vector2(0,-22),Vector2(0,8),Vector2(9,11)]),Color("f3f5ff" if d<0 else "919fb2"))
    s.draw_set_transform(Vector2.ZERO)

static func hangar_wall(s):
    # Steel ribs silhouetted against the runway, lit from inside the bay.
    var x:float=s.left+minf(411.,s.w*.312)
    var pts:=PackedVector2Array([Vector2(0,54),Vector2(x,54),Vector2(x,461),Vector2(0,514)])
    s.draw_polygon(pts,PackedColorArray([Color("040608f8"),Color("0c0f17ee"),Color("0f152188"),Color("0d0e18de")]))
    for j in 17:
        var x0:float=x-j*13.
        s.draw_line(Vector2(x0,70),Vector2(x0,451+j*1.65),Color("9fb5cb18"),1.)
    s.draw_line(Vector2(x,70),Vector2(x,460),Color("141723"),9.)
    s.draw_line(Vector2(x+4,70),Vector2(x+4,462),Color("c9def455"),2.,true)
    s.fade(Rect2(0,429,x,127),Color("10111841"),Color("04091100"))
    s.draw_colored_polygon(PackedVector2Array([Vector2(0,66),Vector2(x-60,66),Vector2(x-60,186),Vector2(0,96)]),Color("040608f4"))
    for j in 6:
        var point:=Vector2((x-60)*j/6.,94.+j*15.)
        s.draw_line(point,point+Vector2(65.,17.),Color("4144528a"),2.,true)
        s.draw_line(point,point+Vector2(2.,-17.-j*4.),Color("34394894"),4.,true)
        if j%2==1:
            var from:=point+Vector2(-13,15)
            for w in [21.,11.,4.]:
                s.draw_line(from,from+Vector2(31.,8.),Color("ffb568",.9 if w==4. else .055),w,true)
            s.draw_line(from,from+Vector2(31,8),Color("fff4df"),2.,true)
    s.txt(x-59,132,"H1",35,Color("bdc9dc55"),750)

static func header(s):
    var l:float=s.left
    var e:float=s.right
    var width:float=e-l
    var k:float=clampf(width/1280.,.78,1.)
    s.fade(Rect2(0,0,s.w,76),Color("060a12fb"),Color("09101ed9"))
    s.draw_line(Vector2(0,76),Vector2(s.w,76),Color("c9e6ff32"),1.)
    insignia(s,Vector2(l+63*k,37),k)
    var logotype=s.wordmark()
    var fit:=222./float(logotype.get_string_size("ПОЗЫВНОЙ",0,-1,38).x)
    s.draw_set_transform(Vector2(l+113*k,50),0,Vector2(k*fit,k))
    s.draw_string(logotype,Vector2(1,2),"ПОЗЫВНОЙ",HORIZONTAL_ALIGNMENT_LEFT,-1,38,Color("01040b"))
    s.draw_string(logotype,Vector2.ZERO,"ПОЗЫВНОЙ",HORIZONTAL_ALIGNMENT_LEFT,-1,38,Color("eff2f8"))
    s.draw_set_transform(Vector2(l+113*k,50),0,Vector2(k,k))
    s.draw_colored_polygon(PackedVector2Array([Vector2(2,10),Vector2(222,6),Vector2(215,13),Vector2(138,13)]),Color("cf302b"))
    for j in 2:
        s.draw_line(Vector2(111+j*10,14),Vector2(118+j*10,7),Color("ea3129"),4,true)
    s.draw_set_transform(Vector2.ZERO)
    var x:=l+372.*k
    s.draw_line(Vector2(x-14,62),Vector2(x+1,13),Color("bdcbddac"),1.2,true)
    var wallet:=e-465.*k
    var span:=minf(320.,wallet-x-34.)
    x+=24.
    s.zone("profile_top",Rect2(x,6,span,62))
    var avatar:=Rect2(x,11,52,52)
    var tex=s.PILOT
    Metal._picture(s,avatar,Rect2(tex.get_width()*.21,tex.get_height()*.002,tex.get_width()*.55,tex.get_width()*.55),tex,7.)
    Metal.rim(s,avatar,7.,Color("fece89"),1.2)
    var name_x:=x+68.
    var max_span:=span-96.
    var fs:=22
    while fs>14 and s._font(680,true).get_string_size(s.game.callsign,0,-1,fs).x>max_span:fs-=1
    s.txt(name_x,34,s.game.callsign,fs,ICE,680,true,max_span)
    var n:float=s._font(680,true).get_string_size(s.game.callsign,0,-1,fs).x
    s._crest(Vector2(name_x+minf(n,max_span)+17.,26),s.game.badge,23)
    s.txt(name_x,57,"Ур. %d"%(s.game.xp/100+1),16,ICE,650)
    var bar:=Rect2(name_x+64,48,maxf(26.,span-150.),7)
    s.draw_rect(bar,Color("59677c99"))
    bar.size.x*=float(s.game.xp%100)/100.
    if bar.size.x>0.:s.draw_rect(bar,Color("ebf4ff"))
    var cash:=Rect2(wallet,15,212*k,42)
    panel(s,cash,false,false,false,14.,8.)
    s.zone("money_top",Rect2(wallet,9,154*k,55))
    s.txt(wallet+26*k,47,"G",29,HOT,870,true)
    s.txt(wallet+57*k,45,s.shop.amount(s.game.gold),21,ICE,690,true,90*k,s.ALIGN)
    var add:=wallet+180*k
    s.zone("shop",Rect2(wallet+154*k,9,58*k,55))
    s.draw_line(Vector2(add-10,36),Vector2(add+10,36),ICE,2.4,true)
    s.draw_line(Vector2(add,26),Vector2(add,46),ICE,2.4,true)
    s.draw_line(Vector2(add-26,52),Vector2(add-17,20),Color("ffc479a0"),1.,true)
    for j in 3:
        var ax:=e-(185.-73.*j)*k
        var key:String=["notice","mail","settings_top"][j]
        s.zone(key,Rect2(ax-32*k,6.,64*k,60.))
        s.ico(["bell","mail","settings"][j],ax,36,30*k,HOT if s.down==key else ICE)
        if j==0 and not s.game.read_notice:s.draw_circle(Vector2(ax+10,23),6,RED,true,-1.,true)

static func _glyph(s,c:Vector2,i:int):
    # Four unique technical pictograms, drawn at screen resolution.
    if i==0:
        for j in 5:
            var w:=61.-j*8.
            var y:=c.y+28.-j*2.
            var pts:=PackedVector2Array([Vector2(c.x-w,y),Vector2(c.x-w,c.y-8+j*1.),Vector2(c.x-w*.67,c.y-23+j*3.),Vector2(c.x+w*.67,c.y-23+j*3.),Vector2(c.x+w,c.y-8+j*1.),Vector2(c.x+w,y)])
            s.draw_polyline(pts,Color("8da5bd8c"),1.4,true)
            for xdir in [-1,1]:
                s.draw_line(Vector2(c.x+xdir*w*.54,c.y-22+j*3),Vector2(c.x+xdir*w*.39,c.y-22+j*3),Color("ffebc1"),1.5,true)
        s.draw_line(c+Vector2(-56,24),c+Vector2(56,24),Color("8897b5"),1.1,true)
        s.draw_texture_rect(s.stage.get_texture(),Rect2(c.x-48,c.y-13,96,41),false,Color(1.6,1.7,1.95))
    elif i==1:
        for j in 3:
            s.draw_circle(c,10.+j*9.,Color(LIGHT,.72-j*.21),false,1.1,true)
        for j in 24:
            var v:=Vector2.from_angle(PI*j/12.)
            s.draw_line(c+v*22.,c+v*26.,LIGHT if j%3==0 else Color(LIGHT,.55),1.,true)
        for j in 4:
            var v:=Vector2.from_angle(PI*j*.5)
            s.draw_line(c+v*7.,c+v*32.,ICE,1.3,true)
        s.draw_circle(c,3.8,LIGHT)
    elif i==2:
        var g:=c+Vector2(0,3)
        s.draw_circle(g,32,Color("36597255"),true,-1.,true)
        s.draw_circle(g,32,Color(LIGHT,.87),false,1.,true)
        for j in 3:
            var a:=PackedVector2Array()
            var b:=PackedVector2Array()
            for n in 33:
                var t:=n*PI/16.
                a.append(g+Vector2(cos(t)*(j+1)*9.,sin(t)*32.).rotated(-.3))
                b.append(g+Vector2(cos(t)*31.,sin(t)*8.+(j-1)*15.).rotated(-.3))
            s.draw_polyline(a,Color(LIGHT,.5),1.,true)
            s.draw_polyline(b,Color(LIGHT,.4),1.,true)

    else:
        for j in 3:
            var p:=c+Vector2(0,(j-1)*15)
            s.draw_line(p-Vector2(27,0),p+Vector2(27,0),BLUE,3.,true)
            var o:=p+Vector2([7.,-13.,15.][j],0.)
            s.draw_circle(o,8.,Color("0a141f"),true,-1.,true)
            s.draw_circle(o,5.,ICE,true,-1.,true)

static func home(s):
    header(s)
    var x:float=s.left+20.
    var y:float=s.cy-184.
    var w:=minf(405.,(s.right-s.left)*.317)
    var keys:=["hangar","operations","events","settings"]
    var labels:=["АНГАР","СОБЫТИЯ","РЕЖИМЫ","НАСТРОЙКИ"]
    var subs:=["Самолёты  •  Модернизация","Миссии  •  Особые вылеты","Полёт  •  Карты  •  Слалом","Графика  •  Звук  •  Стик"]
    for i in 4:
        var key:String=keys[i]
        var lit:bool=key==s.down or key==s.hover or (i==0 and s.hover=="")
        var r:=Rect2(x,y+i*90,w-(0 if lit else 25),78)
        s.zone(key,r)
        panel(s,r,lit,key==s.down,false,26,10)
        var a:=r.position
        var tx:=a.x+r.size.x*.414
        _glyph(s,a+Vector2(r.size.x*.206,37.),i)
        s.draw_line(Vector2(tx-24.,a.y+68),Vector2(tx-6.,a.y+8),Color("d3e2f23e"),1.,true)
        s.txt(tx+5.,a.y+36,labels[i],24 if w>=365. else 21,ICE,735,true)
        var sub:String=subs[i]
        var px:int=14 if w>=365. else 12
        if w<351.:sub=["Самолёты и тюнинг","Особые вылеты","Полёт и карты","Звук и графика"][i]
        while px>11 and s._font(510,true).get_string_size(sub,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>r.end.x-tx-29.:px-=1
        s.txt(tx-1.,a.y+60,sub,px,BLUE,510,true)
        if lit:s.ico("chevrons-right",r.end.x-48.,a.y+36.,29,ICE)
        elif i==1 and not s.game.read_notice:
            s.draw_circle(r.end-Vector2(43.,58.),8.,RED,true,-1,true)
            s.txt(r.end.x-45.,a.y+24.,"!",14,Color.WHITE,780)
    var academy:=Rect2(x,y+364.,w-25.,56.)
    panel(s,academy,s.hover=="academy",s.down=="academy",false,19.,7.)
    s.zone("academy",academy)
    s.ico("plane",academy.position.x+43.,academy.get_center().y,25.,HOT)
    s.txt(academy.position.x+66.,academy.get_center().y+7.,"ШКОЛА ПИЛОТАЖА",19,ICE,740,true)
    s.ico("chevron-right",academy.end.x-34.,academy.get_center().y,23.,BLUE)
    for j in 4:
        var r:=Rect2(s.left+28.+86.*j,s.h-110.,82.,57.)
        var key:String=["stats","pilots","results","career"][j]
        s.zone(key,r)
        panel(s,r,false,s.down==key,false,14.,5.)
        s.ico(["chart-no-axes-column-increasing","users-round","trophy","medal"][j],r.get_center().x,r.get_center().y,29,ICE)
    var card:=Rect2(s.right-368.,99.,348.,111.)
    var saved:bool=s.game.has_method("can_resume_leg") and s.game.can_resume_leg()
    var map:int=s.game.escort_save.region if saved else s.game.region
    Metal.landscape(s,card,Maps[map],12.)
    s.fade(card,Color("060b15f7"),Color("04081757"),false)
    Metal.rim(s,card,12,Color("d3e5ffbd"),1.05)
    s.zone("route_card" if saved else "banner",card)
    var text:=card.position+Vector2(19.,0.)
    var mode:int=5 if saved else s._mode()
    if saved:
        s.txt(text.x,text.y+26,"ПРОДОЛЖИТЬ ПОЛЁТ",15,HOT,650,true)
        s.txt(text.x,text.y+56,"BOEING 1383",23,ICE,750,true)
        s.txt(text.x,text.y+81,"До города "+ROUTES[map][1],17,ICE)
        var progress:float=s.game.escort_save.metres/500000.
        var left:=text+Vector2(0.,97.)
        s.draw_line(left,left+Vector2(143.,0.),Color("e7f3ff60"),3.)
        s.draw_line(left,left+Vector2(143.*progress,0.),LIGHT,3.)
        s.txt(left.x+154.,left.y+4.,"%d км"%roundi(500.-progress*500.),14,ICE)
    else:
        s.txt(text.x,text.y+26,"ЗАДАНИЕ" if mode==4 else "РЕЖИМ    /    0"+str(mode+1),15,HOT,650,true)
        s.txt(text.x,text.y+56,["ВОЗДУШНОЕ","СВОБОДНЫЙ","ГОРНЫЙ","ВОЕННЫЕ","ПОЛЁТНОЕ"][mode],22,ICE,720,true)
        s.txt(text.x,text.y+81,["ПРЕВОСХОДСТВО","ПОЛЁТ","СЛАЛОМ","БАЗЫ","ЗАДАНИЕ № %02d"%(s.game.mission+1)][mode],22,ICE,720,true)
        s.txt(text.x,text.y+100,Regions.NAMES[s.game.region],14,BLUE)
    s.draw_set_transform(card.get_center()+Vector2(100,0),-.27,Vector2.ONE)
    s.draw_texture_rect(s.stage.get_texture(),Rect2(-82,-42,171,76),false,Color(1.05,1.1,1.3))
    s.draw_set_transform(Vector2.ZERO)
    for i in 6:
        s.draw_rect(Rect2(card.get_center()+Vector2((i-2.5)*19.-7.,73.),Vector2(14.,2.)),ICE if i==mode else Color(ICE,.28))
    var r:=Rect2(s.right-340.,s.h-245.,312.,65.)
    panel(s,r)
    s.zone("selected_craft",r)
    s.draw_texture_rect(s.stage.get_texture(),Rect2(r.position.x+6.,r.position.y+7,112.,48.),false,Color(1.7,1.75,1.9))
    s.txt(r.position.x+120,r.position.y+30,s.game.vehicle_name(),22,ICE,730,true)
    var detail:String=["Тяжёлый истребитель","Истребитель 5-го поколения"][s.game.vehicle_id()] if s.game.vehicle_id()<2 else Fleet.CLASSES[s.game.vehicle_id()]
    var fs:=13
    while fs>11 and s._font(540,true).get_string_size(detail,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x>164.:fs-=1
    s.txt(r.position.x+118,r.position.y+51,detail,fs,BLUE,540,true)
    s.ico("chevrons-right",r.end.x-33.,r.get_center().y,23,ICE)
    depart(s,Rect2(s.right-410.,s.h-150.,390.,96.))

static func depart(s,r:Rect2):
    s.zone("start",r)
    panel(s,r,true,s.down=="start",true,r.size.x*.081,r.size.y*.17)
    var c:=r.get_center()
    var scale_:float=minf(r.size.x/390.,r.size.y/96.)
    s.draw_set_transform(c,0.,Vector2.ONE*scale_)
    s.draw_texture_rect(s.stage.get_texture(),Rect2(-177,-30,138.,59),false,Color(2.,2.,2.05))
    s.txt(-46.,14.,"В БОЙ",43,Color("fff8f8"),890,true)
    s.ico("chevrons-right",137.,0.,46,Color.WHITE)
    s.draw_set_transform(Vector2.ZERO)

func open(s,mode:=-1):
    return_to=s.panel if s.panel=="hangar" else ""
    choice=s._mode() if mode<0 else mode
    last_region=s.game.region
    region=0 if choice==2 else last_region
    craft=s.game.vehicle_id()
    start_point=s.game.practice_start
    s.panel="plan"
    s.hover=""

func action(s,k:String):
    if k in ["back","done"]:
        s.panel=return_to
        s.hover=""
        return
    if k.begins_with("mode_"):
        var id:=int(k.trim_prefix("mode_"))
        if id==4:
            s._click("board")
            return
        choice=id
        region=0 if choice==2 else last_region
    elif k.begins_with("map_") and choice not in [2,4]:
        region=clampi(int(k.trim_prefix("map_")),0,4)
        last_region=region
    elif k=="craft":
        var ids:Array=s._owned()
        if choice==3:ids=ids.filter(Fleet.bomber)
        if choice==5:ids=ids.filter(Fleet.jet)
        craft=ids[posmod(ids.find(craft)+1,ids.size())]
    elif k.begins_with("fab_") and choice==3:
        s.game.sortie.preset(craft).fab=clampi(int(k.right(1)),0,2)
        s.game.save_state()
    elif k=="mixed_fab" and choice==0:
        var cfg=s.game.sortie.preset(craft)
        cfg.fab=(cfg.fab+1)%3
        s.game.save_state()
    elif k=="realism":
        s.game.sortie.data.realism=(s.game.sortie.data.realism+1)%3
        s.game.save_state()
    elif k=="bot_grade" and choice==0:
        s.game.service["rival_grade"]=posmod(int(s.game.service.get("rival_grade",1))+1,Rules.GRADES.size())
        s.game.save_state()
    elif k=="spawn":
        start_point=posmod(start_point+1,s.game.START_LABELS.size())
    elif k in ["launch","resume_leg"]:
        var resume_leg:=k=="resume_leg"
        if resume_leg:
            if not s.game.can_resume_leg():return
            choice=5
            region=s.game.escort_save.region
            craft=s.game.escort_save.craft
        if (choice==3 and not Fleet.bomber(craft)) or (choice==5 and not Fleet.jet(craft)):return
        if not s.game.owns_vehicle(craft):return
        if s.game.vehicle_id()!=craft:s._select(craft)
        if choice!=4:
            if choice==5:s._choose_mode(1)
            elif s._mode()!=choice:s._choose_mode(choice)
            s.game.region=region
            if choice==1:s.game.practice_start=start_point
            if choice==3:
                s.game.practice_start=0
                s.game.contract=-1
        s.panel="loading"
        s.game.launch(choice==5,resume_leg)
    s.hover=""

static func _label(s,r:Rect2,key:String,label:String,strong:=false):
    s.zone(key,r)
    panel(s,r,strong,s.down==key,strong,13.,8.)
    s.txt(r.position.x,r.get_center().y+8.,label,22 if strong else 18,ICE,750,true,r.size.x,s.ALIGN)

func plan(s):
    var w:=minf(1410.,s.right-s.left-54.)
    var x:float=(s.left+s.right-w)*.5
    var y:float=s.cy-328.
    var e:=x+w
    var w1:=clampf(w*.343,366.,455.)
    var right:=x+w1+31.
    var w2:=w-w1-31.
    s.draw_rect(Rect2(Vector2.ZERO,s.size),Color("070d16f9"))
    s.fade(Rect2(0,0,s.w,s.h*.72),Color("182331ab"),Color("08101a00"))
    s.zone("back",Rect2(x,y,66,54))
    panel(s,Rect2(x,y,66,54),false,s.down=="back",false,10.,5.)
    s.ico("chevron-left",x+33,y+27,29,ICE)
    s.txt(x+88,y+39,"ПОДГОТОВКА К ВЫЛЕТУ",32,ICE,820,true)
    _label(s,Rect2(e-571.,y,217.,54.),"handbook","ПАМЯТКА ПИЛОТА")
    _label(s,Rect2(e-341.,y,341.,54.),"ops_tasks","КАМПАНИИ  /  РЕДАКТОР    ›")
    s.draw_line(Vector2(x,y+72),Vector2(e,y+72),Color("c7d7f639"),1.2)
    s.txt(x,y+106,"01    /    РЕЖИМ",17,HOT,710,true)
    s.txt(right,y+106,"02    /    КАРТА",17,HOT,710,true)
    var fixed:=choice in [2,4]
    var desc:="Маршрут задания" if fixed else "500 км" if choice==5 else "300 × 300 км" if choice==3 else "60 × 60 км"
    s.txt(e-260.,y+106,desc,17,BLUE,590,false,260,HORIZONTAL_ALIGNMENT_RIGHT)
    var icons:=["plane","compass","trophy","warehouse","calendar-days","users-round"]
    var modes:=[0,1,5,2,3,4]
    for i in modes.size():
        var m:int=modes[i]
        var key:="mode_"+str(m)
        var r:=Rect2(x,y+123.+i*73.,w1,65.)
        var chosen:=choice==m
        s.zone(key,r)
        panel(s,r,chosen,s.down==key,false,12.,6.)
        var c:=r.get_center()
        s.ico(icons[m],x+40.,c.y,29,HOT if chosen else BLUE)
        s.txt(x+71,c.y-2,TITLES[m],20 if w1>400. else 18,HOT if chosen else ICE,690)
        var hint:String=HINTS[m]
        if m==4 and s.game.mission>=0:hint=s.CATALOG.MISSIONS[s.game.mission][0]
        s.txt(x+70,c.y+19,hint,15,BLUE,520,false,w1-128.)
        if chosen:s.ico("check",x+w1-38,c.y,24,HOT)
        elif m==4:s.ico("chevron-right",x+w1-38,c.y,22,BLUE)
    var hero:=Rect2(right,y+123,w2,237.)
    Metal.landscape(s,hero,Maps[region],10.)
    s.fade(hero,Color("060d1800"),Color("050910f9"))
    Metal.rim(s,hero,10.,Color("b1ceed70"),1.2)
    var city:String=Regions.NAMES[region]
    if choice==5:city=ROUTES[region][0]+"   —   "+ROUTES[region][1]
    s.txt(right+24.,hero.end.y-56.,city.to_upper(),36,ICE,800,true)
    var subtitle:String=["5 очков за вылет. Самолёт или база — 1, три машины — 1.","Свободный маршрут, тренировка и фигуры пилотажа.","Пройди все ворота по порядку.","20 баз   /   300 × 300 км   /   Пополнение дома",s.CATALOG.MISSIONS[maxi(0,s.game.mission)][0],"Сопроводи лайнер до следующего города."][choice]
    if choice==3:
        var variant:int=s.game.sortie.preset(craft).fab
        subtitle=["20 баз    /    ¼ базы за попадание    /    −90 км/ч","20 баз    /    ½ базы за попадание    /    −400 км/ч","20 баз    /    1 попадание уничтожает базу"][variant]
    s.txt(right+24.,hero.end.y-23.,subtitle,19,ICE,520,false,w2-42.)
    var gap:=10.
    var tw:=(w2-4.*gap)/5.
    for i in 5:
        var r:=Rect2(right+i*(tw+gap),y+374.,tw,103.)
        var key:="map_"+str(i)
        var selected:=region==i
        Metal.landscape(s,r,Maps[i],7.)
        s.fade(r,Color("0a122000"),Color("050810f4"))
        if fixed and not selected:s.draw_rect(r,Color("071120a6"))
        if not fixed:s.zone(key,r)
        Metal.rim(s,r,7.,HOT if selected else Color("b4d7f555"),2.3 if selected else 1.)
        s.txt(r.position.x,r.end.y-14.,Regions.NAMES[i],16 if tw>132 else 14,HOT if selected else ICE,680,false,tw,s.ALIGN)
        if selected:
            s.draw_circle(r.end-Vector2(18,85),11,Color("0a1119f0"),true,-1.,true)
            s.ico("check",r.end.x-18,r.end.y-85,17,HOT)
    if choice==5 and s.game.can_resume_leg():
        var save:Dictionary=s.game.escort_save
        _label(s,Rect2(right,y+498,w2,53),"resume_leg","Продолжить   /   "+Regions.NAMES[save.region]+"   /   осталось %d км"%ceili((500000.-save.metres)/1000.))
    elif choice==3:
        var kit=s.game.sortie
        var pick:int=kit.preset(craft).fab
        var fw:=(w2-20.)/3.
        for n in 3:
            var fr:=Rect2(right+n*(fw+10.),y+498,fw,53)
            var key:="fab_"+str(n)
            s.zone(key,fr)
            panel(s,fr,pick==n,s.down==key,false,10.,7.)
            s.txt(fr.position.x,fr.position.y+33.,kit.FAB[n]+"    × "+str(kit.STOCK[n]),18,HOT if n==pick else ICE,740,true,fw,s.ALIGN)
    elif choice==0:
        var grade:int=clampi(int(s.game.service.get("rival_grade",1)),0,3)
        var kit=s.game.sortie
        var slot_w:float=(w2-16.)/3. if Fleet.bomber(craft) else (w2-8.)*.5
        _label(s,Rect2(right,y+498,slot_w,53),"bot_grade","Боты  /  "+Rules.GRADES[grade]+"  ›")
        _label(s,Rect2(right+slot_w+8.,y+498,slot_w,53),"realism",kit.REALISM[kit.data.realism]+"  ›")
        if Fleet.bomber(craft):
            var fab:int=kit.preset(craft).fab
            _label(s,Rect2(right+slot_w*2+16.,y+498,slot_w,53),"mixed_fab",kit.FAB[fab]+"  ×"+str(kit.MIXED[fab])+"  ›")
    elif choice==1:
        _label(s,Rect2(right,y+498,w2,53),"spawn","Старт    /    "+s.game.START_LABELS[start_point]+"     ›")
    else:
        var note:String=["3 попытки","Отработка манёвров","Трасса в Альпах","Доступны все истребители","Карта привязана к заданию","Сохранение каждые 10 км    /    около 37 мин"][choice]
        s.ico("radio",right+14.,y+528.,26,BLUE)
        s.txt(right+42.,y+534.,note,17,BLUE,550)
    s.draw_line(Vector2(x,y+574.),Vector2(e,y+574.),Color("c7d7f639"),1.)
    var bottom:=y+592.
    _label(s,Rect2(x,bottom,w1,62),"craft",Fleet.NAMES[craft]+"     ›")
    if (choice==3 and not Fleet.bomber(craft)) or (choice==5 and not Fleet.jet(craft)):
        s.txt(right,bottom+38,"Выбери подходящий борт слева",19,HOT)
    else:
        _label(s,Rect2(right,bottom,w2-340.,62.),"ops","ОСНАЩЕНИЕ    /    "+Fleet.NAMES[craft])
        _label(s,Rect2(e-326.,bottom,326.,62.),"launch","НАЧАТЬ ВЫЛЕТ    »",true)

static func operations(s):
    s.draw_rect(Rect2(Vector2.ZERO,s.size),Color("070d16a2"))
    var x:float=s.cx-408.
    var y:float=s.cy-251.
    panel(s,Rect2(x,y,816,502),false,false,false,0.,15.)
    s.txt(x+38,y+58,"СОБЫТИЯ",31,ICE,810,true)
    s.zone("back",Rect2(x+740,y+12,62,62))
    s.ico("x",x+771,y+42,30)
    var links:=["escort","board","plus","maps","career","credits"]
    var labels:=["СОПРОВОЖДЕНИЕ BOEING","МИССИИ","ВЫЛЕТЫ +","КАРТЫ","КАРЬЕРА","ОБ ИГРЕ"]
    var notes:=["Между городами  •  500 км","Выбрать задание","Школа пилотажа и испытания","Районы и модель полёта","Досье и мастерская","Авторы и лицензии"]
    for i in 6:
        var r:=Rect2(x+34+(i%2)*381,y+94+130*int(i/2.),364,111)
        s.zone(links[i],r)
        Metal.landscape(s,r,[4,0,1,2,3,5][i])
        s.fade(r,Color("050c1bba"),Color("070d19ee"))
        Metal.rim(s,r,9.,HOT if i==0 else Color("b1c6e381"),1.5)
        s.txt(r.position.x+20,r.position.y+57,labels[i],21,ICE,750,true)
        s.txt(r.position.x+20,r.position.y+85,notes[i],17,BLUE,540)
