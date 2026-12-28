extends "res://field_mesh.gd"
## Союзная стоянка. Свободный сквозной проход идёт по оси Z через
## палатку с медиком. Снаружи и внутри используется одна сетка преград.
const PAD:=Vector3(76.,0.,616.)
const MEDIC:=Vector3(67.,0.,628.)
const FONT=preload("res://assets/fonts/NotoSansDisplay-Bold.ttf")
var medic:=MEDIC
var _face:=Node3D.new()

func blocked(world:Vector3)->bool:
 var p:=world-medic
 if p.y>13. or absf(p.x)>30. or absf(p.z)>21.:return false
 return _blocked(p)

func _cross(p:Vector3,r:float,bg:Color,t:Color):
 _panel(p,R*r,U*r,bg)
 _panel(p+Z*.009,R*r*.76,U*r*.245,t)
 _panel(p+Z*.009,R*r*.245,U*r*.76,t)

func _sign(p:Vector3,value:String,size:float,tint:=LIGHT):
 var label:=Label3D.new()
 label.font=FONT
 label.font_size=96
 label.pixel_size=size/96.
 label.outline_size=0
 label.modulate=tint
 label.position=p
 label.text=value
 label.alpha_cut=Label3D.ALPHA_CUT_DISCARD
 label.visibility_range_end=88.
 label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 add_child(label)

func _crate(p:Vector3,t:Color,aid:=false):
 var box:=p+U*.27
 _box(box,Vector3(.93,.54,.63),t,true)
 _box(box+U*.224,Vector3(.98,.114,.67),t.lightened(.055))
 for side in [-.35,.35]:
  _box(box+R*float(side),Vector3(.079,.575,.684),DARK)
  _box(box+R*float(side)+Vector3(0,.15,.348),Vector3(.099,.098,.019),STEEL)
 _box(box+Vector3(0.,-.015,.323),Vector3(.23,.059,.03),DARK)
 if aid:_cross(box+Z*.34,.132,TEAL,LIGHT)
 if p.y<.1:_shade(p+Vector3(.08,0,-.12),1.2,.73)

func _post(p:Vector3,h:float,th:=.066):
 _line(p,p+U*h,th,POLE)
 _solid(p+U*h*.5,Vector3(th*2.,h,th*2.))
 _line(p+U*(h-.17),p+U*(h-.09),th+.015,STEEL)

func _garland(a:Vector3,b:Vector3):
 var n:=ceili(a.distance_to(b)/.85)
 var prev:=a
 for i in range(1,n+1):
  var w:=float(i)/n
  var p:=a.lerp(b,w)-U*(.56*4.*w*(1.-w))
  _line(prev,p,.011,DARK,3)
  if i!=n:
   _box(p-U*.08,Vector3(.051,.17,.051),DARK)
   _line(p-U*.14,p-U*.26,.059,LAMP)
  prev=p

