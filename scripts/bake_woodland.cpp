#include <cmath>
#include <random>
#include <algorithm>
#include <cstdio>
using namespace std;
constexpr int S=3,N=S*512;
unsigned char out[2*N][2*N][4];
std::mt19937 randg(3782);
double r(double a=0,double b=1){return a+(b-a)*double(randg())/randg.max();}
int q=0;
struct V{
 double x,y,z;
 V operator +(V o)const{return {x+o.x,y+o.y,z+o.z};}
 V operator -(V o)const{return {x-o.x,y-o.y,z-o.z};}
 V operator *(double k)const{return {x*k,y*k,z*k};}
 V cross(V o){return {y*o.z-z*o.y,z*o.x-x*o.z,x*o.y-y*o.x};}
 V norm(){return *this*(1./sqrt(x*x+y*y+z*z));}
};
V polar(double a,double h){return {cos(a),h,sin(a)};}
V sphere(){return V{r(-1,1),r(-1,1),r(-1,1)}.norm();}
V Y{0,1,0};
double depth[N][N];
V brc={103,93,76};
void reset(int i){q=i;for(auto &row:depth)for(double &d:row)d=-99999;}
void tri(V a,V b,V c,V col){
 a=(a+V{256,0,0})*S;b=(b+V{256,0,0})*S;c=(c+V{256,0,0})*S;
 int x0=max(5,(int)min({a.x,b.x,c.x})),x1=min(N-6,(int)max({a.x,b.x,c.x}));
 int y0=max(5,(int)min({a.y,b.y,c.y})),y1=min(N-6,(int)max({a.y,b.y,c.y}));
 V e=b-a,f=c-a;
 double det=e.x*f.y-e.y*f.x;if(abs(det)<1e-4)return;
 for(int y=y0;y<=y1;y++)for(int x=x0;x<=x1;x++){
   double u=((x-a.x)*f.y-(y-a.y)*f.x)/det,v=((y-a.y)*e.x-(x-a.x)*e.y)/det;
   if(u<0||v<0||u+v>1)continue;
   double d=a.z+u*e.z+v*f.z;if(d<depth[y][x])continue;
   depth[y][x]=d;
   auto &p=out[(1+q/2)*N-y-1][x+q%2*N];
   p[0]=min(255.,col.x);p[1]=min(255.,col.y);p[2]=min(255.,col.z);p[3]=255;
 }
}
void stick(V a,V b,double wa,double wb,V col){
 V d=b-a; V n={-d.y,d.x,0};n=n.norm();
 tri(a+n*wa,b+n*wb,a-n*wa,col);tri(a-n*wa,b+n*wb,b-n*wb,col*.89);
}
void leaf(V a,V b,double w,V col){
 V d=b-a;
 V n=sphere().cross(d).norm()*w;
 V p=a+d*.37;
 tri(a,p+n,b,col);tri(a,b,p-n,col*.84);
}
void twigs(V a,int cnt,double size,double shade,bool pine){
 for(int i=0;i<cnt;i++){
  V d=sphere();V b=a+V{d.x,d.y*.72,d.z}*r(2,size*.94);
  stick(a,b,.72,.24,brc*(shade*.69));
  double f=shade*(.8+.28*d.y+.15*d.z+r(-.1,.24));
  V tint=(pine? V{92.,119.,79.}:V{98.,126.,58.})*f;
  if(r()<.2)tint=tint+V{16,8,2};
  for(int j=0;j<(pine?29:19);j++){
   V n=sphere();V p=b+n*r(2,size*.31); V ax=p+(n+d+Y*.64).norm()*(size*r(.1,.34));
   leaf(p,ax,size*r(.042,pine?.12:.157),tint*r(.54,1.56));
  }
 }
}
void drawtree(bool pine){
 reset(!pine);
 V wood=pine?V{142,100,71}:V{188,187,172};
 V old{0,2,0};
 for(int i=0;i<75;i++){
  double t=i/75.,h=6.+t*488;
  V a{sin(t*12.)*t*7.+t*19.,h,t*11};
  stick(old,a,7.*(1-t)+.68,7.*(1-t)+.63,wood*r(.76,1.));
  old=a;
  if(t<(pine?.368:.274))continue;
  double angle=2.4*i+r(-.4,.4);
  double len=(pine?176.:159.)*pow(1-t,.37)*(pine?1.26:1.04)*r(.36,1.12);
  double base=(pine?.586:.29), u=(t-base)/(1-base);
  V d=polar(angle,pine?r(-.13,.14):r(.2,.52));
  if(u<0&&pine)len*=r(.12,.43);V b=a+d*len;
  b.y=min(458.,b.y);
  V mid=a+(b-a)*.49-Y*r(-6,13);
  stick(a,mid,2.1,1.55,brc*.64);
  stick(mid,b,1.58,.59,brc*.75);
  if(u<0&&pine)continue;
  double shade=.81+u*.36+.23*d.z-.16*d.x;
  for(int j=0;j<8;j++){
    V p=mid+(b-mid)*r(.12,1.);
    V tip=p+V{r(-26,26),r(-11,25),r(-24,24)};
    stick(p,tip,.8,.39,brc*.65);
    twigs(tip,23,r(14.,29.),shade*r(.73,1.18),pine);
    if(!pine && r()>.28){
     double l=r(12,65.);
     V tail=tip+V{r(-8,8),-l,r(-9,9)};
     stick(tip,tail,.59,.22,brc*.6);
     for(int k=0;k<6;k++)twigs(tip+(tail-tip)*(k/6.),6,r(5.,14.),shade*r(.72,1.12),false);
    }
  }
 }
}
void bifork(V a,V b,int n,double shade){
 if(n==0){twigs(b,16,24,shade,false);return;}
 stick(a,b,n*.72,.58*n,brc*(shade*.8));
 for(int i=0;i<4;i++){
  V p=a+(b-a)*r(.36,1.);
  V d=V{r(-1,1),r(-1.3,.52),r(-1,1)}.norm();
  bifork(p,p+V{d.x,d.y,d.z}*(28.*n),n-1,shade*(1.+d.y*.14+d.z*.13));
 }
}
void birch(){
 reset(2);
 for(int i=0;i<11;i++){
  V p{r(-108,108),r(279,372),r(-47,47)};
  V e=p+V{r(-72,72),-r(48,148),-15};
  bifork({10,364,0},e,3,r(.85,1.45));
 }
}
void fern(){
 reset(3);
 for(int i=0;i<19;i++){
  double a=i*2.39; V d=polar(a,0.); V k=d.cross(Y);
  double h=r(218,432),reach=min(224.,584.-h)*r(.64,1.);
  V old=d*6.+Y*6.;
  for(int j=0;j<29;j++){
   double t=j/28.,l=sin(pow(t,.87)*2.1)*h;
   V p=Y*(6+l)+d*(reach*t*t);
   if(j>0)stick(old,p,2.9-t*2.4,2.8-t*2.4,V{112,133,52});
   if(j>3)for(int side:{1,-1}){
    double width=pow(max(0.,sin((t-.05)*3.29)),.69)*55.+3.;
    V v=(p-old).norm();
    V end=p+(k*side+v*.78+Y*.08).norm()*width;
    stick(p,end,1.3,.48,V{117,125,54});
    double c=.46+.64*l/429.+.14*d.z;
    for(int m=0;m<13;m++)for(int s:{1,-1}){
      V stem=p+(end-p)*(m/13.);
      V b=stem+(v*s+k*side*.94+Y*.32).norm()*(r(.17,.28)*width);
      leaf(stem,b,.06*width,V{124,150,62}*(c*r(.78,1.29)));
    }
   }
   old=p;
  }
 }
}
int main(){drawtree(true);drawtree(false);birch();fern();fwrite(out,1,sizeof out,stdout);}
