module billow;
import std.string : split;
import std.stdio, std.math, std.algorithm, std.base64, std.conv;
enum X=112,Y=80,Z=88,B=X*Y,N=B*Z;
struct V {
    float x=0,y=0,z=0;
    V opBinary(string op)(V b) const if(op=="+") { return V(x+b.x,y+b.y,z+b.z); }
    V opBinary(string op)(V b) const if(op=="-") { return V(x-b.x,y-b.y,z-b.z); }
    V opBinary(string op)(float s) const if(op=="*") { return V(s*x,s*y,s*z); }
    float norm2() const {return x*x+y*y+z*z;}
}
static assert(V.sizeof==12);
V lerp(V a,V b,float s){return a+(b-a)*s;}
V sample(const(V)[] f,float x,float y,float z){
    x=clamp(x,0.0f,X-1.001f);y=clamp(y,0.0f,Y-1.001f);z=clamp(z,0.0f,Z-1.001f);
    int i=cast(int)x,j=cast(int)y,k=cast(int)z,n=i+j*X+k*B;
    x-=i;y-=j;z-=k;
    auto lo=lerp(lerp(f[n],f[n+1],x),lerp(f[n+X],f[n+X+1],x),y);
    n+=B;
    return lerp(lo,lerp(lerp(f[n],f[n+1],x),lerp(f[n+X],f[n+X+1],x),y),z);
}
V curl(V dx,V dy,V dz){return V(dy.z-dz.y,dz.x-dx.z,dx.y-dy.x)*.5f;}
V trace(const(V)[] flow,int n,int x,int y,int z,float dt){
    auto p=V(x,y,z)-flow[n]*(.5f*dt);
    return V(x,y,z)-sample(flow,p.x,p.y,p.z)*dt;
}
void main(string[] args){
    auto gas=File(args.length>2?args[2]:"../advected/cloud.js","r");
    gas.readln();
    auto heat=new float[N],tmp=heat.dup,stretch=heat.dup;
    tmp[]=0;stretch[]=0;
    auto roll=new V[N],lift=roll.dup,nextLift=lift.dup;
    auto stats=File("roll.csv","w");
    stats.writeln("frame,peakUp,peakDown,peakStretch,splitCells,peakLift");
    auto mask=new bool[N];
    auto input=File("../advected/velocity.bin","rb");
    auto output=File("motion.js","w"),log=File("motion.csv","w");
    log.writeln("frame,dt,maxSpeed,maxTravel,active,rmsCells,clippedComponents,samples,staticSSE,flowSSE");
    output.writeln("const folds=[");
    auto v=new V[N],prev=v.dup,mid=v.dup,a=v.dup,b=v.dup,pot=v.dup,last=v.dup,current=v.dup;
    // Constant flow moves a material point, but has no shear or expansion.
    mid[]=V(4,-2,1);
    assert(trace(mid,10+10*X+10*B,10,10,10,.5f)==V(8,11,9.5f));
    assert(curl(V(0,2,0),V(-2,0,0),V())==V(0,0,2));
    foreach(z;0..Z)foreach(y;0..Y)foreach(x;0..X){
        a[x+y*X+z*B]=V(sin(.72f*z+.41f*y)+.55f*cos(1.45f*y-.66f*x),
          cos(.58f*x-.52f*z)+.63f*sin(1.3f*z+.71f*y),
          sin(.64f*y+.43f*x)+.55f*cos(1.46f*x-.83f*z));
    }
    auto packed=new ubyte[N*3+Y*Z*4];
    foreach(frame;0..(args.length>1?args[1].to!int:180)){
        assert(input.rawRead(v).length==N);
        // Skip empty space only in the exported volume, never in the solver.
        auto cells=Base64.decode(gas.readln().split("'")[1]);
        mask[]=false;heat[]=0;
        for(int i=0;i<cells.length;){
            int z=cells[i++],y=cells[i++],x=cells[i++],end=cells[i++];
            foreach(xx;x..end+1){
                heat[z*B+y*X+xx]=min(1.0f,cells[i+1]/80.0f)*min(1.0f,cells[i]/32.0f);
                if(cells[i]>0){
                    foreach(zz;max(0,z-3)..min(Z,z+4))foreach(yy;max(0,y-3)..min(Y,y+4))
                        mask[zz*B+yy*X+max(0,xx-3)..zz*B+yy*X+min(X,xx+4)]=true;
                }
                i+=8;
            }
        }
        float dt=frame<18?0:frame<88?.013f:1.0f/30;
        // Smooth the thermal proxy before taking second differences.
        foreach(pass;0..6){
            foreach(z;1..Z-1)foreach(y;1..Y-1)foreach(x;1..X-1){
                int n=x+y*X+z*B;
                tmp[n]=.25f*heat[n]+.125f*(heat[n-1]+heat[n+1]+heat[n-X]+heat[n+X]+heat[n-B]+heat[n+B]);
            }
            swap(heat,tmp);
        }
        float up=0,down=0,strong=0,raised=0;
        int split=0;
        // curl curl (0,H,0), centered differences over two cells.
        foreach(z;2..Z-2)foreach(y;2..Y-2)foreach(x;2..X-2){
            int n=x+y*X+z*B;
            float xy=heat[n+X+1]-heat[n+X-1]-heat[n-X+1]+heat[n-X-1];
            float zy=heat[n+X+B]-heat[n+X-B]-heat[n-X+B]+heat[n-X-B];
            float yy=4*heat[n]-heat[n+2]-heat[n-2]-heat[n+2*B]-heat[n-2*B];
            roll[n]=V(xy,yy,zy)*17;
            up=max(up,roll[n].y);down=min(down,roll[n].y);
        }
        float peak=0,travel=0;
        foreach(n;0..N){
            mid[n]=(prev[n]+v[n])*.5f+roll[n];
            peak=max(peak,v[n].norm2);
        }
        float blend=1-exp(-2.8f*dt);
        foreach(z;1..Z-1)foreach(y;1..Y-1)foreach(x;1..X-1){
            int n=x+y*X+z*B;
            auto from=trace(mid,n,x,y,z,dt);
            travel=max(travel,(V(x,y,z)-from).norm2);
            V dx=v[n+1]-v[n-1],dy=v[n+X]-v[n-X],dz=v[n+B]-v[n-B];
            V spin=curl(dx,dy,dz);
            float expansion=max(0.0f,.5f*(dx.x+dy.y+dz.z));
            float activity=sqrt(spin.norm2+.32f*expansion*expansion);
            // Axial strain along the resolved vorticity.
            V axial=(dx*spin.x+dy*spin.y+dz*spin.z)*.5f;
            float rate=max(0.0f,(axial.x*spin.x+axial.y*spin.y+axial.z*spin.z)/(spin.norm2+.04f));
            strong=max(strong,rate);
            float branch=rate/(rate+1.35f);
            stretch[n]=branch;
            if(branch>.5f && heat[n]>.1f)split++;
            auto disp=sample(lift,from.x,from.y,from.z)*(1-2.3f*dt)+roll[n]*dt;
            nextLift[n]=disp*min(1.0f,3.4f/sqrt(disp.norm2+1e-9f));
            raised=max(raised,nextLift[n].y);
            V carry=sample(a,from.x,from.y,from.z);
            // Replace dissipated modes gradually. Time is solver time.
            float phase=frame<88?(frame-17)*.013f:.91f+(frame-87)/30.0f;
            V fresh=V(sin(.71f*y+.53f*z+phase*2)+.65f*cos(1.38f*z-.66f*x-phase),
              cos(.68f*z-.54f*x-phase)+.65f*sin(1.34f*x+.72f*y+phase*2),
              sin(.64f*x+.52f*y+phase)+.65f*cos(1.46f*y-.74f*z-phase*2));
            // Shorter modes grow preferentially where a vortex stretches.
            V child=V(sin(1.47f*y+phase),cos(1.52f*z-phase),sin(1.6f*x+phase));
            b[n]=lerp(carry,fresh+child*(1.6f*branch),blend*(1+branch));
            b[n]=b[n]+axial*(dt*.3f/(1+sqrt(axial.norm2)));
            pot[n]=b[n]*(3.8f*activity/(activity+1.65f));
        }
        swap(a,b);swap(v,prev);swap(lift,nextLift);
        stats.writefln("%d,%.5f,%.5f,%.5f,%d,%.5f",frame,up,down,strong,split,raised);
        int count=0,used=0,clipped=0,observed=0;
        double stationary=0,transported=0;
        double sum=0;
        foreach(z;1..Z-1)foreach(y;1..Y-1){
            int head=used,lo=X,hi=0;
            used+=4;
            foreach(x;1..X-1){
                int n=x+y*X+z*B;
                V d=curl(pot[n+1]-pot[n-1],pot[n+X]-pot[n-X],pot[n+B]-pot[n-B]);
                assert(isFinite(d.norm2));
                // Transport the finished pattern too. Regenerating curl in
                // world space each step can lock the result to a fixed cell.
                V foot=trace(mid,n,x,y,z,dt);
                V along=sample(last,foot.x,foot.y,foot.z);
                if(dt>0){
                    float dist=sqrt((V(x,y,z)-foot).norm2);
                    float replenish=min(.085f,.23f*dist);
                    float renew=blend*(1+1.8f*stretch[n]);
                    d=along*((1-renew)*(1+replenish))+d*renew;
                    d=d*min(1.0f,4.8f/sqrt(d.norm2+1e-10f));
                }
                current[n]=d;
                // Compare one-step predictions on active moving cells only.
                if(dt>0 && mask[n] && d.norm2>.04f && mid[n].norm2*dt*dt>.01f){

                    stationary+=(d-last[n]).norm2;
                    transported+=(d-along).norm2;
                    observed++;
                }
                // Inverse sampling offset for the accumulated buoyant motion.
                d=d*.94f-lift[n];
                d=d*min(1.0f,5.2f/sqrt(d.norm2+1e-10f));
                assert(isFinite(d.norm2));
                if(mask[n] && d.norm2>.0016f){lo=min(lo,x);hi=x;count++;sum+=d.norm2;}
                if(x<lo)continue;
                static foreach(k;0..3){
                    if(abs(d.tupleof[k])>5.29f)clipped++;
                    packed[used++]=cast(ubyte)clamp(round(128+24*d.tupleof[k]),0.0f,255.0f);
                }
            }
            if(hi<lo){used=head;continue;}
            packed[head]=cast(ubyte)z;packed[head+1]=cast(ubyte)y;
            packed[head+2]=cast(ubyte)lo;packed[head+3]=cast(ubyte)hi;
            used=head+4+3*(hi-lo+1);
        }
        log.writefln("%d,%.7f,%.5f,%.5f,%d,%.6f,%d,%d,%.7f,%.7f",frame,dt,sqrt(peak),sqrt(travel),count,sqrt(sum/max(1,count)),clipped,observed,stationary,transported);
        swap(last,current);
        output.writefln("'%s',",Base64.encode(packed[0..used]));
    }
    output.writeln("];");
}
