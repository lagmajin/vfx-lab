// Reconstruct odd 30 Hz states from even states, with the odd state held out.
#include "plume.hpp"
#include <cstdio>
#include <cmath>
#include <cassert>
#include <algorithm>
#include <cstring>
using namespace arc;
using namespace arc::pyro;

struct Metric {
    double heat=0, smoke=0, glow=0;
    static double radiance(Field v){
        double tau=v.density;
        double h=v.heat;
        return h*h*h*h*(tau>0?-std::expm1(-tau)/tau:1);
    }
    void update(Field ref,Field estimate){
        double a=ref.heat-estimate.heat;
        double b=ref.density-estimate.density;
        double c=radiance(ref)-radiance(estimate);
        heat+=a*a;smoke+=b*b;glow+=c*c;
    }
    void report(int count)const{
        std::printf(" %.6f %.6f %.6f\n",std::sqrt(heat/count),std::sqrt(smoke/count),std::sqrt(glow/count));
    }
};
static Plume simulation;
static Field beginGrid[Plume::N];
static Point displacement[Plume::N];
void trial(Settings s,unsigned seed){
    auto& sim=simulation;
    sim.reset({428,557},{749,557},seed,s);
    for(int t=0;t<24;t++)sim.step();
    Metric hold,linear,warped,hybrid,split;
    for(int step=0;step<90;step++){
        std::memcpy(beginGrid,sim.grid[0],sizeof(beginGrid));
        sim.step();
        std::memcpy(displacement,sim.offsets,sizeof(displacement));
        sim.step();
        for(int j=0;j<Plume::H;++j)for(int i=0;i<Plume::W;++i){
            int k=j*Plume::W+i;
            Field truth=sim.grid[1][k];
            Point d=displacement[k]; // from the left endpoint only
            Field mix=(beginGrid[k]+sim.grid[0][k])*.5f;
            Field forecast=Plume::at(beginGrid,i+d.x,j+d.y);
            Field reverse=Plume::at(sim.grid[0],i-d.x,j-d.y);
            Field mid=(forecast+reverse)*.5f;
            hold.update(truth,beginGrid[k]);
            linear.update(truth,mix);
            warped.update(truth,mid);
            hybrid.update(truth,mix*.5f+mid*.5f);
            split.update(truth,Plume::blend(beginGrid,sim.grid[0],d*2,i,j,.5f));
        }
    }
    std::printf("seed %u wind %.0f\n",seed,s.wind);
    for(auto m:{hold,linear,warped,hybrid,split})m.report(Plume::N*90);
}
static Plume::Cache checkpoints;
static Field samples[181][Plume::N];
static void fractional(){
    auto& s=simulation;
    s.cache=&checkpoints;
    Settings cfg{1.5f,1,18,270,165,2.4f,.65f};
    cfg.smooth=1;
    auto fetch=[&](float t){return s.sampleTime(t,{428,557},{749,557},42,cfg);};
    for(int k=0;k<=180;k++){
        const Field* f=fetch(k/60.f);
        std::memcpy(samples[k],f,sizeof(samples[k]));
        if(k>0)assert(std::memcmp(samples[k-1],samples[k],sizeof(samples[k]))!=0);
    }
    for(int k=0;k<=180;k++){
        int idx=k*47%181;
        auto f=fetch(idx/60.f);
        assert(!std::memcmp(samples[idx],f,sizeof(samples[idx])));
    }
    // Restore only the endpoint at 1s before requesting the preceding half frame.
    fetch(2);fetch(1);
    assert(!std::memcmp(samples[59],fetch(59/60.f),sizeof(samples[59])));
    fetch(6);
    assert(s.frame==204);
    cfg.smooth=0;
    assert(!std::memcmp(samples[0],fetch(1/60.f),sizeof(samples[0])));
}
int main(){
    fractional();
    for(unsigned seed:{42,87,234}){
        trial({1.5,1,18,270,165,2.4,.65f},seed);
        trial({1.8,.7,170,240,190,2.9,.55f},seed);
    }
}
