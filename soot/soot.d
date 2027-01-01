module soot;
import std.math;
import std.algorithm : min,max,clamp;
import std.stdio;
import std.base64;

// Dimensionless VFX mixture. Five Euler components, three species, passive dust.
enum X=112,Y=80,Z=88,B=X*Y,N=B*Z;
enum R=0,E=4,F=5,O=6,P=7,D=8,S=9,K=10;
enum Q=6.0, gasTime=72.0;
alias Cell=double[K];
Cell[N] grid=0;
bool[N] solid=false;
double[N] burn=0;
Cell boundary=0,external=0,initial=0;
double reacted=0,radLoss=0,work=0,maxCfl=0;
double kinetic(ref const Cell q){
    return .5*(q[1]*q[1]+q[2]*q[2]+q[3]*q[3])/q[R];
}
double pressure(ref const Cell q){return .4*(q[E]-kinetic(q)-Q*q[F]);}
Cell ambient(){
    Cell a=0; a[R]=1;a[E]=1/.56;a[O]=.40;return a;
}
Cell sums(){
    Cell s=0;
    foreach(n;0..N)if(!solid[n])static foreach(k;0..K)s[k]+=grid[n][k];
    return s;
}
struct Bud {double x,y,z,r,start;}
Bud[] buds=[
 Bud(26,6,22,3.6,0),Bud(21,8,25,3.1,.07),Bud(31,8,24,3,.12),
 Bud(24,12,21,3.8,.14),Bud(30,14,19,3.6,.25),Bud(18,13,20,3,.27),
 Bud(25,18,22,3.4,.36),Bud(20,16,25,2.5,.42),Bud(28,15,27,2.7,.46),
 Bud(34,12,23,2.55,.38),Bud(16,9,23,2.4,.32),Bud(23,10,29,2.4,.34),
 Bud(28,5,29,2.1,.18),Bud(19,5,19,2.2,.22),Bud(32,5,18,2.5,.23)];
double[N] onset=0;
void setup(){
    foreach(z;0..Z)foreach(y;0..Y)foreach(x;0..X){
        int n=x+X*y+B*z;
        solid[n]=x>=78&&x<84&&z>=32&&z<58&&y<38;
        grid[n]=ambient();
        if(solid[n])continue;
        double cloud=0;
        onset[n]=10;
        foreach(p;buds){
            double d2=((x*.5-.25)-p.x)^^2+((y*.5-.25)-p.y)^^2+((z*.5-.25)-p.z)^^2;
            cloud+=exp(-1.45*d2/(p.r*p.r));
            onset[n]=min(onset[n],p.start+sqrt(d2)*.041);
        }
        double fuel=.43*(1-exp(-1.55*cloud));
        grid[n][F]=fuel;
        grid[n][E]+=Q*fuel;
        if((y*.5-.25)<1.5)grid[n][D]=.13*exp(-(((x*.5-.25)-27.0)^^2+((z*.5-.25)-22.0)^^2)/145);
    }
    // Solenoidal initial motion from the discrete curl of compact vector potential.
    foreach(z;1..Z-1)foreach(y;1..Y-1)foreach(x;1..X-1){
        int n=x+X*y+B*z;
        if(solid[n])continue;
        double w=exp(-(((x*.5-.25)-25.0)^^2+((y*.5-.25)-12.0)^^2+((z*.5-.25)-23.0)^^2)/164)*min(1.0,(y*.5-.25)/4.0);
        velocity[n]=[w*sin(.67*(y*.5-.25)+.51*(z*.5-.25))*cos(.48*(x*.5-.25)),w*sin(.65*(z*.5-.25)-.6*(x*.5-.25))*cos(.41*(y*.5-.25)),w*cos(.72*(x*.5-.25)+.56*(y*.5-.25))*sin(.38*(z*.5-.25))];
    }
    foreach(z;1..Z-1)foreach(y;1..Y-1)foreach(x;1..X-1){
        int n=x+X*y+B*z;
        if(solid[n])continue;
        ref q=grid[n];
        foreach(k;0..3){
            int j=(k+1)%3,l=(k+2)%3,a=[1,X,B][j],b=[1,X,B][l];
            q[k+1]= .48*(velocity[n+a][l]-velocity[n-a][l]-velocity[n+b][j]+velocity[n-b][j]);
        }
        q[E]+=kinetic(q);
    }
    initial=sums();
}
// Contact-preserving flux in a coordinate direction; positive normal points to b.
void face(ref const Cell a,ref const Cell b,int axis,double h,ref Cell flux){
    double pa=pressure(a),pb=pressure(b);
    assert(pa>0 && pb>0 && a[R]>0 && b[R]>0);
    double u=a[axis]/a[R],v=b[axis]/b[R];
    double ca=sqrt(1.4*pa/a[R]),cb=sqrt(1.4*pb/b[R]);
    double sl=min(u-ca,v-cb),sr=max(u+ca,v+cb);
    maxCfl=max(maxCfl,h*max(abs(sl),abs(sr)));
    double l=a[R]*(sl-u),r=b[R]*(sr-v);
    double mid=(pb-pa+l*u-r*v)/(l-r);
    bool left=mid>=0;
    const(Cell)* q=left?&a:&b;
    double vel=left?u:v,p=left?pa:pb,s=left?sl:sr;
    if(sl>=0||sr<=0){
        static foreach(k;0..K)flux[k]=h*vel*(*q)[k];
        flux[axis]+=h*p;flux[E]+=h*p*vel;
    }else{
        double ratio=(s-vel)/(s-mid);
        double ps=p+(*q)[R]*(s-vel)*(mid-vel);
        double factor=h*mid*ratio;
        static foreach(k;0..K)flux[k]=factor*(*q)[k];
        flux[axis]=factor*(*q)[R]*mid+h*ps;
        flux[E]=h*mid*((s-vel)*(*q)[E]-p*vel+ps*s)/(s-mid);
    }
}
bool sealed=false;
bool firstOrder=false;
Cell[N] slope=0;
void reconstruct(int axis,int stride,int count){
    foreach(n;0..N){
        int i=(n/stride)%count;
        if(i==0||i==count-1||solid[n]||solid[n-stride]||solid[n+stride])continue;
        ref q=grid[n];
        ref s=slope[n];
        static foreach(k;0..K){{
            double l=q[k]-grid[n-stride][k],r=grid[n+stride][k]-q[k];
            s[k]=l*r>0?.37*(abs(l)<abs(r)?l:r):0;
        }}
        foreach(sign;[-1,1]){
            Cell side;
            static foreach(k;0..K)side[k]=q[k]+sign*s[k];
            if(side[R]<.1||pressure(side)<.05||side[F]+side[O]+side[P]>side[R])s[]=0;
        }
    }
}

