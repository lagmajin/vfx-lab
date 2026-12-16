#include "plume.hpp"
#include <chrono>
#include <cassert>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <initializer_list>
using namespace arc;
using namespace arc::pyro;
using Project=Projection<Plume::W,Plume::H>;
static Plume plume;
static Point original[Plume::N],work[Plume::N];
static float jacobi[2][Plume::N];
int main(){
    static constexpr int W=Plume::W,H=Plume::H;
    Settings s{1.5f,1,18,270,165,2.4f,.65f};
    plume.seek(1.2f,{428,557},{749,557},42,s);
    std::memcpy(original,plume.offsets,sizeof(original));
    auto& solver=plume.projection;
    for(float omega:{0.f,1.f,1.35f,1.65f,1.9f,-1.35f,-1.65f,-1.9f})for(int iter:{1,4,8,16,24,32,64}){
        std::memcpy(work,original,sizeof(work));
        const float* p=omega==0?solver.solve(work,iter):solver.relax(work,iter,std::abs(omega));
        if(omega<0)p=solver.smooth(p);
        if(omega==0){
            std::memset(jacobi,0,sizeof(jacobi));
            for(int pass=0;pass<iter;pass++){
                for(int y=0;y<H;y++)for(int x=0;x<W;x++){
                    int k=y*W+x;
                    jacobi[1-(pass&1)][k]=.25f*(Project::neighbors(jacobi[pass&1],x,y)-solver.rhs[k]);
                }
            }
        }
        Project::subtractGradient(work,p);
        double raw=0,face=0,center=0;
        for(int j=0;j<H;j++)for(int i=0;i<W;i++){
            int n=j*W+i;
            if(omega==0)assert(p[n]==jacobi[iter&1][n]);
            auto sq=[](double x){return x*x;};
            raw+=sq(solver.rhs[n]);
            face+=sq(solver.rhs[n]-(Project::neighbors(p,i,j)-4*p[n]));
            center+=sq(Project::divergence(work,i,j));
        }
        printf("%s %.2f %d %.7f %.7f %.7f\n",omega<0?"filtered":omega>0?"SOR":"Jacobi",std::abs(omega),iter,std::sqrt(raw/Project::N),
                     std::sqrt(face/raw),std::sqrt(center/raw));
        if(omega==0||(omega==-1.65f&&iter>=4))assert(face<raw && center<raw);
    }
    for(auto& d:work)d={1,-2};
    solver.apply(work,16);
    for(auto d:work)assert(d.x==1 && d.y==-2);
    for(float wind:{-300.f,18.f,300.f}){
        s.wind=wind;
        s.pressure=16;
        double worst=0;
        for(int frame=0;frame<=90;frame++){
            plume.seek(frame/30.f,{428,557},{749,557},42,s);
            double before=0,after=0;
            for(int j=0;j<H;j++)for(int i=0;i<W;i++){
                double a=solver.rhs[j*W+i],b=Project::divergence(plume.offsets,i,j);
                before+=a*a;
                after+=b*b;
            }
            assert(after<before);
            if(after/before>worst)worst=after/before;
        }
        printf("wind %.0f max center ratio %.6f\n",wind,std::sqrt(worst));
    }
    s.wind=18;
    for(int trial=0;trial<3;trial++)for(float iterations:{0.f,4.f,16.f,32.f}){
        s.pressure=iterations;
        auto start=std::chrono::steady_clock::now();
        plume.seek(6,{428,557},{749,557},42,s);
        auto elapsed=std::chrono::steady_clock::now()-start;
        printf("%.0f sweeps, %.3f ms/step, heat %.6f\n",iterations,
            std::chrono::duration<double,std::milli>(elapsed).count()/204,
            plume.grid[0][110*W+120].heat);
    }
}