func _canvas_tent(p:Vector3,w:float,d:float,eave:float,rise:float,tint:Color,clinic:=false):
 # Ширина проёма постоянна на всём пути от переднего до заднего полога.
 var opening:=1.26 if clinic else .93
 var ridge:=p+U*(eave+rise)
 var seam:=tint.darkened(.34)
 for s in [-1,1]:
  var x:=R*float(s)
  var z:=Z*float(s)
  var wing:=p+x*w
  var lip:=wing+U*eave
  var roof_edge:=lip+x*.23-U*.07
  var end:=Z*(d+.18)
  var roof:=tint if s<0 else tint.darkened(.18)
  _quad(ridge-end,ridge+end,roof_edge+end,roof_edge-end,roof)
  _panel(roof_edge,Z*(d+.19),U*.088,seam)
  for i in 5:
   var y:=end*(float(i)*.5-1.)
   _line(ridge+y,roof_edge+y,.031,seam)
   _line(lip+y*.935-U*.045,ridge+y*.935-U*.045,.047,POLE)
  for j in 8:
   var h:=eave+rise*(.95-float(j)*.125)
   var q:=p+x*w*((float(j)+.5)*.125)
   _solid(q+U*(h-.05),Vector3(w*.125,.265,d*2.))
   for side in [-1.,1.]:
    _solid(q+Z*(d*float(side))+U*(h+eave)*.5,Vector3(w*.125,h-eave,.13))
  _solid(wing+U*eave*.5,Vector3(.115,eave,d*2.))
  _panel(wing+U*eave*.5,Z*d,U*eave*.5,tint.darkened(.23))
  for j in 5:
   var side:=wing+Z*d*(float(j)*.5-1.)
   _line(side,side+U*eave,.06,POLE)
   if j%2==0:
    var guy:=side+x*1.14
    _line(side+U*eave,guy,.012,Color("d4b87d"),3)
    _line(guy,guy+U*.18,.052,WOOD)
  # Ткань обоих фронтонов, стойки и скатанные пологи.
  var front:=p+z*d
  _quad(front-R*w+U*eave,front+R*w+U*eave,ridge+z*d,ridge+z*d,tint.darkened(.10))
  for sign_x in [-1,1]:
   var u:=R*float(sign_x)
   var drape:=front+u*(opening+w)*.5
   var delta:=u*(w-opening)
   _solid(drape+U*eave*.5,Vector3(w-opening,eave,.14))
   _panel(drape+U*eave*.5,delta*.5,U*eave*.5,tint)
   _panel(drape+U*.22+z*.035,delta*.5,U*.22,seam)
   for j in 9:
    var q:=front+u*opening+delta*float(j)/9.
    var curl:=z*(.018 if j%2==0 else .058)
    _quad(q+curl,q+delta/9.+curl,q+delta/9.+U*eave+z*.012,q+U*eave+z*.012,tint.darkened(.022*float((j+3)%5)))
   var flap:=front+u*opening
   _line(flap,flap+U*eave,.084,POLE)
   _line(flap+u*.14+z*.11,flap+u*.14+z*.11+U*eave,.128,tint.darkened(.19),7)
   for h in [.48,1.76]:_line(flap+u*.14+z*.11+U*float(h),flap+u*.14+z*.11+U*(float(h)+.087),.138,POLE)
  _line(front-R*w+U*eave,front+R*w+U*eave,.052,POLE)

  if clinic:
   for side in [-1,1]:
    var offset:=front+R*(2.84*float(side))+U*1.43+z*.104
    _panel(offset,R*.87,U*.84,TEAL)
    _panel(offset+z*.016,R*.59,U*.185,LIGHT)
    _panel(offset+z*.016,R*.185,U*.59,LIGHT)
  for i in 4:
   var win:=wing+Z*(i-1.5)*d*.5+U*1.43
   _panel(win-x*.022,Z*.58,U*.412,seam)
   _panel(win-x*.039,Z*.504,U*.336,Color("869d98"))
   _panel(win-x*.046+U*.141,Z*.497,U*.172,Color("96afad"))
   _panel(win-x*.05,Z*.506,U*.022,tint)
   _panel(win-x*.05,Z*.021,U*.336,tint)
   _panel(win+x*.022,Z*.58,U*.412,seam)
   _panel(win+x*.039,Z*.504,U*.336,Color("425555"))
   _panel(win+x*.05,Z*.506,U*.022,tint)
   _panel(win+x*.05,Z*.021,U*.336,tint)
   _line(win+U*.42-Z*.62,win+U*.42+Z*.62,.082,tint)
 _line(ridge-Z*(d+.2),ridge+Z*(d+.2),.054,POLE)
 _shade(p+R*1.5-Z*1.5,w*1.8,d*1.8,.9)
 _shade(p,w*1.46,d*1.41,.84)
 # Стеллажи и кровати стоят на ровном деревянном настиле.
 _box(p+U*.022,Vector3(2.*w,.044,2.*d),POLE)
 var count:=ceili(d*6.)
 for i in count:
  _panel(p+Z*d*((i+.5)*2./count-1.)+U*.048,R*w,Z*(d/count-.007),WOOD.darkened(_rng.randf_range(.15,.24)))
 if clinic:
  var top:=p+U*(eave+.35)+Z*(d+.15)
  _box(top,Vector3(4.25,.78,.116),LIGHT)
  _panel(top+Z*.064,R*2.07,U*.34,TEAL)
  _sign(top+Z*.08,"МЕДПУНКТ",.673)
  for s in [-1.,1.]:
   var st:=p+R*1.48*float(s)+U*(eave-.164)+Z*(d+.085)
   _box(st,Vector3(.38,.132,.276),DARK)
   _box(st-U*.063,Vector3(.34,.105,.23),LAMP)
  _panel(p+U*.056,Z*(d-.14),R*.9,Color("4b644f"))
  for s in [-1.,1.]:_panel(p+U*.06+R*.81*float(s),Z*(d-.14),R*.021,Color("e5c27a"))

