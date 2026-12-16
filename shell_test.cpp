#include <initializer_list>
#include "arc.hpp"
#include <cstdio>
#include <cassert>
int main(){
    arc::Params p;
    p.count=320;
    constexpr float t=.41f;
    for(float burst : {0.f,1.f,2.f}){
        p.burst=burst;
        int n=0, outer=0;
        arc::sample(t,p,[&](arc::Stroke s){
            if(s.layer!=3) return;
            ++n;
            float dx=s.x-p.u, dy=s.y-p.v-108*t*t;
            if(dx*dx+dy*dy>=160*160) ++outer;
        });
        assert(n==int(320*burst));
        std::printf("burst %.0f: %d sparks, %d outside 160 px\n",burst,n,outer);
    }
}
