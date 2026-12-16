#include "arc.hpp"
static arc::Stroke buffer[4608];
extern "C" arc::Stroke* data(){return buffer;}
extern "C" int frame(float t,float x,float y,float u,float v,float power,float jitter,float count,unsigned seed,float burst){
    int n=0;
    arc::sample(t,{x,y,u,v,power,jitter,count,seed,burst},[&](arc::Stroke s){
        if(n<4608) buffer[n++]=s;
    });
    return n;
}