func _cot(p:Vector3):
 for s in [-1,1]:
  for side in [-1,1]:
   _line(p+Vector3(s*.474,.065,.875*side),p+Vector3(-s*.474,.53,.875*side),.034,STEEL)
  _box(p+Vector3(s*.487,.498,0.),Vector3(.06,.069,2.13),STEEL)
 _box(p+U*.535,Vector3(.956,.133,2.06),LIGHT)
 _box(p+U*.627+Z*.291,Vector3(.982,.082,1.52),Color("518374"))
 _box(p+U*.671-Z*.38,Vector3(.989,.063,.17),Color("b8ddd1"))
 _box(p+U*.682-Z*.733,Vector3(.76,.14,.42),Color("dcdac3"))
 _solid(p+U*.36,Vector3(1.,.72,2.11))
 _shade(p+U*.021,1.,1.66)
 var rod:=p+Vector3(-.55,0,-.8)
 _line(rod,rod+U*2.08,.018,STEEL)
 _line(rod+U*2.08,rod+U*2.08-R*.19,.012,DARK)
 _line(rod+U*2.08-R*.19,rod+U*1.98-R*.19,.009,DARK)
 _box(rod+U*1.83-R*.19,Vector3(.18,.286,.07),Color("cfdfdb"))
 _box(rod+U*1.78-R*.19,Vector3(.18,.17,.073),Color("98c5c6"))
 _line(rod+U*1.67-R*.19,rod+U*.73-R*.13,.008,LIGHT)

func _table(p:Vector3):
 _box(p+U*.92,Vector3(1.86,.099,.81),Color("ac895f"))
 for x in [-.84,.84]:
  for z in [-.322,.322]:
   _box(p+Vector3(x,.46,z),Vector3(.071,.92,.071),POLE)
 _solid(p+U*.49,Vector3(1.87,.98,.82))
 _shade(p+U*.022,1.54,.9)

func _supplies(p:Vector3):
 for j in 5:
  var h:=.126+.018*(j%3)
  var jar:=p+R*.131*j
  var tint:Color=[Color("643e25"),Color("cbe4e2"),Color("5c7156")][j%3]
  _line(jar,jar+U*h,.043,tint,7)
  _line(jar+U*(h*.22),jar+U*(h*.76),.045,LIGHT,7)
  _line(jar+U*h,jar+U*(h+.034),.038,TEAL,7)

