module impact;
import std.stdio, std.math, std.algorithm, std.random;
enum frames=285, substeps=4;
enum dt=.01/substeps;
struct V {
 double x=0,y=0,z=0;
 V opBinary(string op)(V b) const if(op=="+"){return V(x+b.x,y+b.y,z+b.z);}
 V opBinary(string op)(V b) const if(op=="-"){return V(x-b.x,y-b.y,z-b.z);}
 V opBinary(string op)(double s) const if(op=="*"){return V(x*s,y*s,z*s);}
 double dot(V b)const{return x*b.x+y*b.y+z*b.z;}
 double sq()const{return dot(this);}
 V cross(V b)const{return V(y*b.z-z*b.y,z*b.x-x*b.z,x*b.y-y*b.x);}
 void emit(ref File f){f.writef("%.6f,%.6f,%.6f,",x,y,z);}
}
struct Cell {V rest,p; double mass=0,r=0;int id;int[] neighbors;}
class Body {
 int source,start,birth,end=frames,index;
 Cell[] cells;
 V center,p,v,axis,lo,hi;
 double mass=0,I=0,w=0,angle=0;
 V[frames] pos;
 double[frames] angles=0;
 void init(){
    foreach(c;cells){mass+=c.mass;center=center+c.rest*c.mass;}
    center=center*(1/mass);
    foreach(c;cells)I+=c.mass*(axis.cross(c.rest-center).sq+.18^^2/12+c.mass/12);
    p=center;
 }
 V rotate(V q){return q*cos(angle)+axis.cross(q)*sin(angle)+axis*(axis.dot(q)*(1-cos(angle)));}
 V velocity(V q){return v+axis.cross(q-p)*w;}
 void bounds(){
    lo=V(100,100,100);hi=lo*(-1);
    foreach(ref c;cells){
        c.p=p+rotate(c.rest-center);
        static foreach(k;0..3){
            lo.tupleof[k]=min(lo.tupleof[k],c.p.tupleof[k]-c.r);
            hi.tupleof[k]=max(hi.tupleof[k],c.p.tupleof[k]+c.r);
        }
    }
 }
 double energy(){return .5*(mass*v.sq+I*w*w);}
 void kick(V point,V j){
    v=v+j*(1/mass);
    w+=axis.cross(point-p).dot(j)/I;
 }
}
Body[] bodies;
struct Dust {V x,v;int born;double size;}
Dust[] dust;
auto rng=Random(179);
double rand(){return uniform(0.0,1.0,rng);}
void powder(V x,V drift,double speed,int frame){
    foreach(i;0..min(180,cast(int)(35+28*speed))){
        double a=2*PI*rand(),z=2*rand()-1,l=sqrt(1-z*z);
        V u=V(l*cos(a),l*sin(a),z);
        dust~=Dust(x,drift+u*((.36+rand())*min(6.5,1.42*speed)),frame,.5+rand()^^3*3.8);
    }
}
int splits=0;
double maxMomentumError=0;
bool connected(Cell[] cells){
    bool[int] pending;
    foreach(c;cells)pending[c.id]=true;
    size_t count=0;
    void visit(int index){
        pending[index]=false;count++;
        foreach(c;cells)if(c.id==index){
            foreach(j;c.neighbors)if(pending.get(j,false))visit(j);
            break;
        }
    }
    visit(cells[0].id);
    return count==cells.length;
}
bool chip(Body b,V point,double loss,int frame){
    if(b.birth!=0||b.cells.length<5||loss<.004||frame>=frames-1)return false;
    auto cells=b.cells.dup;
    sort!((a,c)=>(a.p-point).sq<(c.p-point).sq)(cells);
    size_t cut=min(cells.length/3,1+cast(size_t)min(16.0,loss*110));
    while(cut && (!connected(cells[0..cut]) || !connected(cells[cut..$])))cut--;
    if(!cut)return false;
    Body child(Cell[] part){
        auto h=new Body;
        h.axis=b.axis;h.cells=part;h.init();
        h.angle=b.angle;h.w=b.w;
        h.p=b.p+b.rotate(h.center-b.center);h.v=b.velocity(h.p);
        h.source=b.source;h.start=h.birth=frame;h.index=cast(int)bodies.length;
        bodies~=h;return h;
    }
    auto a=child(cells[0..cut]),c=child(cells[cut..$]);
    V d=a.p-c.p;
    V n=d*(1/sqrt(d.sq+1e-14));
    double j=sqrt(2*.32*loss/(1/a.mass+1/c.mass));
    a.v=a.v+n*(j/a.mass);c.v=c.v-n*(j/c.mass);
    double err=sqrt((a.v*a.mass+c.v*c.mass-b.v*b.mass).sq);
    maxMomentumError=max(maxMomentumError,err);
    assert(err<1e-8 && abs(a.energy()+c.energy()-b.energy()-.32*loss)<1e-7);
    b.end=frame;splits++;return true;
}
int hits=0;
double dissipated=0;
File logFile;
void collide(Body a,Body b,int frame){
    static foreach(k;0..3)if(a.lo.tupleof[k]>b.hi.tupleof[k]||b.lo.tupleof[k]>a.hi.tupleof[k])return;
    double approach=0;
    V n,point;
    foreach(ref x;a.cells)foreach(ref y;b.cells){
        V d=y.p-x.p;
        double r=x.r+y.r;
        if(d.sq>=r*r||d.sq<1e-15)continue;
        V normal=d*(1/sqrt(d.sq));
        V q=(x.p+y.p)*.5;
        double s=(a.velocity(q)-b.velocity(q)).dot(normal);
        if(s>approach){approach=s;point=q;n=normal;}
    }
    if(approach<.03)return;
    double before=a.energy()+b.energy();
    V momentum=a.v*a.mass+b.v*b.mass;
    double j=1.36*approach/(1/a.mass+1/b.mass+
      (a.axis.cross(point-a.p).dot(n))^^2/a.I+(b.axis.cross(point-b.p).dot(n))^^2/b.I);
    a.kick(point,n*(-j));b.kick(point,n*j);
    double loss=before-a.energy()-b.energy();
    double err=sqrt((a.v*a.mass+b.v*b.mass-momentum).sq);
    maxMomentumError=max(maxMomentumError,err);
    assert(loss>=-1e-9&&err<1e-8);
    dissipated+=loss;hits++;
    bool cracked=false;
    if(approach>.75){
        powder(point,(a.velocity(point)+b.velocity(point))*.5,approach,frame);
        auto big=a.mass>b.mass?a:b;
        cracked=chip(big,point,loss,frame);
        if(!cracked)cracked=chip(big is a?b:a,point,loss,frame);
    }
    logFile.writefln("%d,%d,%d,%.6f,%.8f,%d",frame,a.index,b.index,approach,loss,cracked?1:0);
}
void main(string[] args){
    bool control=args.length>1;
    auto f=File("input.dat","r");
    foreach(i;0..54){
        auto b=new Body;b.source=i;b.index=i;
        int count;
        f.readf(" %s %s %s %s %s %s %s %s %s",&b.start,&b.axis.x,&b.axis.y,&b.axis.z,&b.v.x,&b.v.y,&b.v.z,&b.w,&count);
        b.axis=b.axis*(1/sqrt(b.axis.sq));
        foreach(k;0..count){
            Cell c;c.id=k;
            f.readf(" %s %s %s",&c.rest.x,&c.rest.y,&c.mass);
            int degree;f.readf(" %s",&degree);c.neighbors=new int[degree];
            foreach(ref neighbor;c.neighbors)f.readf(" %s",&neighbor);
            c.r=clamp(.53*sqrt(c.mass),.037,.077);
            b.cells~=c;
        }
        b.init();bodies~=b;
    }
    logFile=File(control?"off.csv":"contacts.csv","w");
    logFile.writeln("frame,a,b,approach,lost,split");
    foreach(frame;0..frames){
        foreach(step;0..substeps){
            Body[] live;
            foreach(b;bodies)if((b.birth>0||frame>b.start)&&frame<b.end){
                b.p=b.p+b.v*dt+V(0,-4.905*dt*dt,0);
                b.v.y-=9.81*dt;b.angle+=b.w*dt;
                b.bounds();live~=b;
            }
            if(!control)foreach(k,a;live)foreach(b;live[k+1..$])
                if(a.end>frame&&b.end>frame&&(a.source!=b.source||frame>a.birth+1))collide(a,b,frame);
        }
        int cells=0;
        foreach(b;bodies)if(frame>=b.birth&&frame<b.end){
            b.pos[frame]=b.p;b.angles[frame]=b.angle;
            cells+=cast(int)b.cells.length;
        }
        assert(cells==3680);
    }
    writefln("%d contacts, %d splits, %d grains, loss %.8f, max momentum error %.4e",hits,splits,dust.length,dissipated,maxMomentumError);
    if(control)return;
    auto outFile=File("impact.js","w");
    outFile.writeln("const tracks=[");
    foreach(b;bodies){
        outFile.writef("{id:%d,birth:%d,end:%d,start:%d,origin:[%.7f,%.7f],cells:[",b.source,b.birth,b.end,b.start,b.center.x,b.center.y);
        foreach(c;b.cells)outFile.write(c.id,",");
        outFile.write("],track:[");
        foreach(i;b.birth..b.end){b.pos[i].emit(outFile);outFile.writef("%.6f,",b.angles[i]);}
        outFile.writeln("]},");
    }
    outFile.writeln("],powder=[");
    foreach(d;dust){
        outFile.writef("[%d,%.2f,",d.born,d.size);
        foreach(i;0..min(58,frames-d.born)){
            d.x.emit(outFile);
            d.v=d.v*.972;d.v.y-=.044;d.x=d.x+d.v*.01;
        }
        outFile.writeln("],");
    }
    outFile.writeln("];");
}
