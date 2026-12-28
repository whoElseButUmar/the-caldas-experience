#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <random>

namespace pets {
struct Point { double x = 0, y = 0; };
enum Clip { Idle, Turn, Walk, Run, Jump, Settle, Sleep, Yawn, Wave, Lick, Carry };
struct Strip {
    int id, count, width, height, anchorX, anchorY;
    struct Mouth { int x, y; } mouth[44];
};
#include "art/frames.h"

inline double smooth(double t) {
    t = std::clamp(t, 0., 1.);
    return t*t*(3-2*t);
}
inline double approach(double x, double target, double amount) {
    return x + std::clamp(target-x, -amount, amount);
}
struct Motion {
    int dir = 1;
    double x = 0, y = 0, vx = 0, goal = 0, level = 0;
    double clock = 0, phase = 0, remaining = 0, stand = 0, curl = 0;
    double flight = 0, from = 0, to = 0, height = 0, airTime = 0;
    Clip wish = Idle, clip = Idle;
    double progress = 0;
};

struct Pet : Motion {
    const int id;
    bool visible = true, follow = false;
    explicit Pet(int index) : id(index) {}
    double size() const { return id == 1 ? 0.923 : 1.; }
    const Strip& strip() const { return strips[id*11 + clip]; }
    int frame() const { return std::clamp(int(progress*strip().count),0,strip().count-1); }
    Point mouth() const {
        auto m = strip().mouth[frame()];
        return {x + dir*m.x*size()/1.5, y + m.y*size()/1.5};
    }
    void act(Clip next, double seconds) {
        wish = next;
        remaining = seconds;
        clock = 0;
        goal = x;
    }
    void travel(double dest, Clip gait = Walk) {
        act(gait, 0);
        goal = dest;
    }
    void leap(double landing) {
        from = y;
        to = landing;
        airTime = 0.61 + std::abs(landing-y)*0.00082;
        height = std::min(y,landing) > 230 ? 82 : 40;
        flight = airTime;
    }
    void show(Clip c, double u) { clip = c; progress = std::clamp(u,0.,1.); }
    void loop(Clip c, double u) { show(c,u-std::floor(u)); }