func _clinic():
 _cot(Vector3(-2.87,0,1.83))
 _cot(Vector3(-2.87,0,-1.62))
 _cot(Vector3(3.21,0,1.93))
 var p:=Vector3(1.9,0,-1.18)
 _table(p)
 _box(p+Vector3(.46,1.148,0.),Vector3(.67,.362,.34),Color("286b51"))
 _box(p+Vector3(.46,1.332,0.),Vector3(.69,.06,.36),STEEL)
 _cross(p+Vector3(.46,1.165,.174),.112,TEAL,LIGHT)
 _box(p+Vector3(-.41,.986,.1),Vector3(.33,.018,.4),DARK)
 _box(p+Vector3(-.41,.998,.1),Vector3(.30,.011,.35),LIGHT)
 for i in 6:_panel(p+Vector3(-.41,1.006,i*.035+.036),R*.112,Z*.006,STEEL)
 _supplies(p+Vector3(-.77,.972,-.24))
 # Полка за медиком.
 var s:=Vector3(2.84,0,-3.62)
 _solid(s+U*.93,Vector3(2.36,1.88,.59))
 for x in [-1.17,0.,1.17]:_box(s+R*float(x)+U*.96,Vector3(.06,1.92,.58),POLE)
 for i in 3:
  var shelf:=s+U*(.56*i+.201)
  _box(shelf,Vector3(2.42,.054,.57),WOOD)
  _box(shelf+R*.62+U*.242,Vector3(.93,.43,.48),MOSS if i!=1 else STEEL)
  _box(shelf+R*.62+U*.398,Vector3(.97,.071,.51),DARK)
  _cross(shelf+Vector3(.62,.226,.255),.122,TEAL,LIGHT)
  _supplies(shelf+Vector3(-.903,.03,.13))
 for i in [-2.64,.0,2.64]:
  var lamp:=Vector3(0,2.753,i)
  _line(lamp,lamp+U*1.38,.021,DARK)
  _box(lamp,Vector3(1.04,.126,.19),POLE)
  _box(lamp-U*.067,Vector3(.985,.074,.178),LAMP)
 _medic_model(Vector3(1.482,.057,-1.901))

func _medic_model(p:Vector3):
 # Полевой медик выполнен в том же стиле, что и персонажи в посёлке.
 var b:=Figure.Builder.new()
 var green:=Color("367460")
 var skin:=Color("bc8468")
 for s in [-1.,1.]:
  var side:=R*float(s)
  b.block(side*.125+U*.071+Z*.04,Vector3(.156,.148,.286),DARK)
  b.block(side*.12+U*.468,Vector3(.184,.78,.226),MOSS,.34,1.1)
  b.block(side*.12+U*.187,Vector3(.196,.104,.235),DARK)
  b.block(side*.12+U*.47+Z*.08,Vector3(.129,.18,.103),Color("686e58"))
  b.block(side*.26+Vector3(0,1.28,.016),Vector3(.155,.351,.173),green,.48,1.,-.246)
  b.block(side*.26+Vector3(0,1.273,.018),Vector3(.163,.132,.187),LIGHT,.5,1.,-.246)
  b.block(side*.26+Vector3(0,1.273,.116),Vector3(.081,.025,.014),TEAL)
  b.block(side*.26+Vector3(0,1.273,.116),Vector3(.027,.083,.013),TEAL)
  b.block(side*.235+Vector3(0,1.088,.18),Vector3(.127,.297,.133),green,.49,.93,-1.07)
  b.block(side*.177+Vector3(0,1.034,.283),Vector3(.113,.148,.139),Color("80bdbe"),.72,.92)
 b.block(U*.953,Vector3(.416,.286,.287),green,.34,.93)
 b.block(U*1.247,Vector3(.427,.455,.259),green,.45,1.06)
 b.block(U*1.023,Vector3(.427,.087,.296),DARK)
 b.block(U*1.252+Z*.141,Vector3(.016,.372,.012),MINT)
 b.block(Vector3(-.1,1.317,.145),Vector3(.14,.08,.011),LIGHT)
 b.block(Vector3(-.1,1.317,.152),Vector3(.087,.027,.014),TEAL)
 b.block(Vector3(-.1,1.317,.152),Vector3(.027,.072,.014),TEAL)
 b.block(U*1.473,Vector3(.152,.163,.147),skin,.6)
 var face:=Figure.Builder.new()
 face.block(U*1.619,Vector3(.218,.264,.216),skin,.55,1.09)
 face.block(U*1.731,Vector3(.278,.127,.293),green,.63,.94)
 face.block(U*1.692+Z*.111,Vector3(.242,.032,.136),green)
 face.block(U*1.732+Z*.15,Vector3(.063,.021,.014),LIGHT)
 face.block(U*1.732+Z*.15,Vector3(.021,.061,.014),LIGHT)
 face.block(U*1.563+Z*.068,Vector3(.194,.126,.135),Color("c5dcdb"),.5,1.1)
 for sign_x in [-1.,1.]:
  var eye:=R*.05*float(sign_x)
  face.block(eye+U*1.652+Z*.108,Vector3(.053,.01,.015),POLE)
  face.block(eye+U*1.638+Z*.112,Vector3(.031,.01,.01),Color("211a14"))
 var node:=MeshInstance3D.new()
 node.mesh=b.bake(Figure._mat())
 node.position=p
 node.rotation.y=-.339
 node.visibility_range_end=82.
 add_child(node)
 # Шея служит точкой поворота головы, медик смотрит на вошедшего игрока.
 node.add_child(_face)
 _face.position=U*1.51
 var mask:=MeshInstance3D.new()
 mask.mesh=face.bake(Figure._mat())
 mask.position=-_face.position
 mask.visibility_range_end=81.
 _face.add_child(mask)
 _solid(p+U*.91,Vector3(.66,1.81,.49))
 _shade(p,.59,.63)

