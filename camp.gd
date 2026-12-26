extends Node3D
## Союзная стоянка. Свободный сквозной проход идёт по оси Z через
## палатку с медиком. Снаружи и внутри используется одна сетка преград.
const R:=Vector3.RIGHT
const U:=Vector3.UP
const Z:=Vector3.BACK
const MOSS:=Color("51583c")
const LIGHT:=Color("f6f1db")
const CANVAS:=Color("b19c71")
const WOOD:=Color("896446")
const POLE:=Color("473e32")
const TEAL:=Color("007352")
const MINT:=Color("3fa37e")
const STEEL:=Color("697877")
const DARK:=Color("242e2b")
const LAMP:=Color("fff1b7")
const MEDIC:=Vector3(67.,0.,628.)
const FONT=preload("res://assets/fonts/NotoSansDisplay-Bold.ttf")
const Figure=preload("res://scout_model.gd")
var medic:=MEDIC
var _rng:=RandomNumberGenerator.new()
var _solids:Dictionary={}
var _face:=Node3D.new()
var _points:=PackedVector3Array()
var _color:=PackedColorArray()
var _uv:=PackedVector2Array()
var _index:=PackedInt32Array()
var _shadows:=PackedVector3Array()
var _opacity:=PackedColorArray()

func _cell(p:Vector3)->Vector2i:
 return Vector2i(floori(p.x*.5),floori(p.z*.5))

func _solid(p:Vector3,size:Vector3):
 var bounds:=AABB(p-size*.5,size).grow(.06)
 var a:=_cell(bounds.position)
 var b:=_cell(bounds.end)
 for i in range(a.x,b.x+1):
  for j in range(a.y,b.y+1):
   var key:=Vector2i(i,j)
   if not _solids.has(key):_solids[key]=[]
   _solids[key].append(bounds)

func blocked(world:Vector3)->bool:
 var p:=world-medic
 if p.y>6.4 or absf(p.x)>16. or p.z< -8. or p.z>16.:return false
 for box:AABB in _solids.get(_cell(p),[]):
  if box.has_point(p):return true
 return false

func _quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,color:Color):
 var i:=_points.size()
 _points.append_array([a,b,c,d])
 _color.append_array([color,color,color,color])
 var u:=(b-a).normalized()
 var v:=(d-a).normalized()
 for x in [a,b,c,d]:_uv.append(Vector2(u.dot(x),v.dot(x)))
 _index.append_array([i,i+1,i+2,i,i+2,i+3])

func _panel(p:Vector3,r:Vector3,u:Vector3,t:Color):
 _quad(p-r-u,p+r-u,p+r+u,p-r+u,t)

func _box(p:Vector3,size:Vector3,t:Color,solid:=false):
 var x:=size.x*.5*R
 var y:=size.y*.5*U
 var z:=size.z*.5*Z
 _panel(p+z,x,y,t)
 _panel(p-z,x,y,t.darkened(.31))
 _panel(p+x,z,y,t.darkened(.21))
 _panel(p-x,z,y,t.darkened(.08))
 _panel(p+y,x,z,t.lightened(.11))
 _panel(p-y,x,z,t.darkened(.48))
 if solid:_solid(p,size)

func _line(a:Vector3,b:Vector3,r:float,t:Color,sides:=5):
 var aim:=(b-a).normalized()
 var normal:=aim.cross(R if absf(aim.x)<.8 else Z).normalized()*r
 for i in sides:
  var n:=normal.rotated(aim,TAU*i/sides)
  var m:=normal.rotated(aim,TAU*(i+1)/sides)
  _quad(a+n,b+n,b+m,a+m,t.darkened(.16+.16*(n.x-n.y*.7-n.z*.4)/r))
  _quad(a,a+n,a+m,a,t.darkened(.2))
  _quad(b,b+n,b+m,b,t.lightened(.05))

func _shade(p:Vector3,w:float,d:float,a:=.68):
 var base:=p+U*.033
 var ink:=Color(.033,.039,.037,a)
 var fade:=Color(.033,.039,.037,0.)
 for i in 12:
  var lo:=TAU*i/12.
  var hi:=TAU*(i+1)/12.
  _shadows.append_array([base,base+Vector3(w*sin(lo),0,d*cos(lo)),base+Vector3(w*sin(hi),0,d*cos(hi))])
  _opacity.append_array([ink,fade,fade])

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

func _ready():
 position=medic
 _rng.seed=92726
 _canvas_tent(Vector3.ZERO,4.4,4.,2.52,1.573,CANVAS,true)
 _clinic()
 _yard()
 var mesh:=ArrayMesh.new()
 var arr:=[]
 arr.resize(Mesh.ARRAY_MAX)
 arr[Mesh.ARRAY_VERTEX]=_points
 arr[Mesh.ARRAY_COLOR]=_color
 arr[Mesh.ARRAY_TEX_UV]=_uv
 arr[Mesh.ARRAY_INDEX]=_index
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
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
 mesh.surface_set_material(0,mat)
 var shadows:=[]
 shadows.resize(Mesh.ARRAY_MAX)
 shadows[Mesh.ARRAY_VERTEX]=_shadows
 shadows[Mesh.ARRAY_COLOR]=_opacity
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,shadows)
 mesh.surface_set_material(1,Figure._mat(true))
 var node:=MeshInstance3D.new()
 node.mesh=mesh
 node.visibility_range_end=415.
 node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 add_child(node)
 _points.clear()
 _color.clear()
 _uv.clear()
 _index.clear()
 _shadows.clear()
 _opacity.clear()
