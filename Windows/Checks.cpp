#include "World.h"
#include <cassert>
#include <cstdio>
using namespace pets;
int main() {
    World w(34);
    Point pointer{460,318};
    auto advance = [&](int frames) {
        for (int j=0;j<frames;++j) {
            w.step(1./32,pointer);
            for (const auto& a : w.p) {
                assert(&a==&w.p.at(a.id));
                assert(a.x>=0 && a.x<w.width && a.y>=0 && a.y<=w.floor);
                assert(a.frame()>=0 && a.frame()<a.strip().count);
                assert(a.strip().id==100+16*a.id+a.clip);
            }
            if (w.carrier>=0) assert(w.p[w.carrier].visible);
        }
    };
    w.reset(1380,824);
    w.mischief=false;
    w.steal(0,pointer);
    advance(16);
    assert(w.carrier==0);
    advance(52);
    assert(w.carrier==1);
    advance(240);
    assert(w.carrier<0);
    w.napTogether();
    advance(300);
    assert(w.p[0].clip==Sleep && w.p[1].clip==Sleep);
    assert(std::abs(w.p[1].x-w.p[0].x-124)<1);
    w.reset(1380,824);
    w.p[0].level=300;
    w.p[0].act(Sleep,5);
    advance(110);
    assert(w.p[0].y==300 && w.p[0].clip==Sleep);
    w.p[0].level=w.floor;
    w.p[0].act(Idle,2);
    advance(110);
    assert(w.p[0].y==w.floor);
    w.mischief=true;
    for (int i=0;i<80;++i) {
        w.reset(620+i*33,385+i*14);
        w.p[0].follow=i%3==0;
        w.p[3].follow=i%4==0;
        advance(3200);
        for (int k=0;k<3;++k) {
            w.steal(k,pointer);
            advance(400);
            assert(w.carrier<0);
        }
    }
    std::puts("Motion, perches, naps and pointer relays passed.");
}