func _process(delta:float):
 if not visible:return
 var camera:=get_viewport().get_camera_3d()
 if camera==null:return
 var q:=camera.global_position
 if q.distance_squared_to(medic)>128.:return
 var local:=_face.get_parent_node_3d().to_local(q)-_face.position
 var yaw:=clampf(atan2(local.x,local.z),-1.15,1.15) if local.z>-.3 else 0.
 _face.rotation.y=lerp_angle(_face.rotation.y,yaw,minf(1.,delta*5.))
 _face.rotation.x=lerpf(_face.rotation.x,clampf(-local.y*.33,-.32,.19),minf(1.,delta*5.))

func _flags():
 for side in [-1.,1.]:
  var stem:=Vector3(side*5.1,0.,7.14)
  _post(stem,5.75,.058)
  var base:=stem+U*5.412
  for i in 12:
   var a:=base+R*float(side)*i*.173+Z*.17*sin(float(i)*.67)-U*.016*i
   var b:=base+R*float(side)*(i+1)*.173+Z*.17*sin((i+1.)*.67)-U*.016*(i+1)
   var shade:=.08*(1.-sin(float(i)*.67))
   var tint:=TEAL.darkened(shade)
   _quad(a,b,b-U*1.26,a-U*1.26,tint)
   var tall:=i==5 or i==6
   if i>=3 and i<=8:
    var height:=U*(.971 if tall else .314)
    var center:=Z*.012-U*.63
    _quad(a+center-height*.5,b+center-height*.5,b+center+height*.5,a+center+height*.5,LIGHT.darkened(shade))
  _shade(stem,.51,.5)
  _crate(stem+Z*.452,MOSS,true)
  _crate(stem+Z*.452+U*.565,Color("817b59"))
  _crate(stem+Z*.452+R*float(side)*1.055,MOSS)
  _garland(stem+U*3.97,Vector3(side*4.43,2.87,4.21))
 _garland(Vector3(-5.1,4.55,7.14),Vector3(5.1,4.55,7.14))

