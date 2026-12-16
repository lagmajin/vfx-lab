#pragma once
#include "plume.hpp"

namespace arc {
struct Layer {
    Params model;
    hdr::Style style;
    hdr::Timing timing;
};
struct Scene {
    Layer rear,front;
    pyro::Settings gas;
    bool dual;
    float exposure;
};

// One instance per independent timeline. Allocate on the heap or statically.
// Use settings from the editor, time in seconds. No allocations per frame.
class Player {
    hdr::Surface surface;
    pyro::Plume plume;

    bool prepare(const Scene& scene,float seconds){
        if(!(seconds>=0 && seconds<=6))return false;
        surface.clear();
        auto add=[&](Layer layer){
            layer.style.gain*=layer.timing.weight(seconds);
            if(layer.style.gain>0)
                sample(seconds-layer.timing.start,layer.model,[&](Stroke s){surface.add(s,layer.style);});
        };
        add(scene.rear);
        const auto& p=scene.rear.model;
        plume.composite(surface,seconds,{p.x,p.y},{p.u,p.v},p.seed,scene.gas);
        if(scene.dual)add(scene.front);
        return true;
    }
public:
    static constexpr int width=hdr::Surface::W,height=hdr::Surface::H;
    Player()=default;
    Player(const Player&)=delete;
    Player& operator=(const Player&)=delete;

    // Straight RGBA8, top row first. Valid until the next render on this player.
    const unsigned char* rgba(const Scene& scene,float seconds){
        if(!prepare(scene,seconds))return nullptr;
        surface.resolve(scene.exposure);
        return surface.pixels;
    }
    // Write in scanline order, before exposure and tone mapping.
    // Composite in linear space as light + background * transmission.
    template<class Write>
    bool linear(const Scene& scene,float seconds,Write write){
        if(!prepare(scene,seconds))return false;
        surface.linear([&](int i,hdr::RGB light,float opacity){
            write(i%width,i/width,light,1-opacity);
        });
        return true;
    }
};
}
