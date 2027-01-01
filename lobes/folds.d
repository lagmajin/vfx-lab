import std.stdio, std.math, std.algorithm, std.base64;
enum N=48;
struct V {
    double x=0,y=0,z=0;
    V opBinary(string op)(V b) const if(op=="+") {return V(x+b.x,y+b.y,z+b.z);}
    V opBinary(string op)(double k) const if(op=="*") {return V(x*k,y*k,z*k);}
}
int at(int x,int y,int z){return ((z+N)%N*N+(y+N)%N)*N+(x+N)%N;}
V sample(V[] a,double x,double y,double z){
    int i=cast(int)floor(x),j=cast(int)floor(y),k=cast(int)floor(z);
    x-=i;y-=j;z-=k;
    V v;
    foreach(c;0..8){
        int u=c&1,w=c>>1&1,h=c>>2;
        v=v+a[at(i+u,j+w,k+h)]*((u?x:1-x)*(w?y:1-y)*(h?z:1-z));
    }
    return v;
}
void main(){
    auto a=new V[N^^3],b=a.dup;
    auto data=new ubyte[3*a.length];
    auto file=File("folds.js","w");
    file.writeln("const folds=[");
    // Transverse periodic modes. Advect a damped displacement in tile cells.
    foreach(step;0..144){
        double t=step*.044;
        double[N] s,c,h;
        foreach(i;0..N){
            double p=2*PI*i/N;
            s[i]=sin(3*p+t)+.45*sin(7*p-1.6*t);
            c[i]=cos(2*p-.8*t)+.55*cos(5*p+t);
            h[i]=sin(4*p-1.2*t)+.33*cos(9*p+t);
        }
        foreach(z;0..N)foreach(y;0..N)foreach(x;0..N){
            auto v=V(s[y]+c[z],h[z]-s[x],c[x]-h[y])*.32;
            auto j=at(x,y,z);
            b[j]=sample(a,x-v.x,y-v.y,z-v.z)*.90+v;
        }
        swap(a,b);
        if(step<24)continue;
        foreach(j,d;a)static foreach(k;0..3)
            data[3*j+k]=cast(ubyte)clamp(round(128+24*d.tupleof[k]),0.0,255.0);
        assert(data.minElement<100 && data.maxElement>156);
        file.writefln("'%s',",Base64.encode(data));
    }
    file.writeln("];");
}