func _yard():
 _canvas_tent(Vector3(-9.51,0,-.34),2.88,3.83,2.01,1.236,Color("76805a"))
 _canvas_tent(Vector3(9.78,0,1.22),2.87,3.48,2.04,1.174,Color("77765c"))
 _cot(Vector3(-11.25,0,-.18))
 _cot(Vector3(-7.74,0,1.28))
 _table(Vector3(11.45,0,2.057))
 _crate(Vector3(8.02,.051,.77),MOSS)
 _crate(Vector3(8.02,.613,.77),STEEL)
 _flags()
 for side in [-1.,1.]:
  _crate(Vector3(side*3.862,0.,4.59),MOSS)
  _crate(Vector3(side*2.848,0.,4.59),Color("84704e"),true)
  _crate(Vector3(side*2.848,.559,4.59),TEAL,true)
  _crate(Vector3(side*3.862,0.,5.31),MOSS)
  _line(Vector3(side*1.35,.043,4.06),Vector3(side*1.35,.043,11.44),.045,POLE)
  var depot:=Vector3(side*9.18,0.,9.9)
  _table(depot)
  _crate(depot+U*.973,MOSS)
  for n in 3:
   var barrel:=depot+Vector3(1.564+.735*(n%2),0.,(n/2)*.718)
   _solid(barrel+U*.44,Vector3(.687,.923,.687))
   _shade(barrel,.73,.77)
   _line(barrel,barrel+U*.923,.335,Color("516962"),10)
   for h in [.084,.81]:_line(barrel+U*float(h),barrel+U*(float(h)+.07),.348,DARK,10)
 for i in 23:
  var plank:=Vector3(0,.028,4.195+i*.32)
  _box(plank,Vector3(2.681,.049,.309),WOOD.lightened(_rng.randf_range(.0,.148)))
  for s in [-1.,1.]:
   _panel(plank+R*1.182*float(s)+U*.027,R*.016,Z*.016,POLE)
 _shade(Vector3(.41,.0,7.1),2.34,6.52,.52)
 for i in range(-4,5):
  if abs(i)<2:continue
  var step:=Vector3(i*2.886,0,12.25)
  _post(step,1.206,.073)
  if i not in [-2,4]:
   for h in [.367,.866]:
    _box(step+R*1.443+U*float(h),Vector3(2.886,.142,.082),WOOD)
   _solid(step+R*1.443+U*.512,Vector3(2.886,1.018,.089))
 _sign(Vector3(-9.51,2.445,3.596),"ОТДЫХ",.426)
 _sign(Vector3(9.744,2.443,4.795),"СКЛАД",.426)

func _landing_area():
 var base:=PAD-medic+U*.072
 var amber:=Color("ffc15b")
 _box(base-U*.083,Vector3(9.77,.16,9.77),DARK)
 # Невысокий настил. Геометрия знака и разметки лежит на самом настиле.
 for j in 20:
  var slab:=base+Z*(j-9.5)*.49
  _box(slab,Vector3(9.8,.124,.482),DARK.lightened(_rng.randf_range(.04,.12)))
  for x in [-4.56,-2.27,0.,2.27,4.56]:
   _line(slab+R*float(x),slab+R*float(x)+U*.068,.048,STEEL)
 var p:=base+U*.077
 for i in 48:
  var a:=R.rotated(U,i*TAU/48.)
  var b:=R.rotated(U,(i+1)*TAU/48.)
  _quad(p+a*3.59,p+b*3.59,p+b*3.94,p+a*3.94,amber)
 _box(p,Vector3(2.42,.022,.56),LIGHT)
 for side in [-1.,1.]:
  _box(p+R*float(side)*1.41,Vector3(.59,.022,4.06),LIGHT)
  for end in [-1.,1.]:
   var corner:=base+Vector3(side*4.74,0.,end*4.74)
   _line(corner,corner+U*.21,.156,STEEL)
   _line(corner+U*.21,corner+U*.34,.11,LAMP,8)
   _box(corner-U*.01-R*float(side)*.91+U*.09,Vector3(1.81,.018,.13),amber)
   _box(corner-Z*float(end)*.91+U*.08,Vector3(.13,.018,1.81),amber)
 var stem:=base+Vector3(6.,0.,-.7)
 _post(stem,5.6)
 for i in 6:
  var a:=stem+U*5.2+Vector3(i*.392,-i*i*.017,i*.055)
  var b:=stem+U*5.2+Vector3((i+1)*.392,-(i+1)*(i+1)*.017,(i+1)*.055)
  _line(a,b,.36-.04*i,Color("d96226") if i%2==0 else LIGHT,10)
 for i in 3:
  var stack:=base+Vector3(6.51+i*.89,0,3.8)
  for j in i+1:_prop(CRATE,stack+U*.301*j)
 _sign(base+Vector3(7.7,1.48,3.8),"ПОПОЛНЕНИЕ",.262)
 _box(base+Vector3(7.7,1.48,3.743),Vector3(2.4,.51,.05),DARK)
 for i in [6.68,8.72]:_post(base+Vector3(i,0.,3.71),1.68)

