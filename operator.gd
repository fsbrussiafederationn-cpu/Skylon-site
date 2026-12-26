extends Node3D
## Оператор в точке старта. Локальная ось взгляда −Z, ступни на уровне 0.
const Figure=preload("res://scout_model.gd")
const FABRIC:=Color("68704a")
const VEST:=Color("414a35")
const TAPE:=Color("249df9")
const WEBBING:=Color("9c8d63")
const FACE:=Color("b58360")
const INK:=Color("151b1c")
const BOOT:=Color("493c2e")
const GLOVES:=Color("393a31")
const METAL:=Color("5c686c")
const SKY:=Color("a7e4ff")
const F:=Vector3.FORWARD
const U:=Vector3.UP
const R:=Vector3.RIGHT

func _between(b,a:Vector3,c:Vector3,w:float,d:float,tint:Color,top:=1.):
 var start:int=b.points.size()
 b.block(Vector3.ZERO,Vector3(w,a.distance_to(c),d),tint,.56,top)
 var basis:=Basis(Quaternion(U,(c-a).normalized()))
 var mid:=(a+c)*.5
 for i in range(start,b.points.size()):b.points[i]=mid+basis*b.points[i]

func _ready():
 var b:=Figure.Builder.new()
 # Ботинки, карманы и наколенники.
 for side:int in [-1,1]:
  var x:=R*side
  var foot:=x*.183+F*.069*side
  b.block(foot+U*.026+F*.038,Vector3(.158,.052,.295),INK,.43,1.)
  b.block(foot+U*.088+F*.05,Vector3(.15,.105,.271),BOOT,.49,.93)
  b.block(foot+U*.157-F*.016,Vector3(.147,.153,.168),BOOT,.37)
  for j in 3:
   b.block(foot+U*(.107+j*.031)+F*(.102-j*.017),Vector3(.11,.014,.026),WEBBING,.4)
  var knee:=x*.147+U*.501+F*(.06*side+.045)
  var hip:=x*.088+U*.938
  _between(b,foot+U*.18,knee,.155,.177,FABRIC,1.08)
  _between(b,knee-U*.039,hip,.178,.187,FABRIC,1.22)
  b.block(foot+U*.241,Vector3(.162,.069,.17),VEST,.54)
  b.block(knee,Vector3(.18,.086,.2),VEST,.46)
  b.block(knee+F*.082,Vector3(.141,.18,.061),GLOVES,.65)
  b.block(knee+F*.108,Vector3(.112,.114,.028),VEST,.6)
  var pocket:=knee.lerp(hip,.493)+x*.086
  b.block(pocket,Vector3(.09,.168,.19),VEST,.33)
  b.block(pocket+U*.054,Vector3(.096,.062,.2),FABRIC,.27)
  b.block(pocket+x*.042,Vector3(.021,.088,.041),WEBBING,.27)
 # Разгрузка и небольшой рюкзак.
 b.block(U*.947,Vector3(.382,.216,.259),FABRIC,.52,.94)
 b.block(U*1.221,Vector3(.344,.436,.244),FABRIC,.47,1.14)
 b.block(U*1.015,Vector3(.381,.077,.281),GLOVES,.45,1.)
 b.block(U*1.016+F*.144,Vector3(.093,.049,.015),METAL,.13)
 b.block(U*1.294,Vector3(.403,.334,.296),VEST,.41,1.)
 b.block(U*1.364+F*.146,Vector3(.285,.069,.026),FABRIC,.21)
 b.block(U*1.359+F*.161,Vector3(.127,.045,.009),TAPE,.1)
 b.block(U*1.237-F*.205,Vector3(.348,.419,.197),FABRIC,.47,.97)
 b.block(U*1.185-F*.302,Vector3(.299,.211,.075),VEST,.26)
 b.block(U*1.371-F*.303,Vector3(.31,.094,.038),GLOVES,.34)
 b.block(U*1.367-F*.324,Vector3(.201,.055,.01),TAPE,.08)
 for i in 3:
  var pocket:=U*1.198+F*.166+R*.103*(i-1)
  b.block(pocket,Vector3(.094,.16,.069),FABRIC,.22)
  b.block(pocket+U*.041+F*.022,Vector3(.096,.059,.046),VEST,.26)
  b.block(pocket+F*.048,Vector3(.027,.073,.011),WEBBING,.07)
  b.block(U*(1.121+i*.062)-F*.343,Vector3(.25,.023,.013),WEBBING,.13)
 # Кисти обхватывают пульт. Большие пальцы на стиках.
 var remote:=F*.377+U*1.182
 for side:int in [-1,1]:
  var x:=R*side
  b.block(U*1.45+x*.129,Vector3(.069,.051,.365),WEBBING,.36,1.,-.033)
  b.block(U*1.215+x*.106-F*.349,Vector3(.031,.307,.016),GLOVES,.1)
  b.block(U*1.217+x*.107-F*.358,Vector3(.039,.038,.011),METAL,.13)
  _between(b,U*1.426+x*.122+F*.175,remote-F*.023+x*.04,.015,.013,INK)
  var shoulder:=x*.23+U*1.389
  var elbow:=x*.254+U*1.117+F*.105
  var wrist:=x*.15+U*1.165+F*.339
  _between(b,elbow,shoulder,.14,.146,FABRIC,1.13)
  b.block(shoulder,Vector3(.158,.136,.172),FABRIC,.6,.77,.1)
  var stripe:=elbow.lerp(shoulder,.66)
  _between(b,stripe,stripe+(elbow-shoulder)*.287,.167,.178,TAPE)
  _between(b,stripe,stripe+(elbow-shoulder)*.042,.17,.182,SKY)
  b.block(elbow,Vector3(.144,.123,.142),VEST,.66)
  _between(b,elbow,wrist,.141,.151,FABRIC,.69)
  _between(b,wrist.lerp(elbow,.137),wrist,.126,.112,VEST)
  b.block(wrist,Vector3(.094,.101,.1),GLOVES,.59)
  b.block(remote+x*.117,Vector3(.079,.101,.102),GLOVES,.57)
  for j in 3:
   b.block(remote+x*.104+F*.054+U*(.017-j*.024),Vector3(.057,.022,.031),GLOVES,.49)
  _between(b,remote+x*.118+U*.032,remote+x*.068+U*.072,.034,.039,GLOVES)
  b.block(remote+x*.062+U*.042,Vector3(.064,.015,.066),METAL,.63)
  b.block(remote+x*.062+U*.061,Vector3(.016,.043,.017),INK,.51)
  b.block(remote+x*.062+U*.084,Vector3(.029,.012,.026),GLOVES,.56)
  b.block(remote+x*.074+F*.079,Vector3(.042,.041,.018),METAL,.38)
 b.block(remote,Vector3(.222,.087,.151),INK,.24)
 b.block(remote+F*.067,Vector3(.175,.025,.023),GLOVES,.14)
 b.block(remote+F*.084,Vector3(.05,.013,.012),TAPE,.12)
 b.block(remote+U*.047,Vector3(.043,.008,.062),SKY,.13)
 _between(b,remote+F*.074,remote+F*.148+U*.106,.013,.013,INK)
 # Шлем, закрытое забрало и раздельные приёмные антенны.
 b.block(U*1.487,Vector3(.183,.137,.198),GLOVES,.67)
 b.block(U*1.626+F*.008,Vector3(.219,.238,.221),FACE,.61,1.03)
 b.block(U*1.553+F*.039,Vector3(.206,.112,.187),VEST,.57,1.06)
 b.block(U*1.628,Vector3(.246,.066,.247),INK,.62,1.)
 b.block(U*1.715,Vector3(.285,.123,.294),FABRIC,.7,.84)
 b.block(U*1.776,Vector3(.237,.059,.241),FABRIC,.68,.67)
 b.block(U*1.7,Vector3(.29,.035,.296),TAPE,.71)
 b.block(U*1.651+F*.138,Vector3(.247,.119,.122),INK,.39,1.,.112)
 b.block(U*1.651+F*.186,Vector3(.223,.096,.073),METAL,.26,1.,.112)
 b.block(U*1.653+F*.224,Vector3(.193,.063,.021),INK,.24,1.,.112)
 b.block(U*1.651+F*.236,Vector3(.044,.014,.008),SKY,.16)
 for side:int in [-1,1]:
  var x:=R*side
  b.block(U*1.616+x*.122,Vector3(.051,.131,.114),INK,.71)
  b.block(U*1.617+x*.145,Vector3(.04,.087,.078),VEST,.54)
  b.block(U*1.642+x*.071+F*.236,Vector3(.033,.014,.008),TAPE,.1)
  var seat:=U*1.683+x*.079+F*.162
  var end:=seat+x*.074+U*(.155 if side>0 else .109)
  _between(b,seat,end,.013,.014,INK)
  if side>0:b.block(end,Vector3(.045,.037,.042),METAL,.6)
  else:b.block(end,Vector3(.061,.056,.021),GLOVES,.45)
 var model:=MeshInstance3D.new()
 model.mesh=b.bake(Figure._mat())
 model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 model.visibility_range_end=145.
 add_child(model)
 # Контактная тень под ботинками.
 var shade:=Figure.Builder.new()
 var ink:=Color(.03,.036,.027,.56)
 var fade:=Color(.03,.036,.027,0.)
 for i in 16:
  var a:=TAU*i/16.
  var c:=TAU*(i+1)/16.
  shade.tri(U*.029,Vector3(.55*cos(a),.029,.42*sin(a)),Vector3(.55*cos(c),.029,.42*sin(c)),ink)
  shade.colors[-2]=fade
  shade.colors[-1]=fade
 var bottom:=MeshInstance3D.new()
 bottom.mesh=shade.bake(Figure._mat(true))
 bottom.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 bottom.visibility_range_end=60.
 add_child(bottom)
