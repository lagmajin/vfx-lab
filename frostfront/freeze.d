module freeze;
import std.stdio, std.math, std.algorithm, std.base64, std.random;
enum W=480,H=320,N=W*H;
enum frames=120,sub=7;
struct State {float temp=-.58f,ice=0;}
void main(string[] args){
    bool control=args.length>1 && args[1]=="control";
    float latent=control?0:1.36f;
    auto a=new State[N],b=a.dup;
    auto pref=new int[N],direction=pref.dup,nextDir=pref.dup;
    auto defect=new float[N],texture=defect.dup;
    auto nucleate=new int[N];
    nucleate[]=int.max;direction[]= -1;texture[]=0;
    auto rng=Random(65324);
    foreach(i;0..N){
        defect[i]=uniform(.7f,1.3f,rng);
        pref[i]=uniform(0,1000,rng);
    }
    nucleate[N/2+W/2]=0;
    foreach(k;0..32)nucleate[uniform(0,N,rng)]=uniform(100,420,rng);
    auto csv=File(control?"control.csv":"thermal.csv","w");
    csv.writeln("frame,solid,meanT,peakT,sink,residual");
    File js;
    if(!control){js=File("fields.js","w");js.writeln("const fields=[");}
    auto bytes=new ubyte[4*N];
    double sink=0;
    foreach(frame;0..frames){
        foreach(step;frame*sub..frame*sub+sub){
            foreach(y;0..H){
                int off=y%2;
                int[6] delta=[1,W+off,W-1+off,-1,-W-1+off,-W+off];
                foreach(x;0..W){
                    int i=y*W+x;
                    auto t=a[i].temp,s=a[i].ice;
                    float flux=0,rate=0;
                    int best=direction[i];
                    foreach(k,j;delta){
                        int n=i+j;
                        if((x==0||x==W-1||y==0||y==H-1) &&
                           (n<0||n>=N||abs(n%W-x)>1))continue;
                        flux+=a[n].temp-t;
                        if(s>=1 || a[n].ice<.27f)continue;
                        int axis=direction[n];
                        int turn=(cast(int)k-axis+6)%6;
                        float growth=axis==6||turn==0?.89f:
                            ((turn==1||turn==5)&&pref[n]<34?.46f:.014f);
                        if(growth>rate){rate=growth;if(s==0)best=cast(int)k;}
                    }
                    if(step>=nucleate[i] && (s==0||direction[i]==6)){rate=1;best=6;}
                    float cool=.0075f*(-.64f-t);
                    float temp=t+.129f*flux+cool;
                    float ds=min(1-s,rate*defect[i]*max(0.0f,-temp));
                    if(latent>0)ds=min(ds,max(0.0f,-temp/latent));
                    b[i]=State(temp+latent*ds,s+ds);
                    nextDir[i]=ds>0?best:direction[i];
                    if(s==0&&ds>0)texture[i]=min(1.0f,ds*3);
                    sink+=cool;
                }
            }
            swap(a,b);swap(direction,nextDir);
        }
        double solid=0,mean=0;
        float peak=-2;
        foreach(i,c;a){
            solid+=c.ice;mean+=c.temp;peak=max(peak,c.temp);
            bytes[4*i]=cast(ubyte)round(c.ice*255);
            bytes[4*i+1]=cast(ubyte)round(clamp(1+c.temp/.64f,0.0f,1.0f)*255);
            bytes[4*i+2]=cast(ubyte)round(texture[i]*255);
            bytes[4*i+3]=255;
        }
        double err=(mean+.58f*N-latent*solid-sink)/N;
        assert(abs(err)<.0001 && peak<=.0001);
        csv.writefln("%d,%.7f,%.7f,%.7f,%.8f,%.4e",frame,solid/N,mean/N,peak,sink/N,err);
        if(!control)js.writefln("'%s',",Base64.encode(bytes));
    }
    if(!control)js.writeln("];");
}