// Two-level finite volume grid. Child indices use xyz bits.
enum capacity=14000;
struct Patch {int n;Cell[8] u;}
Patch[] pool;
int[N] slot=0;
int active=0;
Cell[] increments,lim;
Cell[N] rightFlux=0;
int[512] first=0;
int[N] link=0;
double syncError=0;
int created=0,removed=0,limited=0;
bool valid(ref const Cell q){
    return q[R]>.05 && pressure(q)>.025 && min(q[F],q[O],q[P],q[D],q[S])>=0 &&
           q[F]+q[O]+q[P]<=q[R];
}
Cell average(ref Patch patch){
    Cell avg=0;
    foreach(ref q;patch.u)static foreach(k;0..K)avg[k]+=.125*q[k];
    return avg;
}
// Copy parent source increments uniformly, falling back to the mean for positivity.
void syncSources(){
    foreach(ref patch;pool[1..active+1]){
        ref q=grid[patch.n];
        Cell avg=average(patch);
        bool ok=true;
        foreach(ref u;patch.u){
            static foreach(k;0..K)u[k]+=q[k]-avg[k];
            if(!valid(u))ok=false;
        }
        if(!ok){foreach(ref u;patch.u)u=q;limited++;}
    }
}
void regrid(){
    first[]=0;
    foreach(z;2..Z-2)foreach(y;2..Y-2)foreach(x;2..X-2){
        int n=x+y*X+z*B;
        if(solid[n]||grid[n][P]<.004)continue;
        double g=0;
        foreach(d;[1,X,B]){
            g+=abs(grid[n+d][P]-grid[n-d][P]);
        }
        double score=g*2+strength[n]*2.2+min(.22,burn[n]*.24);
        if(slot[n])score*=1.16;
        if(score<.155)continue;
        int bucket=min(511,cast(int)(score*240));
        link[n]=first[bucket];first[bucket]=n;
    }
    int used=0;
    foreach_reverse(b;0..512)for(int n=first[b];n&&used<capacity;n=link[n]){
        slot[n]=-slot[n]-1;used++;
    }
    int j=0;
    foreach(i;1..active+1){
        int n=pool[i].n;
        if(slot[n]>=0){slot[n]=0;removed++;continue;}
        ++j;if(i!=j)pool[j]=pool[i];
        slot[n]=j;
    }
    active=j;
    foreach(n;0..N)if(slot[n]<0){
        ref patch=pool[++active];patch.n=n;slot[n]=active;created++;
        ref q=grid[n];
        foreach(c,ref u;patch.u){
            u=q;
            foreach(k,d;[1,X,B]){
                if(solid[n-d]||solid[n+d])continue;
                double sign=(c&(1<<k))?.25:-.25;
                static foreach(v;0..K){{
                    double l=q[v]-grid[n-d][v],r=grid[n+d][v]-q[v];
                    if(l*r>0)u[v]+=sign*(abs(l)<abs(r)?l:r);
                }}
            }
        }
        foreach(ref u;patch.u)if(!valid(u)){foreach(ref f;patch.u)f=q;break;}
    }
    assert(active==used);
}
ref Cell adjacent(int n,int c,int bit,int d,bool plus){
    if(((c&bit)!=0)==plus){
        n+=plus?d:-d;
        if(!slot[n])return grid[n];
    }
    return pool[slot[n]].u[c^bit];
}
void resolve(int axis,int d,double h){
    int bit=1<<(axis-1);
    foreach(i;1..active+1){
        ref patch=pool[i];int n=patch.n;
        rightFlux[n][]=0;rightFlux[n-d][]=0;
        foreach(c;0..8){
            ref u=patch.u[c];
            ref l=adjacent(n,c,bit,d,false);
            ref r=adjacent(n,c,bit,d,true);
            ref delta=lim[i*8+c];
            increments[i*8+c][]=0;
            static foreach(k;0..K){{
                double a=u[k]-l[k],b=r[k]-u[k];
                delta[k]=a*b>0?.21*(abs(a)<abs(b)?a:b):0;
            }}
        }
    }
    foreach(i;1..active+1){
        ref patch=pool[i];int n=patch.n;
        foreach(c;0..8){
            int idx=8*i+c;
            // Each internal or shared face has exactly one owner.
            foreach(side;[1,-1]){
                bool outer=((c&bit)!=0)==(side>0);
                int m=outer?n+side*d:n;
                int other=slot[m];
                if(side<0&&other)continue;
                int dest=8*other+(c^bit);
                Cell a=patch.u[c],b=other?pool[other].u[c^bit]:grid[m],f;
                if(!solid[m]){
                    static foreach(k;0..K){
                        a[k]+=side*lim[idx][k];
                        b[k]-=side*(other?lim[dest][k]:slope[m][k]);
                    }
                    if(!valid(a)||!valid(b)){a=patch.u[c];b=other?pool[other].u[c^bit]:grid[m];}
                }else{b=a;b[axis]*=-1;}
                if(side>0)face(a,b,axis,h,f);else face(b,a,axis,h,f);
                static foreach(k;0..K){
                    increments[idx][k]-=2*side*f[k];
                    if(other)increments[dest][k]+=2*side*f[k];
                    if(outer)rightFlux[side>0?n:m][k]+=.25*f[k];
                }
            }
        }
    }
}
void restrictFine(){
    foreach(i;1..active+1){
        ref patch=pool[i];
        bool ok=true;
        foreach(c;0..8){
            ref u=patch.u[c];
            static foreach(k;0..K)u[k]+=increments[8*i+c][k];
            if(!valid(u))ok=false;
        }
        ref q=grid[patch.n];
        auto avg=average(patch);
        static foreach(k;0..K)syncError=max(syncError,abs(avg[k]-q[k]));
        if(!ok){foreach(ref u;patch.u)u=q;limited++;}
        else q=avg;
    }
}
void saveFine(ref File outFile,double dt){
    ubyte[] bytes;
    foreach(ref p;pool[1..active+1]){
        bytes~=[cast(ubyte)(p.n%X),cast(ubyte)(p.n/X%Y),cast(ubyte)(p.n/B)];
        foreach(c,ref u;p.u){
            bytes~=quant(800*u[P]+1100*u[D]*min(1.0,8*(abs(u[1])+abs(u[2])+abs(u[3]))));
            bytes~=quant(155*(pressure(u)*1.4/u[R]-1));
            ref o=optics[slot[p.n]*8+c];
            bytes~=quant(155*o.rate);
            bytes~=quant(340*o.heat/dt);bytes~=quant(4500*u[S]);
        }
    }
    outFile.writefln("'%s',",Base64.encode(bytes));
}
void sweep(int axis,int stride,int count,double h){
    if(!firstOrder)reconstruct(axis,stride,count);
    resolve(axis,stride,h);
    Cell env=ambient();
    foreach(z;0..(axis==3?1:Z))foreach(y;0..(axis==2?1:Y))foreach(x;0..(axis==1?1:X)){
        int base=x+y*X+z*B;
        Cell prev=0,flux=0;
        foreach(i;0..count+1){
            int n=base+(i-1)*stride,m=n+stride;
            bool hasL=i>0&&!solid[n],hasR=i<count&&!solid[m];
            if(!hasL&&!hasR)continue;
            Cell a=hasL?grid[n]:env,b=hasR?grid[m]:env;
            if(!hasL && (sealed||i>0||axis==2)){a=b;a[axis]*=-1;}
            if(!hasR && (sealed||i<count)){b=a;b[axis]*=-1;}
            if(hasL&&hasR&&!firstOrder){
                static foreach(k;0..K){a[k]+=slope[n][k];b[k]-=slope[m][k];}
            }
            if((hasL&&slot[n])||(hasR&&slot[m]))flux=rightFlux[n];else face(a,b,axis,h,flux);
            if(hasL)static foreach(k;0..K)grid[n][k]+=prev[k]-flux[k];
            if(hasL!=hasR)static foreach(k;0..K)boundary[k]+=hasR?flux[k]:-flux[k];
            prev=flux;
        }
    }
    restrictFine();
}
struct OpticalCell { double rate=0,heat=0; Vec alpha=0,source=0,hit=0,kick=0; }
OpticalCell[] optics;
double fineBurn=0,fineEmit=0,fineAbsorb=0;
// S is an optical tracer of carbonaceous product, not additional gas mass.
double formed=0,oxidized=0;
double react(ref Cell q,double dt,double time,double start,double volume){
        double T=pressure(q)*1.4/q[R];
        // A moving ignition cue sets the onset only. All heat comes from fuel.
        double cue=clamp((time-start+.06)*12,0.0,1.0);
        double gate=clamp(cue+max(0.0,T-1.09)*.55,0.0,1.0);
        double delta=min(q[F],q[O])*(1-exp(-dt*7*gate*q[O]/(.12*q[R]+q[O])));
        if(delta>0||q[S]>0){
            double hot=clamp((T-1.035)*3.1,0.0,1.0);
            double richness=q[F]/(.02*q[R]+q[F]+q[O]);
            double make=delta*(.08+.92*richness)*(.28+.72*hot);
            double loss=(q[S]+make)*(1-exp(-dt*2.6*hot*q[O]/(.18*q[R]+q[O])));
            q[S]+=make-loss;
            formed+=volume*make;oxidized+=volume*loss;
        }
        q[F]-=delta;q[O]-=delta;q[P]+=2*delta;
        return delta;
}
void sources(double dt,double time){
    foreach(z;0..Z)foreach(y;0..Y)foreach(x;0..X){
        int n=x+y*X+z*B;
        if(solid[n])continue;
        ref q=grid[n];
        double delta=0;
        if(slot[n]){
            ref patch=pool[slot[n]];
            foreach(c,ref u;patch.u){
                double d=react(u,dt,time,onset[n],.125);
                optics[slot[n]*8+c].rate=d/dt;
                delta+=d*.125;
            }
            q=average(patch);
            fineBurn+=delta;
        }else delta=react(q,dt,time,onset[n],1);
        burn[n]=delta/dt;reacted+=delta;
        // External buoyancy work and excess internal-energy loss.
        double old=kinetic(q);
        double force=sealed?0:dt*.75*max(0.0,1-q[R])*q[R];
        q[2]+=force;
        double dw=kinetic(q)-old;
        q[E]+=dw;external[E]+=dw;work+=dw;
        external[2]+=force;
        quota+=delta/8;
        if(quota>=1){quota-=1;ignite(n,x,y,z);}
    }
}
enum mass=.016;
struct Ember{
    double[3] pos,v;
    double heat;
    double energy() const {return heat+.5*mass*(v[0]*v[0]+v[1]*v[1]+v[2]*v[2]);}
    int index() const {return cast(int)pos[0]+X*cast(int)pos[1]+B*cast(int)pos[2];}
}
Ember[] sparks;
double quota=0,emitted=0,recycled=0,sparkLight=0,dragImpulse=0;
uint seed=123;
double rand01(){seed=1664525*seed+1013904223;return seed/4294967296.0;}
void ignite(int n,int x,int y,int z){
    Ember p;
    p.pos=[x+.5,y+.5,z+.5];
    double a=6.283185*rand01(),speed=.5+1.8*rand01();
    p.v=[speed*cos(a),2.7*rand01()-.6,speed*sin(a)];
    p.heat=mass*(1+rand01());
    foreach(k;0..3)grid[n][1+k]-=mass*p.v[k];
    grid[n][E]-=p.energy();
    sparks~=p;
}
Cell combined(){
    Cell c=sums();c[E]+=carried;
    foreach(ref p;sparks){
        foreach(k;0..3)c[k+1]+=mass*p.v[k];
        c[E]+=p.energy();
    }
    return c;
}
double[N] light=0,deposit=0,alpha=0;
void exchange(double dt){
    foreach(ref p;sparks){
        int n=p.index();
        ref q=grid[n];
        double before=p.energy(),drag=1-exp(-dt*1.65*q[R]);
        foreach(k;0..3){
            double dv=drag*(q[k+1]/q[R]-p.v[k]);
            p.v[k]+=dv;q[k+1]-=mass*dv;dragImpulse+=mass*abs(dv);
        }
        p.heat+=(mass*max(0.0,pressure(q)*1.4/q[R]-1)-p.heat)*(1-exp(-dt*1.4));
        q[E]+=before-p.energy();
        double pulse=p.heat*(1-exp(-dt*.85));
        p.heat-=pulse;light[n]+=pulse;sparkLight+=pulse;
        if(!sealed){
            before=p.energy();p.v[1]-=dt*2.2;
            external[2]-=mass*dt*2.2;external[E]+=p.energy()-before;
        }
        foreach(k;0..3){
            double old=p.pos[k];
            p.pos[k]+=dt*gasTime*p.v[k];
            if(p.pos[k]<0||p.pos[k]>=[X,Y,Z][k]||solid[p.index()]){
                p.pos[k]=old;boundary[k+1]-=2*mass*p.v[k];p.v[k]*=-1;
            }
        }
    }
}
// Effective visual bands in nm. Energy in parent-cell units, c in gas velocity units.
enum cStar=1_000_000.0;
enum Vec lambda=[650.0,550.0,450.0], albedo=[.59,.66,.73];
Vec[N] coeff=0,src=0,hit=0,pending=0,scatter=0,impulse=0;
double[N] returned=0;
Vec heating=0,issued=0,absorbedBand=0,escapedBand=0,stored=0,netKick=0,outMomentum=0;
double carried=0,totalImpulse=0,peakDv=0;
double totalLight(ref const Vec v){return v[0]+v[1]+v[2];}
void terminateRay(ref Vec incoming,int last,int axis,int sign){
    double energy=totalLight(incoming);
    if(energy==0)return;
    if(sealed)deposit[last]+=energy;
    else {radLoss+=energy;external[E]-=energy;}
    static foreach(b;0..3)escapedBand[b]+=incoming[b];
    double p=sign*energy/cStar;
    outMomentum[axis-1]+=p;
    external[axis]-=p;
}
void rays(int axis,int stride,int count){
    int bit=1<<(axis-1),u=1<<(axis%3),v=1<<((axis+1)%3);
    foreach(z;0..(axis==3?1:Z))foreach(y;0..(axis==2?1:Y))foreach(x;0..(axis==1?1:X)){
        int base=x+y*X+z*B;
        foreach(sign;[-1,1]){
            int step=sign*stride,n=base+(sign<0?(count-1)*stride:0);
            Vec incoming=0;
            Vec[4] lanes=0;
            bool split=false;
            foreach(i;0..count){
                if(slot[n]){
                    if(!split){
                        foreach(ref lane;lanes)static foreach(b;0..3)lane[b]=incoming[b]*.25;
                        split=true;
                    }
                    foreach(j;0..4){
                        int c=(j&1?u:0)+(j&2?v:0)+(sign<0?bit:0);
                        foreach(k;0..2){
                            ref o=optics[slot[n]*8+c];
                            double energy=0;
                            static foreach(b;0..3){{
                                double take=lanes[j][b]*o.alpha[b];
                                o.hit[b]+=take*8; energy+=take;
                                lanes[j][b]+=o.source[b]/48-take;
                            }}
                            o.kick[axis-1]+=8*sign*energy/cStar;
                            c^=bit;
                        }
                    }
                }else{
                    if(split){
                        static foreach(b;0..3)incoming[b]=lanes[0][b]+lanes[1][b]+lanes[2][b]+lanes[3][b];
                        split=false;
                    }
                    if(solid[n]){terminateRay(incoming,n-step,axis,sign);incoming[]=0;}
                    else{
                        double energy=0;
                        static foreach(b;0..3){{
                            double take=incoming[b]*coeff[n][b];
                            hit[n][b]+=take;energy+=take;
                            incoming[b]+=src[n][b]/6-take;
                        }}
                        impulse[n][axis-1]+=sign*energy/cStar;
                    }
                }
                n+=step;
            }
            assert(!split);
            terminateRay(incoming,n-step,axis,sign);
        }
    }
}
// Relative spectral radiance B_lambda; common factor cancels.
Vec[6501] planck=0;
void makeSpectrum(){
    auto lut=File("spectrum.js","w");
    lut.writeln("const spectrum=[");
    foreach(i;0..6501){
        double kelvin=max(300,i);
        Vec rad=0;
        static foreach(b;0..3)rad[b]=(550.0/lambda[b])^^5/(exp(14387768.77/(lambda[b]*kelvin))-1);
        double norm=totalLight(rad);
        static foreach(b;0..3)planck[i][b]=rad[b]/norm;
        if(i%10==0)lut.writefln("%.8f,%.8f,%.8f,",planck[i][0],planck[i][1],planck[i][2]);
    }
    lut.writeln("];");
}
double emit(ref Cell q,double dt,double width,double spark,ref Vec extinction,ref Vec source,double volume){
    double T=pressure(q)*1.4/q[R], optical=.34*q[P]+.24*q[D]+2.5*q[S];
    double a=1-exp(-optical);
    double pulse=min(max(0.0,(T-1)*q[R]/.56),dt*.46*a*max(0.0,T*T*T*T-1));
    q[E]-=pulse;
    // Artistic color temperature calibration from normalized gas temperature.
    ref weights=planck[cast(int)clamp(300+4350*(T-1),300.0,6500.0)];
    static foreach(b;0..3){
        extinction[b]=1-exp(-width*optical*(550.0/lambda[b]));
        source[b]=pulse*weights[b]+spark*[.65,.28,.07][b];
        issued[b]+=volume*source[b];
    }
    return pulse+spark;
}
void push(ref Cell q,ref Vec impulseCell,double volume){
    double sq=0;
    static foreach(k;0..3){
        q[k+1]+=impulseCell[k];
        netKick[k]+=volume*impulseCell[k];
        sq+=impulseCell[k]*impulseCell[k];
    }
    double dp=sqrt(sq);
    totalImpulse+=volume*dp;peakDv=max(peakDv,dp/q[R]);
    // Total energy already includes absorption. Do not inject kinetic energy twice.
}
void radiation(double dt){
    deposit[]=0;
    foreach(n;0..N)if(!solid[n]){
        if(slot[n]){
            foreach(c,ref child;pool[slot[n]].u){
                ref o=optics[slot[n]*8+c];
                o.heat=0;o.kick[]=0;
                double S=emit(child,dt,.25,light[n],o.alpha,o.source,.125);
                emitted+=S*.125;fineEmit+=S*.125;
            }
        }else emitted+=emit(grid[n],dt,.5,light[n],coeff[n],src[n],1);
    }
    returned[]=0;
    foreach(n;0..N){scatter[n][]=0;impulse[n][]=0;}
    stored[]=0;
    foreach(order;0..3){
        rays(1,1,X);rays(2,X,Y);rays(3,B,Z);
        foreach(n;0..N){
            Vec heat=0,redirect=0;
            if(slot[n]){
                foreach(c;0..8){
                    ref o=optics[slot[n]*8+c];
                    static foreach(b;0..3){{
                        double d=o.hit[b]*(1-albedo[b]);
                        o.heat+=d;
                        o.source[b]=o.hit[b]*albedo[b];
                        heat[b]+=d*.125;redirect[b]+=o.source[b]*.125;
                        if(order==1)o.source[b]+=pending[n][b];
                        o.hit[b]=0;
                    }}
                }
            }else{
                static foreach(b;0..3){
                    heat[b]=hit[n][b]*(1-albedo[b]);
                    redirect[b]=hit[n][b]*albedo[b];
                    src[n][b]=redirect[b]+(order==1?pending[n][b]:0);
                    hit[n][b]=0;
                }
                deposit[n]+=totalLight(heat);
            }
            static foreach(b;0..3){
                absorbedBand[b]+=heat[b];scatter[n][b]+=redirect[b];
                if(order==2){pending[n][b]=redirect[b];stored[b]+=redirect[b];}
            }
            heating[order]+=totalLight(heat);
            if(order>0)returned[n]+=totalLight(heat);
        }
    }
    carried=totalLight(stored);
    foreach(n;0..N){
        if(slot[n]){
            ref patch=pool[slot[n]];
            double wall=deposit[n];
            foreach(c,ref child;patch.u){
                ref o=optics[slot[n]*8+c];
                child[E]+=o.heat+wall;
                push(child,o.kick,.125);
                static foreach(k;0..3)impulse[n][k]+=o.kick[k]*.125;
                deposit[n]+=o.heat*.125;
            }
            grid[n]=average(patch);
            fineAbsorb+=deposit[n];
        }else if(!solid[n]){
            grid[n][E]+=deposit[n];
            push(grid[n],impulse[n],1);
        }
        recycled+=deposit[n];light[n]=0;
    }
}
alias Vec=double[3];
Vec[N] velocity=0,omega=0;
double[N] strength=0;
double swirlWork=0;
void confine(double dt){
    foreach(n;0..N)foreach(k;0..3)velocity[n][k]=grid[n][k+1]/grid[n][R];
    foreach(z;1..Z-1)foreach(y;1..Y-1)foreach(x;1..X-1){
        int n=x+y*X+z*B;
        if(solid[n])continue;
        ref w=omega[n];
        w[0]=.5*(velocity[n+X][2]-velocity[n-X][2]-velocity[n+B][1]+velocity[n-B][1]);
        w[1]=.5*(velocity[n+B][0]-velocity[n-B][0]-velocity[n+1][2]+velocity[n-1][2]);
        w[2]=.5*(velocity[n+1][1]-velocity[n-1][1]-velocity[n+X][0]+velocity[n-X][0]);
        strength[n]=sqrt(w[0]*w[0]+w[1]*w[1]+w[2]*w[2]);
    }
    foreach(z;2..Z-2)foreach(y;2..Y-2)foreach(x;2..X-2){
        int n=x+y*X+z*B;
        if(solid[n]||strength[n]<1e-6)continue;
        ref q=grid[n];ref w=omega[n];
        double a=strength[n+1]-strength[n-1],b=strength[n+X]-strength[n-X],c=strength[n+B]-strength[n-B];
        double scale=dt*gasTime*.34/(1+60*strength[n])*q[R]*min(1.0,12*q[P])/(sqrt(a*a+b*b+c*c)+1e-6);
        Vec force=[b*w[2]-c*w[1],c*w[0]-a*w[2],a*w[1]-b*w[0]];
        double old=kinetic(q);
        foreach(k;0..3){double dp=force[k]*scale;q[k+1]+=dp;external[k+1]+=dp;}
        double dw=kinetic(q)-old;
        q[E]+=dw;external[E]+=dw;work+=dw;swirlWork+=dw;
    }
}
// Directional optical depth from the skylight, one plane at a time.
double[N] depth=0;
void shadow(){
    foreach_reverse(y;0..Y)foreach(z;0..Z)foreach(x;0..X){
        int n=x+y*X+z*B;
        double tau=0;
        if(y<Y-1){
            int up=n+X;
            tau=.44*depth[up]+(x>0?.37*depth[up-1]:0)+(z<Z-1?.19*depth[up+B]:0);
        }
        depth[n]=solid[n]?8:tau+.38*grid[n][P]+.225*grid[n][D]+3.1*grid[n][S];
    }
}
File diagnostic;
int[N] labels=0,queue=0;
int[N][3] previous=0;
void diagnose(int frame,double t){
    foreach(level,threshold;[1.32,1.42,1.52]){
        foreach(n;0..N)labels[n]=!solid[n]&&pressure(grid[n])*1.4/grid[n][R]>=threshold?-1:0;
        int id=0,kept=0;
        int[int] branches;
        foreach(start;0..N)if(labels[start]<0){
            int head=0,tail=1;
            queue[0]=start;labels[start]=++id;
            int[int] hits;
            while(head<tail){
                int n=queue[head++];
                int old=previous[level][n];
                if(old>0)hits[old]++;
                foreach(d;[-1,1,-X,X,-B,B]){
                    int m=n+d;
                    if(m<0||m>=N||(d==1&&n%X==X-1)||(d==-1&&n%X==0)||(d==X&&n%B>=B-X)||(d==-X&&n%B<X))continue;
                    if(labels[m]<0){queue[tail++]=m;labels[m]=id;}
                }
            }
            if(tail<64){foreach(n;queue[0..tail])labels[n]=0;continue;}
            kept++;
            int parent=0,best=0;
            foreach(old,v;hits)if(v>best){best=v;parent=old;}
            if(best*2>=tail)branches[parent]++;
            diagnostic.writefln("%d,%.5f,%.2f,%d,%d,%d,%d",frame,t,threshold,id,tail,parent,best);
        }
        previous[level][]=labels[];
    }
}
void advance(double dt,double time){
    sources(dt,time);exchange(dt);syncSources();radiation(dt);if(!sealed)confine(dt/(1+time*time*.48));
    syncSources();
    sweep(1,1,X,dt*gasTime);sweep(2,X,Y,dt*gasTime);sweep(3,B,Z,dt*gasTime);
}
ubyte quant(double v){return cast(ubyte)clamp(v,0.0,255.0);}
void main(string[] args){
    optics=new OpticalCell[8*(capacity+1)];
    pool=new Patch[capacity+1];increments=new Cell[8*(capacity+1)];lim=new Cell[increments.length];
    setup();makeSpectrum();
    if(args.length>1&&args[1]=="base")firstOrder=true;
    if(args.length>1&&!firstOrder){
        sealed=true;
        foreach(j;0..110){if(j%10==0)regrid();advance(.0025,j*.0025);}
        assert(fineBurn>0&&fineAbsorb>0&&abs(emitted-recycled-carried)<8e-6 && heating[2]>0);
        Cell last=combined();
        assert(reacted>0 && boundary[R]==0 && boundary[E]==0);
        assert(abs(last[R]-initial[R])<1e-6 && abs(last[E]-initial[E])<8e-5);
        assert(abs(last[P]-2*reacted)<1e-6);
        writefln("closed: reacted %.8f mass residual %.5e energy residual %.5e product residual %.5e",reacted,last[R]-initial[R],last[E]-initial[E],last[P]-2*reacted);
        return;
    }
    diagnostic=File("regions.csv","w");
    diagnostic.writeln("frame,time,threshold,id,cells,parent,overlap");
    auto carbon=File("carbon.csv","w");
    carbon.writeln("frame,formed,oxidized,remaining,boundary,residual");
    auto fine=File("fine.js","w"),metrics=File("amr.csv","w");
    fine.writeln("const fineFrames=[");
    metrics.writeln("frame,active,created,dropped,limited,maxMismatch,fineBurn,fineEmit,fineAbsorb");
    auto bands=File("bands.csv","w");
    bands.writeln("frame,nm,emitted,absorbed,out,pending,energyError,impulseL1,peakDv,vectorError");
    auto illumination=File("light.js","w");
    illumination.writeln("const lightFrames=[");
    auto sf=File("embers.js","w");
    sf.writeln("const sparks=[");
    auto file=File("cloud.js","w"),log=File("balance.csv","w");
    log.writeln("frame,time,mass,energy,fuel,product,burned,radiated,work,massResidual,energyResidual,momentumResidual,speciesResidual,peakT,peakRate,cfl,emitted,absorbed,sparkLight,dragL1,count,swirlWork,directHeat,onceHeat,multiHeat,pending");
    file.writeln("const gasFrames=[");
    double time=-.6;
    foreach(frame;0..180){
        double dt=(frame>=18&&frame<88?.39:1)/300;
        regrid();
        foreach(j;0..10){
            if(time>=-1e-7)advance(dt,time);
            time+=dt;
        }
        double momentumError=0;
        foreach(k;0..3)momentumError=max(momentumError,abs(netKick[k]+outMomentum[k]));
        assert(momentumError<1e-9);
        foreach(b;0..3){
            double errBand=issued[b]-absorbedBand[b]-escapedBand[b]-stored[b];
            assert(abs(errBand)<8e-6);
            bands.writefln("%d,%d,%.9f,%.9f,%.9f,%.9f,%.4e,%.10f,%.5e,%.5e",frame,cast(int)lambda[b],issued[b],absorbedBand[b],escapedBand[b],stored[b],errBand,totalImpulse,peakDv,momentumError);
        }
        bands.flush();
        assert(syncError<1e-8);
        saveFine(fine,dt);
        metrics.writefln("%d,%d,%d,%d,%d,%.4e,%.9f,%.9f,%.9f",frame,active,created,removed,limited,syncError,fineBurn,fineEmit,fineAbsorb);
        metrics.flush();fine.flush();
        sf.write("[");
        foreach(ref p;sparks)sf.writef("%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.4f,",
            (p.pos[0]*.5-28.5)*18,(p.pos[1]*.5-6.5)*18-164,(p.pos[2]*.5-22.5)*18-80,
            p.v[0]*10,p.v[1]*10,p.v[2]*10,min(1.0,p.heat/mass));
        sf.writeln("],");
        assert(abs(emitted-recycled-radLoss-carried)<8e-6);
        shadow();diagnose(frame,time);
        Cell total=combined(),err=0;
        static foreach(k;0..K)err[k]=total[k]-initial[k]-boundary[k]-external[k];
        double tracerErr=err[S]-formed+oxidized;
        carbon.writefln("%d,%.9f,%.9f,%.9f,%.9f,%.4e",frame,formed,oxidized,total[S],boundary[S],tracerErr);
        carbon.flush();assert(abs(tracerErr)<8e-6);
        double ms=max(abs(err[1]),abs(err[2]),abs(err[3]));
        double species=max(abs(err[F]+reacted),abs(err[O]+reacted),abs(err[P]-2*reacted));
        assert(abs(err[R])<8e-6 && abs(err[E])<8e-5 && ms<8e-6 && species<8e-6 && maxCfl<1);
        ubyte[] data,press,lighting;
        double peak=0,rate=0,lum=0;
        foreach(z;0..Z)foreach(y;0..Y){
            int row=z*B+y*X,lo=X,hi=0;
            foreach(x;0..X){
                int n=row+x;ref q=grid[n];
                double p=pressure(q),T=p*1.4/q[R];
                assert(isFinite(T)&&T>0 && min(q[F],q[O],q[P],q[S])>=-1e-9 && q[F]+q[O]+q[P]<=q[R]+1e-8);
                peak=max(peak,T);rate=max(rate,burn[n]);lum+=burn[n]/8;
                if(q[P]+burn[n]+q[D]*min(1.0,abs(q[1])+abs(q[2])+abs(q[3]))>.0009){lo=min(lo,x);hi=x;}
                if(time>0&&time<1.65&&!(x%2||y%2||z%2))press~=quant(128+750*(p-1/1.4));
            }
            if(hi<lo)continue;
            data~=[cast(ubyte)z,cast(ubyte)y,cast(ubyte)lo,cast(ubyte)hi];
            foreach(x;lo..hi+1){
                int n=row+x;ref q=grid[n];
                double T=pressure(q)*1.4/q[R];
                double dust=q[D]*min(1.0,8*(abs(q[1])+abs(q[2])+abs(q[3])));
                data~=quant(800*q[P]+1100*dust);
                data~=quant(155*(T-1));
                data~=quant(155*burn[n]);data~=quant(340*deposit[n]/dt);
                foreach(k;0..3)data~=quant(128+1900*omega[n][k]);
                data~=quant(255*exp(-depth[n]));
                foreach(b;0..3)lighting~=quant(315*sqrt(scatter[n][b]/dt));
                double mag=0;foreach(k;0..3)mag+=impulse[n][k]*impulse[n][k];
                lighting~=quant(560*sqrt(sqrt(mag)*cStar/dt));
                lighting~=quant(4500*q[S]);
            }
        }
        illumination.writefln("'%s',",Base64.encode(lighting));illumination.flush();
        file.writefln("[%.5f,%.4f,'%s','%s'],",time,lum,Base64.encode(data),Base64.encode(press));
        log.writefln("%d,%.7f,%.10f,%.10f,%.9f,%.9f,%.9f,%.9f,%.9f,%.4e,%.4e,%.4e,%.4e,%.6f,%.6f,%.5f,%.9f,%.9f,%.9f,%.9f,%d,%.9f,%.9f,%.9f,%.9f,%.9f",frame,time,total[R],total[E],total[F],total[P],reacted,radLoss,work,err[R],err[E],ms,species,peak,rate,maxCfl,emitted,recycled,sparkLight,dragImpulse,sparks.length,swirlWork,heating[0],heating[1],heating[2],carried);
        if(frame%3==0){writeln(frame," ",peak," ",rate," ",maxCfl);stdout.flush();log.flush();diagnostic.flush();file.flush();sf.flush();}
    }
    file.writeln("];");sf.writeln("];");fine.writeln("];");illumination.writeln("];");
}

