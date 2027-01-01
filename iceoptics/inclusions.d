module inclusions;
import std.math, std.algorithm, std.stdio, std.random, std.base64;
enum W=1120,H=644,ior=1.31;
auto rng=Random(8191);
double random(){return uniform(0.0,1.0,rng);}
ubyte byteOf(double x){return cast(ubyte)round(255*clamp(x,0.0,1.0));}
// Unpolarized reflectance, eta = incident IOR / transmitted IOR.
double fresnel(double c,double eta){
    double k=1-eta*eta*(1-c*c);
    if(k<=0)return 1;
    double ct=sqrt(k);
    return .5*(((eta*c-ct)/(eta*c+ct))^^2+((c-eta*ct)/(c+eta*ct))^^2);
}
void bubble(ubyte[] a,double x,double y,double r){
    foreach(j;max(0,cast(int)(y-r-1))..min(H,cast(int)(y+r+2)))
    foreach(i;max(0,cast(int)(x-r-1))..min(W,cast(int)(x+r+2))){
        double dx=(i-x)/r,dy=(j-y)/r;
        auto k=4*(j*W+i);
        double dist=hypot(dx,dy);
        ubyte cover=byteOf((1-dist)*r+.5);
        if(cover<=a[k+2])continue;
        a[k]=byteOf(.5+.5*dx);a[k+1]=byteOf(.5+.5*dy);a[k+2]=cover;
    }
}
void fissure(ubyte[] a,double x,double y,double angle,int steps,double weight){
    foreach(i;0..steps){
        angle+=(random()-.5)*.27;
        x+=.72*cos(angle);y+=.72*sin(angle);
        if(x<1||x>=W-1||y<1||y>=H-1)return;
        int u=cast(int)x,v=cast(int)y;
        foreach(j;v..v+2)foreach(k;u..u+2){
            int n=4*(j*W+k)+3;
            a[n]=max(a[n],byteOf(weight*(1-abs(x-k))*(1-abs(y-j))*(1-.76*i/steps)));
        }
        if(steps>22 && random()<.035)
            fissure(a,x,y,angle+(random()<.5?-.7:.7),steps/3,weight*.69);
    }
}
void main(){
    auto f=File("media.js","w");
    auto table=new ubyte[4096*4];
    foreach(i;0..4096){
        double c=i/4095.0;
        table[4*i]=byteOf(fresnel(c,1/ior));
        table[4*i+1]=byteOf(fresnel(c,ior));
        table[4*i+2]=byteOf(sqrt(max(0.0,1-ior*ior*(1-c*c))));
        table[4*i+3]=255;
    }
    assert(fresnel(cos(51*PI/180),ior)==1 && fresnel(cos(48*PI/180),ior)<1);
    assert(abs(fresnel(1,ior)-fresnel(1,1/ior))<1e-12);
    writefln("critical %.4f deg, R0 %.6f",asin(1/ior)*180/PI,fresnel(1,ior));
    f.writefln("const reflectance='%s',layers=[",Base64.encode(table));
    foreach(layer;0..3){
        auto data=new ubyte[W*H*4];
        foreach(i;0..W*H){data[4*i]=128;data[4*i+1]=128;}
        foreach(i;0..210){
            double x=random()*W,y=random()*H;
            double theta=random()*PI*2;
            foreach(j;0..10){
                bubble(data,x,y,.42+pow(random(),8)*2.9);
                x+=4*cos(theta)+6*(random()-.5);y+=4*sin(theta)+6*(random()-.5);
            }
        }
        foreach(i;0..85){
            double x=random()*W,y=random()*H,angle=random()*PI*2;
            foreach(j;0..3)fissure(data,x,y,angle+j*2.09,uniform(14,88,rng),.6+.4*random());
        }
        f.writefln("'%s',",Base64.encode(data));
    }
    f.writeln("];");
}
