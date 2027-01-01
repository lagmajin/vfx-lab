module rime;
import std.math, std.stdio, std.random, std.algorithm;
struct P { double x=0,y=0; }
double dot(P a,P b){return a.x*b.x+a.y*b.y;}
P[] clip(P[] a,P n,double h){
    P[] b;
    P p=a[$-1];
    foreach(q;a){
        double u=dot(p,n)-h,v=dot(q,n)-h;
        if((u>0)!=(v>0)){
            double t=u/(u-v);
            b~=P(p.x+t*(q.x-p.x),p.y+t*(q.y-p.y));
        }
        if(v<=0)b~=q;
        p=q;
    }
    return b;
}
void main(){
    auto rng=Random(8317);
    double rand(){return uniform(0.0,1.0,rng);}
    P[] sites;
    foreach(i;0..225){
        double r=i<90?1:pow(rand(),1.35);
        sites~=P((rand()-.5)*8*r,(rand()-.5)*4.6*r);
    }
    auto f=File("ice.js","w");
    f.writeln("const pieces=[");
    double area=0;
    foreach(i,p;sites){
        P[] poly=[P(-4,-2.3),P(4,-2.3),P(4,2.3),P(-4,2.3)];
        foreach(j,q;sites)if(i!=j)poly=clip(poly,P(q.x-p.x,q.y-p.y),(dot(q,q)-dot(p,p))*.5);
        double rad=0;
        f.write("[[");
        foreach(k,q;poly){
            auto b=poly[(k+1)%$];
            area+=.5*(q.x*b.y-q.y*b.x);
            rad=max(rad,hypot(q.x-p.x,q.y-p.y));
            f.writef("%.6f,%.6f,",q.x-p.x,q.y-p.y);
        }
        double r=sqrt(dot(p,p)),m=exp(-r*.47),x=p.x,y=p.y,z=0;
        double kick=1.45+6*m;
        double vx=kick*x/(r+.13)+rand()-.5,vy=kick*y/(r+.13)+1.4+rand(),vz=(rand()*2-.64)*kick;
        double ax=0,ay=0,az=0,wx=(rand()-.5)*10,wy=(rand()-.5)*10,wz=(rand()-.5)*6;
        f.writef("],%.6f,%.6f,[",p.x,p.y);
        foreach(frame;0..150){
            foreach(sub;0..4){
                double t=(frame+sub*.25)/30;
                if(t<2.03+.073*r)continue;
                double dt=(t<3.2?.38:1.0)/120;
                vy-=9.81*dt;x+=vx*dt;y+=vy*dt;z+=vz*dt;
                ax+=wx*dt;ay+=wy*dt;az+=wz*dt;
                if(y< -2.7+rad*.52 && vy<0){
                    y= -2.7+rad*.52;vy*= -.33;vx*=.75;vz*=.75;wx*=.66;wy*=.66;wz*=.66;
                }
            }
            f.writef("%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,",x,y,z,ax,ay,az);
        }
        f.writeln("]],");
    }
    f.writeln("];");
    assert(abs(area-36.8)<1e-8);
    writeln(sites.length," cells, area ",area);
}
