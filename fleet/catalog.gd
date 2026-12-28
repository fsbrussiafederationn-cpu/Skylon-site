extends RefCounted

const PRICE:=20000
const NAMES:=["F-15E","Су-57","Cornhusker","AH-64","Ми-28НМ","Тайга","Шмель","Искра","Полярник","Клевер","Сапсан","Су-27","Су-35","F-14A","Як-38","B-17G","PBY-5A"]
const CLASSES:=["Тяжёлый реактивный","Манёвренный реактивный","Винтовой биплан","Вертолёт","Вертолёт","Транспортный биплан","Агросамолёт","Пилотажный биплан","Высокоплан","Открытый биплан","Турбовинтовой","Тяжёлый истребитель","Манёвренный истребитель","Палубный перехватчик","Вертикальный взлёт","Тяжёлый бомбардировщик","Морская амфибия"]
const TOP_KMH:=[2655,2600,236,290,310,255,260,330,270,185,360,2500,2400,2485,1280,462,314]
const CRUISE_KMH:=[917,1800,185,220,238,185,185,235,190,134,255,930,1150,995,780,292,201]
const SPAN:=[13.05,14.1,10.6,14.6,17.2,18.2,12.8,6.9,11.6,9.8,15.2,14.62,14.13,19.5,7.32,31.62,31.7]
const LENGTH:=[19.4,20.1,7.8,16.,17.,12.4,8.6,6.2,8.1,7.3,10.1,22.33,21.21,19.1,16.37,22.7,19.46]
const HEIGHT:=[5.7,4.6,3.2,4.93,5.2,5.27,3.62,2.53,3.35,3.07,4.41,6.19,5.86,4.89,4.25,5.82,6.15]
# Per aircraft, not the shared handling slot. Rounds, heat per tap and
# heat lost per idle second are balance values for a single sortie.
const PULSE:=[
    [600,2.50,18.], [600,2.40,19.], [300,3.10,17.],
    [720,2.20,16.], [680,2.35,17.],
    [360,2.95,18.], [320,3.15,19.], [400,2.70,18.],
    [350,3.00,17.], [280,3.25,18.], [480,2.80,19.],
    [600,2.55,18.5], [600,2.35,19.5], [675,2.55,18.], [380,2.87,18.],
    [1300,1.88,16.], [680,2.36,16.]
]
const COUNT:=17
const JETS:=[0,1,11,12,13,14]
# Local game handling. Use the existing physics families so 1.4.x records,
# stage saves and time-trial tables retain their stable indices.
const NEW_PROFILES:=[
    {"rotate":64.,"power":15.5,"surface_kmh":1290.,"spool":2.23,
    "roll_rate":135.,"pitch_rate":27.5,"yaw_rate":11.,"load_limit":7.1,
    "damping":5.5,"turn_drag":.39,"bank":76.,"pivot":92.,"swing":66.},
    {"rotate":58.,"power":17.4,"surface_kmh":1370.,"spool":2.88,
    "roll_rate":165.,"pitch_rate":32.,"yaw_rate":14.,"load_limit":7.8,
    "damping":6.6,"turn_drag":.35,"bank":79.,"pivot":132.,"swing":92.},
    {"rotate":61.,"power":15.1,"surface_kmh":1310.,"spool":1.98,
    "roll_rate":127.,"pitch_rate":26.,"yaw_rate":10.,"load_limit":7.1,
    "damping":5.3,"turn_drag":.42,"bank":75.,"pivot":79.,"swing":48.},
    {"rotate":46.,"power":13.6,"surface_kmh":1090.,"spool":2.37,
    "roll_rate":119.,"pitch_rate":25.,"yaw_rate":16.,"load_limit":6.2,
    "damping":5.1,"turn_drag":.43,"bank":71.,"pivot":70.,"swing":72.},
    {"rotate":43.,"power":5.87,"surface_kmh":462.,"spool":1.22,
    "roll_rate":42.,"pitch_rate":11.,"yaw_rate":6.5,"load_limit":3.35,
    "damping":2.45,"turn_drag":.62,"bank":44.,"pivot":18.,"swing":15.},
    {"rotate":34.,"power":4.72,"surface_kmh":314.,"spool":1.5,
    "roll_rate":53.,"pitch_rate":14.,"yaw_rate":8.8,"load_limit":3.8,
    "damping":2.9,"turn_drag":.54,"bank":53.,"pivot":21.,"swing":24.}]

static func bomber(id:int)->bool:
    return jet(id) or id==15

static func retractable(id:int)->bool:
    return jet(id) or id in [15,16]

static func jet(id:int)->bool:
    return id in JETS
static func flanker(id:int)->bool:
    return id==11 or id==12
static func prop(id:int)->bool:
    return id==2 or id>=5 and id<=10 or id in [15,16]
static func slot(id:int)->int:
    if id in [13,14]:return id-13
    if flanker(id):return id-11
    return id if id<3 else id-3 if id<5 else 2
static func rotor(id:int)->bool:
    return id==3 or id==4
