#include "Progress.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    KMUSBTiming s=kmUSBTiming(996,1126,0,8,8);
    assert(!s.waiting && !s.estimateSeconds);
    s=kmUSBTiming(996,1126,0,8,9.5);
    assert(s.waiting && s.idleSeconds==1 && !s.estimateSeconds);
    s=kmUSBTiming(996,1126,0,8,14.8);
    assert(s.waiting && s.idleSeconds==6 && !s.estimateSeconds);
    s=kmUSBTiming(1028,1126,0,15,15.2);
    assert(!s.waiting && !s.estimateSeconds);
    s=kmUSBTiming(1126,1126,0,16,20);
    assert(!s.waiting && !s.estimateSeconds);
    s=kmUSBTiming(400,1126,0,4,4.2);
    assert(!s.waiting && s.estimateSeconds==8);
    s=kmUSBTiming(400,1126,0,4,6);
    assert(s.waiting && !s.estimateSeconds);
    s=kmUSBTiming(0,1126,30,30,30.1);
    assert(!s.waiting && !s.estimateSeconds);
    s=kmUSBTiming(0,1126,30,30,32);
    assert(s.waiting && s.idleSeconds==2 && !s.estimateSeconds);
    puts("USB progress timing passed for 996/1126, pauses, resume, ETA, restart and completion.");
}
