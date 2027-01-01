module fracture;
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
    auto stats=File(control?"control.csv":noTip?"noTip.csv":"stress.csv","w");
    stats.writeln("frame,peakTensileStrain,broken,newBreaks,adjacent,maxOpening");
    File outJS;
    if(save){
        outJS=File("stress.js","w");
        outJS.write("const sites=[");
        foreach(p;sites)outJS.writef("[%.4f,%.4f],",p.x,p.y);
        outJS.writeln("],historyIce=[");
    }
    auto peak=new double[N];
    int total=0;
    foreach(frame;0..225){
        auto top=frozen[min(119,frame)];
        auto inner=frozen[clamp(frame-52,0,119)];
        int count=0,adj=0;
        double highest=0;
        peak[]=0;
        foreach(step;0..48){
            double worst=1;
            int chosen=-1;
            foreach(k,ref e;links){
                int i=e.i,j=e.j;
                double s=.5*(inner[i]+inner[j]);
                double rest=control?0:.029*s*e.L;
                double ext=dot(sub(core[j].u,core[i].u),e.n)-rest;
                pair(core,i,j,mul(e.n,e.k*ext));
                if(e.broken>=0)continue;
                double gap=dot(sub(skin[j].u,skin[i].u),e.n);
                pair(skin,i,j,mul(e.n,e.k*gap));
                double strain=gap/e.L;
                if(step==47){
                    peak[i]=max(peak[i],strain);peak[j]=max(peak[j],strain);
                }
                highest=max(highest,strain);
                if(min(top[i],top[j])<.82)continue;
                double score=strain*(e.tip&&!noTip?1.85:1.0)/e.limit;
                if(score>worst){worst=score;chosen=cast(int)k;}
            }
            if(chosen>=0 && step%3==0){
                ref e=links[chosen];
                if(e.tip)adj++;
                foreach(ref other;links)if(other.broken<0 &&
                   (hypot(other.p.x-e.p.x,other.p.y-e.p.y)<1e-5||hypot(other.p.x-e.q.x,other.p.y-e.q.y)<1e-5||
                    hypot(other.q.x-e.p.x,other.q.y-e.p.y)<1e-5||hypot(other.q.x-e.q.x,other.q.y-e.q.y)<1e-5))other.tip=true;
                e.broken=frame;count++;total++;
            }
            foreach(i;0..N){
                P shear=mul(sub(core[i].u,skin[i].u),.012);
                add(skin[i].f,shear);add(core[i].f,mul(shear,-1));
            }
            advance(skin);advance(core);
        }
        double opened=0;
        if(save){
            outJS.write("[");
            foreach(x;peak)outJS.writef("%d,",cast(int)clamp(x*18000,0.0,255.0));
            outJS.write("], [");
        }
        foreach(ref e;links)if(e.broken>=0){
            double gap=max(0.0,dot(sub(skin[e.j].u,skin[e.i].u),e.n));
            opened=max(opened,gap);
            if(save)outJS.writef("%.3f,%.3f,%.3f,%.3f,%.4f,%d,",e.p.x,e.p.y,e.q.x,e.q.y,gap,e.broken);
        }
        if(save)outJS.writeln("],");
        stats.writefln("%d,%.7f,%d,%d,%d,%.5f",frame,highest,total,count,adj,opened);
        assert(isFinite(highest)&&highest<.5);
    }
    if(control)assert(total==0);else if(save) outJS.writeln("];");
    writeln(links.length," links, ",total," broken");
}
