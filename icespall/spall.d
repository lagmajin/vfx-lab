module spall;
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
import std.base64;
enum W=80,H=46,N=W*H;
struct Body {P u,v,f;}
struct Bond {
    int i,j;
    P n,p,q;
    double L,k,limit;
    int broken=-1;
    bool tip=false;
    int depth=0;
    double energy=0, progress=0;
    int cut=-1;
}
P sub(P a,P b){return P(a.x-b.x,a.y-b.y);}
P mul(P a,double s){return P(a.x*s,a.y*s);}
void add(ref P a,P b){a.x+=b.x;a.y+=b.y;}
void pair(Body[] layer,int i,int j,P f){add(layer[i].f,f);add(layer[j].f,mul(f,-1));}
void advance(Body[] layer){
    foreach(ref b;layer){
        b.v=mul(b.v,.925);add(b.v,mul(b.f,.12));add(b.u,b.v);b.f=P();
    }
}
void main(string[] args){
    bool control=args.length>1 && args[1]=="control";
    bool noTip=args.length>1 && args[1]=="noTip";
    bool save=!control&&!noTip;
    auto rng=Random(5798);
    double rand(){return uniform(0.0,1.0,rng);}
    auto sites=new P[N];
    foreach(i,ref p;sites)p=P(i%W+.16+.68*rand(),i/W+.16+.68*rand());
    P[][] polys=new P[][N];
    Bond[] links;
    foreach(i,p;sites){
        P[] poly=[P(0,0),P(W,0),P(W,H),P(0,H)];
        int[] near;
        foreach(y;max(0,cast(int)i/W-2)..min(H,cast(int)i/W+3))
        foreach(x;max(0,cast(int)i%W-2)..min(W,cast(int)i%W+3)){
            int j=y*W+x;if(i==j)continue;
            auto q=sites[j];near~=j;
            poly=clip(poly,sub(q,p),.5*(dot(q,q)-dot(p,p)));
        }
        polys[i]=poly;
        foreach(k,a;poly){
            P b=poly[(k+1)%$],mid=mul(P(a.x+b.x,a.y+b.y),.5);
            double width=hypot(a.x-b.x,a.y-b.y);
            if(width<1e-6)continue;
            foreach(j;near)if(j>i){
                auto q=sites[j],d=sub(q,p);
                if(abs(dot(mid,d)-.5*(dot(q,q)-dot(p,p)))>1e-7)continue;
                double len=sqrt(dot(d,d));
                links~=Bond(cast(int)i,j,mul(d,1/len),a,b,len,width/len,.018*(.86+.28*rand()));
                break;
            }
        }
    }
    auto file=File("../frostfront/fields.js","r");file.readln();
    auto frozen=new double[][](120);
    foreach(t;0..120){
        auto line=file.readln();auto pix=Base64.decode(line[1..1+480*320*4*4/3]);
        assert(pix.length==480*320*4);
        frozen[t]=new double[N];
        foreach(i,p;sites){
            double s=0;
            foreach(y;-2..3)foreach(x;-2..3){
                int X=clamp(cast(int)(6*p.x)+x,0,479),Y=clamp(cast(int)(320*p.y/H)+y,0,319);
                s+=pix[(Y*480+X)*4];
            }
            frozen[t][i]=s/(25*255);
        }
    }
    auto skin=new Body[N],core=new Body[N];
    enum layers=6;
    auto log=File(control?"control.csv":"depth.csv","w"),events=File(control?"control-events.csv":"events.csv","w");
    log.writeln("frame,started,through,energy");
    events.writeln("frame,index,x,y,u,v,layer");
    int started=0,through=0;
    double released=0;
    foreach(frame;0..225){
        auto top=frozen[min(119,frame)],inner=frozen[clamp(frame-52,0,119)];
        foreach(step;0..48){
            double worst=1;
            int chosen=-1;
            foreach(k,ref e;links){
                int i=e.i,j=e.j;
                double rest=control?0:.029*.5*(inner[i]+inner[j])*e.L;
                double ext=dot(sub(core[j].u,core[i].u),e.n)-rest;
                double gap=dot(sub(skin[j].u,skin[i].u),e.n);
                if(e.depth==layers)continue;
                // Two nodal displacements interpolate the opening through the thickness.
                double surface=0,inside=0;
                foreach(z;e.depth..layers){
                    double t=z*1.0/(layers-1);
                    double opening=(1-t)*gap+t*ext;
                    double force=e.k*opening*2/layers;
                    surface+=(1-t)*force;
                    inside+=t*force;
                }
                pair(core,i,j,mul(e.n,inside));pair(skin,i,j,mul(e.n,surface));
                double strain=gap/e.L;
                if(e.depth>0){
                    // Mixed opening and shear work in the remaining ligament.
                    double t=e.depth*1.0/(layers-1);
                    double opening=(1-t)*gap+t*ext;
                    double shear=(gap-ext)*.45;
                    double drive=hypot(max(0.0,opening),shear)/(e.limit*e.L);
                    e.progress+=max(0.0,drive-.18)/86;
                    if(e.progress>=1){
                        double work=e.k*opening*opening/layers;
                        e.energy+=work;released+=work;
                        e.depth++;e.progress=0;
                        if(e.depth==layers){through++;e.cut=frame;}
                        events.writefln("%d,%d,%.4f,%.4f,%.4f,%.4f,%d",frame,k,e.p.x,e.p.y,e.q.x,e.q.y,e.depth);
                    }
                    continue;
                }
                if(min(top[i],top[j])<.82)continue;
                double score=strain*(e.tip&&!noTip?2.45:1.0)/e.limit;
                if(score>worst){worst=score;chosen=cast(int)k;}
            }
            if(chosen>=0 && step%2==0){
                ref e=links[chosen];
                foreach(ref other;links)if(other.broken<0 &&
                   (hypot(other.p.x-e.p.x,other.p.y-e.p.y)<1e-5||hypot(other.p.x-e.q.x,other.p.y-e.q.y)<1e-5||
                    hypot(other.q.x-e.p.x,other.q.y-e.p.y)<1e-5||hypot(other.q.x-e.q.x,other.q.y-e.q.y)<1e-5))other.tip=true;
                e.broken=frame;e.depth=1;started++;
                double gap=dot(sub(skin[e.j].u,skin[e.i].u),e.n);
                e.energy=e.k*gap*gap/layers;released+=e.energy;
                events.writefln("%d,%d,%.4f,%.4f,%.4f,%.4f,1",frame,chosen,e.p.x,e.p.y,e.q.x,e.q.y);
            }
            foreach(i;0..N){
                P shear=mul(sub(core[i].u,skin[i].u),.012);
                add(skin[i].f,shear);add(core[i].f,mul(shear,-1));
            }
            advance(skin);advance(core);
        }
        log.writefln("%d,%d,%d,%.10f",frame,started,through,released);
    }
    auto root=new int[N];foreach(i;0..N)root[i]=i;
    int find(int i){while(root[i]!=i)i=root[i];return i;}
    foreach(ref e;links)if(e.depth<layers)root[find(e.i)]=find(e.j);
    int[] sizes=new int[N];
    foreach(i;0..N)sizes[find(i)]++;
    if(control){assert(started==0 && through==0);return;}
    int count=0;
    foreach(k;sizes)if(k){count++;if(k>10)write(k," ");}
    writeln(" bodies ",count);
    // Each cut contributes once, shared equally by the two final bodies.
    enum timeline=285;
    auto outFile=File("pieces.js","w"),audit=File("energy.csv","w");
    audit.writeln("id,cells,detach,mass,elastic,translation,rotation,speed,omega");
    outFile.writeln("const blocks=[");
    double allMass=0,allocated=0,kinetic=0;
    foreach(id,num;sizes)if(num){
        int detach=0;
        double energy=0;
        P bias;
        foreach(ref e;links){
            bool left=find(e.i)==id,right=find(e.j)==id;
            if(left==right)continue;
            assert(e.depth==layers && e.cut>=0);
            detach=max(detach,e.cut);energy+=.5*e.energy;
            add(bias,mul(e.n,(left?-1:1)*e.energy));
        }
        double mass=0,ix=0,iy=0,ixy=0;
        P centroid;
        outFile.write("{polys:[");
        foreach(i,poly;polys)if(find(cast(int)i)==id){
            outFile.write("[");
            foreach(k,a;poly){
                P b=poly[(k+1)%$];
                double cross=a.x*b.y-b.x*a.y;
                mass+=cross*.5;
                add(centroid,P((a.x+b.x)*cross/6,(a.y+b.y)*cross/6));
                ix+=cross*(a.y*a.y+a.y*b.y+b.y*b.y)/12;
                iy+=cross*(a.x*a.x+a.x*b.x+b.x*b.x)/12;
                ixy+=cross*(2*a.x*a.y+a.x*b.y+b.x*a.y+2*b.x*b.y)/24;
                outFile.writef("%.6f,%.6f,",a.x*.1-4,a.y*.1-2.3);
            }
            outFile.write("],");
        }
        assert(mass>0);centroid=mul(centroid,1/mass);
        ix-=mass*centroid.y^^2;iy-=mass*centroid.x^^2;ixy-=mass*centroid.x*centroid.y;
        // Effective in-plane tumble axis and inertia of the extruded polygons.
        double phi=2*PI*rand(),ax=cos(phi),ay=sin(phi);
        double inertia=.01*(ix*ax*ax+iy*ay*ay-2*ixy*ax*ay)+mass*.18^^2/12;
        assert(inertia>0);
        double cx=centroid.x*.1-4,cy=centroid.y*.1-2.3;
        double dx=cx*.32+bias.x/max(1e-10,energy),dy=cy*.27+.34+bias.y/max(1e-10,energy),dz=(rand()-.44)*2.8;
        double budget=.38*energy;
        enum scale=780.0;
        double speed=min(8.0,scale*sqrt(2*.78*budget/mass));
        double rot=min(14.0,scale*sqrt(2*.22*budget/inertia));
        double linear=.5*mass*(speed/scale)^^2,angular=.5*inertia*(rot/scale)^^2;
        assert(linear+angular<=budget+1e-12);
        double mag=speed/sqrt(dx*dx+dy*dy+dz*dz);
        allMass+=mass;allocated+=energy;kinetic+=linear+angular;
        audit.writefln("%d,%d,%d,%.6f,%.10f,%.10f,%.10f,%.5f,%.5f",id,num,detach,mass,energy,linear,angular,speed,rot);
        outFile.writef("],origin:[%.6f,%.6f],axis:[%.6f,%.6f,0],start:%d,track:[",cx,cy,ax,ay,detach);
        foreach(t;0..timeline){
            double time=max(0,t-detach)*.30/30;
            outFile.writef("%.5f,%.5f,%.5f,%.5f,",cx+dx*mag*time,cy+dy*mag*time-4.905*time*time,dz*mag*time,rot*time);
        }
        outFile.writeln("]},");
    }
    outFile.writeln("];");
    assert(abs(allMass-N)<1e-6 && allocated<=released+1e-10);
    writefln("area %.6f released %.9f allocated %.9f kinetic %.9f",allMass,released,allocated,kinetic);
}
