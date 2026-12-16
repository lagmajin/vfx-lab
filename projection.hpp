#pragma once
#include "arc.hpp"
namespace arc::pyro {
// Project cell-centered displacements via face fluxes on a uniform 2D grid.
// The exterior pressure is zero. Boundary faces keep the input normal
// component before projection, allowing both in- and outflow.
template<int W,int H>
struct Projection {
    static constexpr int N=W*H;
    float rhs[N],p[2][N];

    static float divergence(const Point* d,int i,int j){
        int k=j*W+i;
        float r=d[k+(i+1<W)].x,l=d[k-(i>0)].x;
        float b=d[k+(j+1<H)*W].y,t=d[k-(j>0)*W].y;
        return .5f*((r-l)+(b-t));
    }
    static float neighbors(const float* a,int i,int j){
        int k=j*W+i;
        return ((i?a[k-1]:0)+(i+1<W?a[k+1]:0))+
               ((j?a[k-W]:0)+(j+1<H?a[k+W]:0));
    }
    const float* solve(const Point* d,int iterations){
        for(int j=0;j<H;j++)for(int i=0;i<W;i++){
            int k=j*W+i;
            rhs[k]=divergence(d,i,j);
            // First Jacobi sweep from zero pressure.
            p[0][k]=-.25f*rhs[k];
        }
        for(int pass=1;pass<iterations;pass++){
            auto src=p[(pass-1)&1],dst=p[pass&1];
            for(int j=0;j<H;j++){
                for(int i=0;i<W;i++){
                    int k=j*W+i;
                    dst[k]=.25f*(neighbors(src,i,j)-rhs[k]);
                }
            }
        }
        return p[(iterations-1)&1];
    }
    const float* relax(const Point* d,int iterations,float omega){
        for(int j=0;j<H;j++)for(int i=0;i<W;i++){
            int k=j*W+i;
            rhs[k]=divergence(d,i,j);
            p[0][k]=0;
        }
        float* a=p[0];
        for(int pass=0;pass<iterations;pass++){
            for(int color=0;color<2;color++){
                for(int j=0;j<H;j++){
                    for(int i=(j+color)&1;i<W;i+=2){
                        int k=j*W+i;
                        float target=.25f*(neighbors(a,i,j)-rhs[k]);
                        a[k]+=omega*(target-a[k]);
                    }
                }
            }
        }
        return a;
    }
    // One damped Jacobi pass removes the alternating residual of red/black updates.
    const float* smooth(const float* a){
        for(int j=0;j<H;j++)for(int i=0;i<W;i++){
            int k=j*W+i;
            p[1][k]=.5f*a[k]+.125f*(neighbors(a,i,j)-rhs[k]);
        }
        return p[1];
    }
    static void subtractGradient(Point* d,const float* a){
        // Reconstruct center velocity from the *original* cell velocity
        // plus the mean of the two face corrections. No velocity smoothing.
        for(int j=0;j<H;j++)for(int i=0;i<W;i++){
            int k=j*W+i;
            float r=i+1<W?a[k+1]:0,l=i?a[k-1]:0;
            float b=j+1<H?a[k+W]:0,t=j?a[k-W]:0;
            d[k].x-=(r-l)*.5f;
            d[k].y-=(b-t)*.5f;
        }
    }
    void apply(Point* d,int iterations){
        if(iterations>0)subtractGradient(d,smooth(relax(d,iterations,1.65f)));
    }
};
}
