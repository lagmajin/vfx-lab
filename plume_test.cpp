#include "plume.hpp"
#include <cassert>
#include <cstdio>
#include <algorithm>
#include <cstring>
using namespace arc;
using namespace arc::pyro;
static Plume sim;
static Field saved[Plume::N];
static hdr::Surface surface;
int main(){
    double worst=0;
    float previous=1;
    for(int i=0;i<=8000;i++){
        float tau=i/1000.f;
        float v=transmission(tau);
        worst=std::max(worst,std::abs(v-std::exp(-double(tau))));
        assert(v>=0&&v<=previous);
        previous=v;
    }
    std::printf("max absolute transmission error %.9g\n",worst);
    assert(worst<.00002);
    Settings s{1.5,1,18,270,165,2.4};
    Point a{428,557},b{749,557};
    auto seek=[&](float t){sim.seek(t,a,b,42,s);return sim.grid[sim.frame&1];};
    auto f=seek(1.2f);
    std::memcpy(saved,f,sizeof(saved));
    for(int j:{110,90,70,50}){
        float mean=0,peak=0;int hot=0;
        for(int i=86;i<150;i++){
            float h=f[j*240+i].heat;
            mean+=h;peak=std::max(peak,h);hot+=h>.6f;
        }
        std::printf("y=%d mean %.4f peak %.4f hot %d\n",j*5+2,mean/64,peak,hot);
    }
    seek(1.8f);
    seek(.2f);
    assert(std::memcmp(saved,seek(1.2f),sizeof(saved))==0);
    s.wind=-120;
    assert(std::memcmp(saved,seek(1.2f),sizeof(saved))!=0);
    s.wind=18;
    s.flame=0;
    surface.clear();
    surface.raw[552*1200+602]={4,4,4};
    sim.composite(surface,1.2f,a,b,42,s);
    float opacity=surface.opacity[552*1200+602];
    assert(opacity>0&&opacity<=1&&surface.raw[552*1200+602].r<4);
    surface.clear();
    sim.composite(surface,1.2f,a,b,42,{});
    assert(surface.opacity[552*1200+602]==0&&surface.raw[552*1200+602].r==0);
}
