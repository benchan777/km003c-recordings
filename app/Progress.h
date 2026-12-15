#pragma once
#include <math.h>
#include <stdbool.h>

typedef struct {
    bool waiting;
    int idleSeconds;
    int estimateSeconds; // zero suppresses an unreliable or very short estimate
} KMUSBTiming;

// Use monotonic times. Do not age an estimate while the device is silent.
// The count and percentage always come from the helper, never the clock.
static KMUSBTiming kmUSBTiming(int done,int total,double started,double last,double now) {
    KMUSBTiming state={0};
    if(done<0 || done>=total)return state;
    double idle=fmax(0,now-last);
    state.idleSeconds=(int)idle;
    state.waiting=idle>=1.5;
    double span=last-started;
    if(!state.waiting && span>=2 && done>=0.03*total) {
        double eta=span*(total-done)/done;
        if(eta>=3)state.estimateSeconds=(int)ceil(eta);
    }
    return state;
}
