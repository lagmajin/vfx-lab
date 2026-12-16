#include "arc.hpp"
static arc::Stroke buffer[6480];
extern "C" arc::Stroke* data(){return buffer;}
extern "C" int frame(float t,float x,float y,float u,float v,float power,float jitter,float count,unsigned seed,float burst,float sweep,float bend,float ribbon,float spread,float gravity,float speed,float weave,float swirl,float core,float trail,float curl,float cell,float stream){
    int n=0;
    arc::sample(t,{x,y,u,v,power,jitter,count,seed,burst,sweep,bend,ribbon,spread,gravity,speed,weave,swirl,core,trail,curl,cell,stream},[&](arc::Stroke s){
        if(n<6480) buffer[n++]=s;
    });
    return n;
}

#include "hdr.hpp"
static arc::hdr::Surface surface;
extern "C" void resetLight(){surface.clear();}
extern "C" void accumulate(int n,float hue,float shift,float gain,float glow){
    for(int i=0;i<n && i<6480;i++)surface.add(buffer[i],{hue,shift,gain,glow});
}
extern "C" unsigned char* resolve(float exposure){
    surface.resolve(exposure);
    return surface.pixels;
}

#include "plume.hpp"
static arc::pyro::Plume plume;
static arc::pyro::Plume::Cache checkpoints;
extern "C" void gas(float t,float x,float y,float u,float v,unsigned key,
                    float flame,float smoke,float wind,float lift,float noise,float cooling,float detail,float start,float stop,float width,float grain,float hue,float shade,float smooth,float pressure){
    plume.cache=&checkpoints;
    plume.composite(surface,t,{x,y},{u,v},key,{flame,smoke,wind,lift,noise,cooling,detail,start,stop,width,grain,hue,shade,smooth,pressure});
}

extern "C" float envelope(float t,float begin,float end,float attack,float release){
    return arc::hdr::Timing{begin,end,attack,release}.weight(t);
}
