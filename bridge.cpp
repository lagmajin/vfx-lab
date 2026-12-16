#include "arc.hpp"
static arc::Stroke buffer[6480];
extern "C" arc::Stroke* data(){return buffer;}
extern "C" int frame(float t,float x,float y,float u,float v,float power,float jitter,float count,unsigned seed,float burst,float sweep,float bend,float ribbon,float spread,float gravity,float speed,float weave,float swirl,float core,float trail){
    int n=0;
    arc::sample(t,{x,y,u,v,power,jitter,count,seed,burst,sweep,bend,ribbon,spread,gravity,speed,weave,swirl,core,trail},[&](arc::Stroke s){
        if(n<6480) buffer[n++]=s;
    });
    return n;
}