    void step(double dt) {
        clock += dt;
        if (flight > 0) {
            flight = std::max(0.,flight-dt);
            double u = 1-flight/airTime;
            y = from + (to-from)*u - 4*height*u*(1-u);
            if (flight==0) y=to;
            show(Jump,u);
            return;
        }
        bool walking = wish == Walk || wish == Run || wish == Carry;
        double dx = goal-x;
        int face = dx < 0 ? -1 : 1;
        bool turn = walking && std::abs(dx)>3 && face != dir;
        bool rise = walking || wish == Jump || level != y;
        curl = approach(curl, wish == Sleep && !rise && stand == 0 ? 1 : 0, dt/1.25);
        if (curl > 0) {
            if (curl == 1) loop(Sleep, clock/2.7);
            else show(Settle,curl);
            return;
        }
        stand = approach(stand, rise && !turn ? 1 : 0, dt/0.34);
        if (stand == 0 && turn) dir = face;
        if (stand > 0 && stand < 1) { show(Turn,stand); return; }
        if (turn) { vx = 0; show(Idle,0); return; }
        if (level != y || wish == Jump) {
            leap(level);
            if (wish == Jump) act(Idle,1.8);
            show(Jump,0);
            return;
        }
        if (walking) {
            bool slow = wish == Walk;
            double speed = id == 2 ? (slow ? 105 : 204) : (slow ? 94 : 314);
            double acc = slow ? 470 : 1060;
            double target = std::min(speed,std::sqrt(2*acc*std::abs(dx)));
            vx = approach(vx,target,dt*acc);
            double distance = std::min(std::abs(dx),vx*dt);
            x += face * distance;
            double stride = id == 2 ? 48 : slow ? 74.4 : 134.4;
            phase += distance/(stride*size());
            loop(wish,phase);
            if (std::abs(goal-x) < 0.1) { vx = 0; act(Idle,1.5); }
            return;
        }
        vx = 0;
        remaining -= dt;
        if (wish == Sleep) loop(Sleep,clock/2.7);
        else if (wish == Idle) loop(Idle,clock/2.15);
        else show(wish, clock/(clock + std::max(remaining,0.001)));
    }
};

struct World {
    std::array<Pet,4> p{Pet(0),Pet(1),Pet(2),Pet(3)};
    double width = 0, floor = 0, time = 0;
    std::mt19937 rng;
    bool mischief = true;
    double nextGame = 22, nextTouch = 0;
    int carrier = -1, partner = -1, passes = 0;
    Point arrow{}, source{}, swim{};
    double gameTime = 0, handoff = 0, fishTurn = 0, fishSpeed = 0;
    explicit World(unsigned seed) : rng(seed) {}
    double random(double a, double b) { return a+(b-a)*std::generate_canonical<double,32>(rng); }
    void stopGame() {
        for (int i : {carrier,partner}) if (i >= 0) p[i].act(Idle,1.7);
        carrier = partner = -1;
        nap = false;
        nextGame = time+random(48,105);
    }
    void reset(double w,double h) {
        stopGame();
        width = w;
        floor = h-14;
        fishTurn = fishSpeed = 0;
        for (int i=0; i<4; ++i) {
            auto& a = p[i];
            static_cast<Motion&>(a) = Motion{};
            a.x = w*std::array<double,4>{0.23,0.5,0.78,0.68}[i];
            a.dir = i == 0 ? 1 : -1;
            a.level = a.y = i == 3 ? floor*0.32 : floor;
            a.act(Idle,2.2+i*1.26);
        }
        swim = {w*0.29,floor*0.5};
        p[3].wish = Walk;
        nextGame = time+random(19,38);
    }
    void command(int i,Clip c) {
        stopGame();
        auto& a = p[i];
        if (i==3) {
            a.act(c, c == Jump ? 1.92 : c == Idle ? 10 : 3.4);
            swim = {width-a.x, random(76,floor-124)};
        } else if (c==Carry || c==Run || c==Walk) {
            a.level = floor;
            a.travel(a.x > width/2 ? 121 : width-121,c);
        } else {
            a.act(c,c==Sleep ? random(22,40) : c==Yawn ? 2.22 : c==Wave ? 1.55 : c==Lick ? (i==2 ? 1.6 : 0.78) : 2);
        }
    }
    void napTogether() {
        stopGame();
        double mid = std::clamp((p[0].x+p[1].x)/2,195.,width-195);
        for (int i=0;i<2;++i) {
            p[i].level = floor;
            p[i].travel(mid+(i ? 62 : -62));
        }
        nap = true;
    }
    bool nap = false;
    void steal(int who,Point pointer) {
        stopGame();
        nap = false;
        carrier = who;
        partner = who < 2 && p[1-who].visible ? 1-who : -1;
        source = arrow = pointer;
        gameTime = handoff = 0;
        passes = 0;
        for (int i : {carrier,partner}) if (i>=0) p[i].level = floor;
        chase();
    }
    void chase() {
        auto& a = p[carrier];
        double dest = carrier==0 && partner>=0 ? 125 : carrier==1 && partner>=0 ? width-125 :
                      a.x < width/2 ? width-125 : 125;
        a.travel(dest,carrier==2 ? Run : Carry);
        if (partner>=0) {
            p[partner].travel(dest+(partner==1 ? 147 : -147),Run);
            if (p[2].visible && carrier==1 && p[2].wish!=Sleep) p[2].travel(width-110,Run);
        }
    }
    void stepGame(double dt) {
        gameTime += dt;
        handoff += dt;
        auto& a = p[carrier];
        auto jaw = a.mouth();
        double u = smooth(handoff/(passes ? 0.39 : 0.57));
        arrow = {source.x+(jaw.x-source.x)*u,source.y+(jaw.y-source.y)*u-188*u*(1-u)};
        if (gameTime>11 || (handoff>1.25 && (a.wish == Idle || handoff>3.7))) {
            if (passes == 0 && partner >= 0 && gameTime<8) {
                source = arrow;
                handoff = 0;
                ++passes;
                std::swap(partner,carrier);
                chase();
            } else stopGame();
        }
    }
    void fish(double dt,Point mouse) {
        auto& a = p[3];
        a.clock += dt;
        a.remaining -= dt;
        if (a.remaining<=0) {
            double r = random(0,1);
            a.act(r<0.14 ? Jump : r<0.28 ? Idle : r<0.44 ? Run : Walk,random(1.8,5.8));
            swim = {random(85,width-85),random(76,floor-124)};
            if (r>0.84 && p[0].visible) swim = {p[0].x,floor-162};
        }
        if (a.follow) swim = {std::clamp(mouse.x,85.,width-85),std::clamp(mouse.y,76.,floor-100)};
        double dx = swim.x-a.x, dy = swim.y-a.y;
        double d = std::hypot(dx,dy);
        bool still = a.wish==Jump || (a.wish==Idle && !a.follow);
        bool reverse = dx*a.dir < -16 && !still;
        fishTurn = approach(fishTurn,reverse ? 1 : 0,dt*4.1);
        if (fishTurn==1) a.dir = -a.dir;
        double speed = still ? 0 : std::min(a.wish==Run ? 238. : 79.,d*1.9);
        fishSpeed += (speed*(1-fishTurn)-fishSpeed)*(1-std::exp(-dt*5));
        double dist = std::min(d,fishSpeed*dt);
        a.x += dist*dx/std::max(d,0.01);
        a.y += dist*dy/std::max(d,0.01);
        a.phase += dt*(0.45+0.009*fishSpeed);
        if (fishTurn>0) a.show(Turn,fishTurn);
        else if (a.wish==Jump) a.show(Jump,a.clock/(a.clock+a.remaining));
        else a.loop(fishSpeed>110 ? Run : fishSpeed>12 ? Walk : Idle,a.phase);
    }
    void step(double dt, Point mouse) {
        dt = std::clamp(dt,0.001,0.08);
        time += dt;
        if (p[3].visible) fish(dt,mouse);
        if (mischief && time>nextGame && carrier<0 && !nap) {
            nextGame = time + 24;
            int i = int(random(0,3));
            if (p[i].visible && p[i].wish!=Sleep && p[i].level==floor &&
                mouse.x>0 && mouse.x<width && mouse.y>0 && mouse.y<floor &&
                (i==2 || !p[1-i].visible || p[1-i].wish!=Sleep)) steal(i,mouse);
        }
        if (nap && p[0].wish==Idle && p[1].wish==Idle) {
            nap = false;
            p[0].act(Sleep,27);
            p[1].act(Sleep,30);
        }
        for (int i=0;i<3;++i) {
            auto& a = p[i];
            if (!a.visible) continue;
            bool busy = carrier==i || partner==i || (nap && i<2);
            bool walking = a.wish==Walk || a.wish==Run || a.wish==Carry;
            if (!busy && !a.flight && a.wish==Idle && a.level==floor &&
                std::hypot(mouse.x-a.x,mouse.y-a.y+76)<46 && time>nextTouch) {
                a.act(i==2 ? Wave : Lick, i==2 ? 1.7 : 0.78);
                nextTouch = time+3.8;
            }
            if (!busy && a.follow && (walking || a.wish==Idle) && a.level==floor) {
                double target = std::clamp(mouse.x,116.,width-116);
                if (std::abs(target-a.x)>29) {
                    a.wish = std::abs(target-a.x)>290 ? Run : Walk;
                    a.goal = target;
                } else if (walking) a.act(Idle,1);
            } else if (!busy && !walking && a.remaining<=0 && !a.flight) {
                double r = random(0,1);
                if (a.level!=floor) { a.level=floor; a.act(Idle,2); }
                else if (a.wish!=Idle) a.act(Idle,random(1.8,4));
                else if (r<0.43) a.travel(random(125,width-125),r<0.11 ? Run : Walk);
                else if (r<0.51) a.act(Yawn,2.22);
                else if (r<0.64) a.act(i==2 ? Wave : Lick,i==2 ? 1.7 : 0.78);
                else if (r<0.71) a.act(Sleep,random(12,30));
                else if (r<0.8) a.act(Jump,1);
                else if (i==2 && r<0.9) a.travel(a.x>width/2 ? 124 : width-124,Carry);
                else a.act(Idle,random(2,6));
            }
            // Reserve landing space before taking the next step.
            double dest = a.goal;
            bool wait = false;
            if (a.wish==Walk || a.wish==Run || a.wish==Carry) {
                for (int j=0;j<3;++j) {
                    auto& other = p[j];
                    if (i==j || !other.visible || std::abs(other.y-a.y)>95) continue;
                    double gap = i==2 || j==2 ? 132 : nap ? 124 : 147;
                    if ((other.x-a.x)*(dest-a.x)>0 && (other.goal-other.x)*(dest-a.x)>0)
                        wait = true;
                    if (other.x>a.x) a.goal = std::min(a.goal,std::max(a.x,other.x-gap));
                    else a.goal = std::max(a.goal,std::min(a.x,other.x+gap));
                }
                if (std::abs(a.x-a.goal)<0.1 && !wait) a.act(Idle,1.4);
                if (wait && std::abs(a.x-a.goal)<0.1 && std::abs(dest-a.x)>0.1) {
                    a.goal = dest;
                    a.vx = 0;
                    continue;
                }
            }
            auto wish = a.wish;
            bool blocked = wait && a.goal!=dest;
            a.step(dt);
            if (blocked) { a.goal=dest; a.wish=wish; }
        }
        if (carrier>=0) stepGame(dt);
    }
};
} // namespace pets