func _tower(p:Vector3):
 var deck:=p+U*4.65
 _shade(p+Vector3(1.,0.,-.61),5.4,4.27)
 _box(deck,Vector3(4.,.23,4.),WOOD,true)
 for i in 4:
  var outward:=R.rotated(U,i*PI*.5)
  var edge:=Z.rotated(U,i*PI*.5)
  var corner:=p+outward*1.72-edge*1.72
  _post(corner,7.12,.154)
  _line(corner+U*.24,corner+edge*3.44+U*4.45,.107,WOOD,4)
  _line(corner+edge*3.44+U*.24,corner+U*4.45,.107,WOOD,4)
  _solid(p+outward*1.72+U*2.96,outward.abs()*.24+edge.abs()*3.54+U*5.84)
  for j in 6:
   _box(deck+outward*1.72+U*(.18+.181*j),outward.abs()*.13+edge.abs()*3.48+U*.173,WOOD.darkened(.1+.1*sin(j)))
  _line(corner+U*7.,corner+edge*3.44+U*7.,.146,DARK,4)
  _quad(deck+outward*2.25+edge*2.25+U*2.44,deck+outward*2.25-edge*2.25+U*2.44,deck+U*3.36,deck+U*3.36,MOSS.darkened(.1*i))
  _box(deck+outward*1.87+U*2.06,Vector3(.41,.21,.41),DARK)
  _box(deck+outward*2.09+U*2.06,outward.abs()*.03+edge.abs()*.36+U*.162,LAMP)
 _solid(deck+U*2.71,Vector3(4.24,.72,4.24))
 for edge in [-.46,.46]:
  _line(p+R*float(edge)+Z*2.63,deck+R*float(edge)+Z*2.02,.051,DARK)
 for j in 15:
  var rung:=p.lerp(deck,j/15.)+Z*(2.63-.61*j/15.)
  _line(rung-R*.46,rung+R*.46,.046,STEEL)
 _solid(p+Vector3(0.,2.32,2.29),Vector3(.93,4.68,.39))

