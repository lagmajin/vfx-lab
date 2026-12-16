#include "plume.hpp"
#include <cstdio>
#include <cstring>
#include <cassert>
#include <algorithm>
using namespace arc;
using namespace arc::pyro;
static Plume::Cache cache;
static Plume replay,fast;
static Field ref[181][Plume::N];

void check(Settings settings,Point a,Point b,unsigned seed){
    for(int k=0;k<=180;++k){
        replay.seek(k/30.f,a,b,seed,settings);
        assert(replay.frame==24+k);
        auto& src=replay.grid[replay.frame&1];
        for(auto cell:src)assert(cell.heat>=0 && cell.heat<=1.6f && cell.density>=0 && cell.density<=2);
        std::memcpy(ref[k],src,sizeof(src));
    }
    fast.cache=&cache;
    fast.seek(6,a,b,seed,settings);
    assert(fast.saved==19);
    unsigned count=fast.steps;
    for(int k=180;k>=0;--k){
        fast.seek(k/30.f,a,b,seed,settings);
        assert(!std::memcmp(ref[k],fast.grid[fast.frame&1],sizeof(ref[k])));
    }
    assert(fast.steps-count==810);
    assert(sizeof(cache)==4924800);
    for(int k=0;k<=180;k++){
        int index=k*47%181;
        fast.seek(index/30.f,a,b,seed,settings);
        assert(!std::memcmp(ref[index],fast.grid[fast.frame&1],sizeof(ref[index])));
    }
    count=fast.steps;
    settings.grain=1.1f;settings.shade=.9f;
    settings.hue=227;settings.flame=.6f;settings.smoke=.1f;
    fast.seek((180*47%181)/30.f,a,b,seed,settings);
    assert(fast.steps==count);
}
int main(int argc,char**){
    Point a{428,557},b{749,557};
    Settings s{1.5,1,18,270,165,2.4};
    for(float amount:{0.f,.65f,1.f}){
        s.detail=amount;
        check(s,a,b,42);
        double variation=0,total=0;
        for(int k=0;k<=180;k++){
            for(int j=1;j<Plume::H;j++)for(int i=1;i<Plume::W;i++){
                int n=j*Plume::W+i;
                auto f=ref[k];
                variation+=std::hypot(f[n].heat-f[n-1].heat,f[n].heat-f[n-Plume::W].heat);
                total+=f[n].heat;
            }
        }
        std::printf("detail %.2f: mean heat sum %.3f, mean variation %.3f\n",amount,total/181,variation/181);
    }
    s.start=.4f;s.stop=.7f;
    check(s,a,b,42);
    for(auto v:ref[12])assert(v.heat==0 && v.density==0);
    assert(ref[13][110*Plume::W+120].heat>0);
    if(argc>1){
        s.pressure=16;check(s,a,b,42);s.pressure=0;
        for(unsigned n=0;n<12;++n){
            s.wind=n%2?300:-300;s.noise=n%3?300:0;
            s.lift=n%4?400:50;s.width=n%2?5:85;
            s.cooling=n%3?.5f:6.f;s.start=-.8f;s.stop=6;
            check(s,{float(n*90),float(n*50)},{1199,674},n*737u);
        }
    }
}
