module veil;
import std.stdio, std.math, std.algorithm, std.base64;
enum X=100,Y=64,Z=48,B=X*Y,N=B*Z;
struct Gas {
 float u=0,v=0,w=0,rho=0,lit=0;
}
struct Source {float x,y,z,u,v,w,weight,shard;}
static assert(Source.sizeof==32);
Gas mix(Gas a,Gas b,float f){
 Gas r;
 static foreach(k;0..5)r.tupleof[k]=a.tupleof[k]+f*(b.tupleof[k]-a.tupleof[k]);
 return r;
}
Gas sample(Gas[] a,float x,float y,float z){
 x=clamp(x,0.0f,X-1.001f);y=clamp(y,0.0f,Y-1.001f);z=clamp(z,0.0f,Z-1.001f);
 int i=cast(int)x,j=cast(int)y,k=cast(int)z,n=i+j*X+k*B;
 x-=i;y-=j;z-=k;
 auto l=mix(mix(a[n],a[n+1],x),mix(a[n+X],a[n+X+1],x),y);
 n+=B;
 return mix(l,mix(mix(a[n],a[n+1],x),mix(a[n+X],a[n+X+1],x),y),z);
}
void main(string[] args){
 bool still=args.length>1;
 auto file=File("sources.bin","rb"),log=File(still?"passive.csv":"mist.csv","w");
 log.writeln("frame,sources,sumDensity,occupied,peak,meanY,flowRms");
 File js;
 if(!still){js=File("mist.js","w");js.writeln("const mist=[");}
 auto a=new Gas[N],b=a.dup,inject=a.dup;
 auto div=new float[N];div[]=0;
 auto p=div.dup,q=p.dup;
 auto bytes=new ubyte[2*N+4*Y*Z];
 foreach(frame;0..285){
    uint[1] size;
    assert(file.rawRead(size[]).length==1);
    auto src=new Source[size[0]];
    assert(file.rawRead(src).length==src.length);
    if(frame<98)continue;
    inject[]=Gas();
    foreach(s;src){
        float x=s.x/.11f+49.5f,y=s.y/.11f+31.5f,z=s.z/.11f+23.5f;
        int i=cast(int)round(x),j=cast(int)round(y),k=cast(int)round(z);
        int R=s.shard>0?4:2;
        foreach(zz;max(1,k-R)..min(Z-1,k+R+1))
        foreach(yy;max(1,j-R)..min(Y-1,j+R+1))
        foreach(xx;max(1,i-R)..min(X-1,i+R+1)){
            float d=((x-xx)^^2+(y-yy)^^2+(z-zz)^^2)/(R*R);
            if(d>=1)continue;
            float weight=s.weight*(1-d)^^2;
            ref g=inject[xx+yy*X+zz*B];
            g.u+=s.u*weight;g.v+=s.v*weight;g.w+=s.w*weight;
            g.rho+=weight;g.lit+=weight*(1-s.shard);
        }
    }
    float[X] sx;float[Y] sy;float[Z] sz;
    foreach(i;0..X)sx[i]=sin(i*.42f+.073f*frame);
    foreach(i;0..Y)sy[i]=cos(i*.52f-.051f*frame);
    foreach(i;0..Z)sz[i]=sin(i*.47f+.064f*frame);
    foreach(z;1..Z-1)foreach(y;1..Y-1)foreach(x;1..X-1){
        int n=x+y*X+z*B;auto old=a[n];
        auto g=sample(a,x-old.u,y-old.v,z-old.w);
        auto h=inject[n];
        float f=1/(1+h.rho);
        float plume=min(1.0f,g.rho*3+h.rho);
        float twist=.032f*plume;
        g.u=.957f*g.u+f*(3.8f*h.u-.28f*h.rho*g.u)+twist*(sy[y]+sz[z]);
        g.v=.957f*g.v+f*(3.8f*h.v-.28f*h.rho*g.v)+twist*(sz[z]-sx[x])-.013f*plume;
        g.w=.957f*g.w+f*(3.8f*h.w-.28f*h.rho*g.w)+twist*(sx[x]-sy[y]);
        if(still)g.u=g.v=g.w=0;
        g.rho=min(2.5f,g.rho*.984f+.18f*h.lit/(1+.3f*h.lit)+.014f*(h.rho-h.lit));
        g.lit=min(1.0f,g.lit*.90f+.12f*h.lit);
        b[n]=g;
    }
    swap(a,b);
    if(!still){
        p[]=0;
        foreach(z;1..Z-1)foreach(y;1..Y-1)foreach(x;1..X-1){
            int n=x+y*X+z*B;
            div[n]=.5f*(a[n+1].u-a[n-1].u+a[n+X].v-a[n-X].v+a[n+B].w-a[n-B].w);
        }
        foreach(iter;0..8){
            foreach(z;1..Z-1)foreach(y;1..Y-1)foreach(x;1..X-1){
                int n=x+y*X+z*B;
                q[n]=(p[n+1]+p[n-1]+p[n+X]+p[n-X]+p[n+B]+p[n-B]-div[n])/6;
            }
            swap(p,q);
        }
    }
    double sum=0,moment=0,peak=0,energy=0;
    int count=0,len=0;
    foreach(z;1..Z-1)foreach(y;1..Y-1){
        int row=len,lo=X,hi=0;len+=4;
        foreach(x;1..X-1){
            int n=x+y*X+z*B;
            ref g=a[n];
            g.u-=.5f*(p[n+1]-p[n-1]);g.v-=.5f*(p[n+X]-p[n-X]);g.w-=.5f*(p[n+B]-p[n-B]);
            sum+=g.rho;moment+=g.rho*(y-31.5)*.11;peak=max(peak,g.rho);
            energy+=g.rho*(g.u*g.u+g.v*g.v+g.w*g.w);
            if(g.rho>.03f)count++;
            if(g.rho>.001f){lo=min(lo,x);hi=x;}
            if(x<lo)continue;
            bytes[len++]=cast(ubyte)round(160*sqrt(g.rho));
            bytes[len++]=cast(ubyte)round(255*g.lit);
        }
        if(lo>hi){len=row;continue;}
        bytes[row]=cast(ubyte)z;bytes[row+1]=cast(ubyte)y;bytes[row+2]=cast(ubyte)lo;bytes[row+3]=cast(ubyte)hi;
        len=row+4+2*(hi-lo+1);
    }
    assert(isFinite(energy)&&isFinite(sum));
    log.writefln("%d,%d,%.5f,%d,%.5f,%.5f,%.5f",frame,src.length,sum,count,peak,moment/max(sum,1e-8),sqrt(energy/max(sum,1e-8)));
    if(!still)js.writefln("'%s',",Base64.encode(bytes[0..len]));
 }
 if(!still)js.writeln("];");
}