func _service_yard():
 _landing_area()
 _tower(Vector3(-20.,0.,11.2))
 _canvas_tent(Vector3(-20.2,0.,-1.),3.83,4.2,2.14,1.41,Color("6d7159"))
 _sign(Vector3(-20.2,2.54,3.32),"МАСТЕРСКАЯ",.38)
 _table(Vector3(-22.68,0.,-2.24))
 _prop("old_military_compressor",Vector3(-17.7,0.,1.46),-.12)
 _prop("old_military_compressor",Vector3(-15.27,0.,9.2),1.1)
 for i in 3:
  _prop(CAN,Vector3(-17.32-i*.49,0.,3.56),-i*.12,Vector3.ONE*1.17)
  _prop(CRATE,Vector3(-22.5,.301*i,1.8))
  _prop(CRATE,Vector3(-6.34,.301*i,9.73))
 _canvas_tent(Vector3(-20.2,0.,-12.5),3.22,3.56,2.07,1.36,Color("897c58"))
 _sign(Vector3(-20.2,2.54,-8.84),"РЕЗЕРВ",.41)
 for i in 4:
  _cot(Vector3(-22.24 if i%2==0 else -18.24,0.,-14.+3.*(i/2)))
 # Открытый ремонтный навес и две стоянки.
 var bay:=Vector3(-8.97,0.,-12.48)
 _shade(bay,7.,6.73)
 for s in [-1.,1.]:
  for end in [-1.,1.]:_post(bay+Vector3(s*4.13,0,end*3.92),3.52,.092)
  _line(bay+Vector3(s*4.13,3.24,3.92),bay+Vector3(s*4.13,3.24,-3.92),.08,WOOD)
 _box(bay+U*3.42,Vector3(8.99,.172,8.63),MOSS,true)
 for i in 30:
  _line(bay+Vector3(-4.35+i*.3,3.52,4.29),bay+Vector3(-4.35+i*.3,3.52,-4.29),.058,DARK,4)
 for i in 2:
  var truck:=preload("res://vehicle.gd").new()
  truck.setup(1)
  add_child(truck)
  truck.rotation.y=PI
  truck.position=bay+R*(i-.5)*3.88
  _solid(truck.position+U*1.18,Vector3(2.48,2.42,5.67))
  for node in truck.get_children():node.visibility_range_end=156.
 for i in 9:
  var wall:=Vector3(18.64,0.,-4.3+i*1.79)
  _prop(BLOCK,wall,PI*.5,Vector3.ONE*1.14)
 for i in 5:
  _prop(BLOCK,Vector3(-24.77,0.,6.08+i*2.),PI*.5,Vector3.ONE*1.25)
 for sign_x in [-1.,1.]:
  var stem:=Vector3(sign_x*4.78,0.,15.11)
  _post(stem,3.84,.113)
  _box(stem+U*3.56,Vector3(.61,.33,.28),DARK)
  _box(stem+U*3.56+Z*.15,Vector3(.52,.245,.031),LAMP)
  for i in 6:
   _prop(BLOCK,Vector3(sign_x*(5.72+1.91*i),0.,15.78),sign_x*.026,Vector3.ONE*1.21)
  _garland(stem+U*3.56,Vector3(sign_x*5.1,4.17,7.14))
 _garland(Vector3(-20.,5.73,9.45),Vector3(-5.1,4.48,7.14))
 for i in 4:
  _prop(CAN,Vector3(7.94+.49*i,0.,11.64),.25*i)
 _place_props("Camp",163.)

func _ready():
 position=medic
 _rng.seed=92726
 _canvas_tent(Vector3.ZERO,4.4,4.,2.52,1.573,CANVAS,true)
 _clinic()
 _yard()
 _service_yard()
 var mat:=ShaderMaterial.new()
 mat.shader=Shader.new()
 mat.shader.code="""
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 local;
void vertex() {
 local=VERTEX;
 // Волна проходит по ткани двух флагов вплоть до свободного края.
 float u=abs(VERTEX.x)-5.10;
 if (u>0. && u<2.10 && VERTEX.y>4. && abs(VERTEX.z-7.14)<.25) {
  VERTEX.z+=.085*u*sin(TIME*3.1-u*5.6);
  VERTEX.y+=.043*u*sin(TIME*2.3-u*3.4);
 }
}
void fragment() {
 float detail=texture(grain,UV*.35).g;
 float patch=texture(grain,UV*.043).g;
 float light=.674+.69*detail+.33*patch;
 float interior=(1.-smoothstep(3.88,4.1,abs(local.z)))*(1.-smoothstep(4.29,4.49,abs(local.x)));
 light*=1.-.24*(1.-smoothstep(.0,.56,local.y));
 light*=1.-.16*interior;
 if (abs(abs(local.z)-4.)<.08 && local.y<2.52) {
   light*=.954+.051*sin(local.x*17.+.24*sin(local.y*2.3));
 }
 ALBEDO=COLOR.rgb*light;
}
"""
 mat.set_shader_parameter("grain",preload("res://assets/pad/asphalt.jpg"))
 _flush(mat,445.,"FieldHospital")
