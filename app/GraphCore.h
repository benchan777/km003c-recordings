// The plot and the readout use the same sample index. Keep the original
// strings, including decimal precision, separately from rendering values.
#pragma once
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <stdio.h>
#include <errno.h>

enum { KM_MAX_ROWS=65535, KM_MAX_BYTES=16*1024*1024 };
typedef struct {
    char *raw[6];
    double value[6];
    int64_t ms;
} KMRow;
typedef struct {
    char *text;
    KMRow *rows;
    int count,selected;
    int rawMeter,resetCount,*resets;
    unsigned char *uncertain;
    double start,span,minSpan,gapLimit;
} KMGraph;

static void kmFree(KMGraph *g) {
    free(g->text); free(g->rows); free(g->resets); free(g->uncertain); *g=(KMGraph){0};
}
static double kmFull(const KMGraph *g) {
    return fmax(1,g->rows[g->count-1].ms-g->rows[0].ms);
}
// Round only display values. A stable width keeps the labels consistent
// during pans, even if the plot edges land between samples.
typedef struct { int64_t start,end,width; } KMVisibleTimes;
static inline int64_t kmSeconds(int64_t ms) {return (ms+500)/1000;}
static inline KMVisibleTimes kmVisibleTimes(const KMGraph *g) {
    int64_t first=kmSeconds(g->rows[0].ms),last=kmSeconds(g->rows[g->count-1].ms);
    if(g->count==1 || g->span>=kmFull(g))return (KMVisibleTimes){first,last,last-first};
    int64_t width=llround(g->span/1000);
    if(width>last-first)width=last-first;
    int64_t start=llround(g->start/1000);
    if(start<first)start=first;
    if(g->start+g->span>=g->rows[g->count-1].ms || start>last-width)start=last-width;
    return (KMVisibleTimes){start,start+width,width};
}
static inline int64_t kmTickSeconds(KMVisibleTimes times,int index,int steps) {
    return steps ? times.start+(times.width*index+steps/2)/steps : times.start;
}
static inline void kmFormatDuration(long long s,char out[48]) {
    if(s>=3600)snprintf(out,48,"%lldh %lldm %llds",s/3600,s/60%60,s%60);
    else if(s>=60)snprintf(out,48,"%lldm %llds",s/60,s%60);
    else snprintf(out,48,"%llds",s);
}
static void kmReset(KMGraph *g) {
    g->start=g->rows[0].ms; g->span=kmFull(g);
}
// Format the original signed integers as positive graph readings. No CSV
// serialization, decimal rounding of V/A, or substitution of summary totals.
static inline int kmBeginRaw(KMGraph *g,int count,int ms) {
    if(count<1 || count>KM_MAX_ROWS || ms<1 || ms>255000)return 0;
    g->rows=calloc(count,sizeof(KMRow));
    g->text=calloc(count,6*40);
    if(!g->rows || !g->text){kmFree(g);return 0;}
    g->count=count;g->minSpan=count>1?ms:1;g->rawMeter=1;
    for(int i=0;i<count;i++)g->rows[i].ms=(int64_t)i*ms;
    kmReset(g);
    return 1;
}
static inline void kmRawRow(KMGraph *g,int i,int32_t uv,int32_t ua,int32_t uah,int32_t uwh) {
    KMRow *r=&g->rows[i];
    long long v=llabs(uv),a=llabs(ua);
    const long long units[]={v,a,v*a,a?(v*1000000+a/2)/a:0,llabs(uwh),llabs(uah)};
    for(int k=0;k<6;k++){
        char *s=r->raw[k]=g->text+(6*i+k)*40;
        long long scale=k==2?1000000000000LL:1000000LL;
        r->value[k]=(double)units[k]/scale;
        snprintf(s,40,"%lld.%0*lld",units[k]/scale,k==2?12:6,units[k]%scale);
        if(k==2 || k==3){
            char *end=s+strlen(s);
            while(end[-1]=='0')end--;
            if(end[-1]=='.')end--;
            *end=0;
        }
    }
    if(r->value[2]>g->rows[g->selected].value[2])g->selected=i;
}
static char *kmStrip(char *v) {
    v+=strspn(v," \t\r");
    size_t len=strlen(v);
    while(len && strchr(" \t\r",v[len-1])) v[--len]=0;
    if(len>=2 && v[0]=='"' && v[len-1]=='"') {v[len-1]=0;v++;}
    return v;
}
static int kmCompareInterval(const void *a,const void *b) {
    int64_t x=*(const int64_t *)a,y=*(const int64_t *)b;
    return (x>y)-(x<y);
}
// A lower median ignores occasional USB pauses and short timing jitter.
static double kmGapLimit(const KMGraph *g) {
    if(g->count<3)return 0;
    int n=g->count-1;
    int64_t *dt=malloc(n*sizeof(*dt));
    if(!dt)return 0;
    for(int i=0;i<n;i++)dt[i]=g->rows[i+1].ms-g->rows[i].ms;
    qsort(dt,n,sizeof(*dt),kmCompareInterval);
    double limit=dt[(n-1)/2]*1.5;
    free(dt);
    return limit;
}
static int kmGap(const KMGraph *g,int i) {
    return i>0 && g->gapLimit>0 && g->rows[i].ms-g->rows[i-1].ms>g->gapLimit;
}
static int kmRead(KMGraph *g,const void *bytes,size_t length,int *badLine) {
    *badLine=0;
    if(!length || length>KM_MAX_BYTES || memchr(bytes,0,length))return 0;
    g->text=malloc(length+1);
    if(!g->text)return 0;
    memcpy(g->text,bytes,length);g->text[length]=0;
    char *p=g->text;
    if(length>=3 && !memcmp(p,"\xef\xbb\xbf",3))p+=3;
    static const char *titles[]={"Voltage(V)","Current(A)","Power(W)","Resistance(R)","Energy(Wh)","Capacity(Ah)","Time(ms)"};
    int capacity=0,header=0;
    while(p && *p) {
        (*badLine)++;
        char *line=p;
        p=strchr(p,'\n');
        if(p)*p++=0;
        if(strlen(line)>512)goto invalid;
        if(!line[strspn(line," \r\t")])continue;
        char *v[7];
        for(int i=0;i<7;i++){
            char *comma=strchr(line,',');
            if((i<6 && !comma)||(i==6 && comma))goto invalid;
            if(comma)*comma=0;
            v[i]=kmStrip(line);
            if(!*v[i] || strlen(v[i])>32)goto invalid;
            if(!header && strcasecmp(v[i],titles[i]))goto invalid;
            if(comma)line=comma+1;
        }
        if(!header){header=1;continue;}
        if(g->count==KM_MAX_ROWS)goto invalid;
        if(g->count==capacity){
            capacity=capacity?capacity*2:256;
            KMRow *grown=realloc(g->rows,sizeof(KMRow)*capacity);
            if(!grown)goto invalid;
            g->rows=grown;
        }
        KMRow *r=&g->rows[g->count];
        char *end;
        for(int i=0;i<6;i++){
            if(v[i][strspn(v[i],"+-0123456789.eE")])goto invalid;
            errno=0;
            r->value[i]=strtod(v[i],&end);
            if(*end || errno || !isfinite(r->value[i]) || fabs(r->value[i])>1e20)goto invalid;
            // Normalize after parsing: keep fractional zeros and exponent signs intact.
            r->value[i]=fabs(r->value[i]);
            r->raw[i]=v[i]+(v[i][0]=='-');
        }
        if(v[6][strspn(v[6],"0123456789")])goto invalid;
        errno=0;r->ms=strtoll(v[6],&end,10);
        if(*end || errno || r->ms>9007199254740991LL)goto invalid;
        if(g->count) {
            int64_t gap=r->ms-g->rows[g->count-1].ms;
            if(gap<=0)goto invalid;
            if(g->count==1 || gap<g->minSpan)g->minSpan=gap;
            if(r->value[2]>g->rows[g->selected].value[2])g->selected=g->count;
        }
        g->count++;
    }
    if(!g->count)goto invalid;
    if(g->count==1)g->minSpan=1;
    g->gapLimit=kmGapLimit(g);
    kmReset(g);*badLine=0;return 1;
invalid:
    kmFree(g);return 0;
}
static double kmClamp(double x,double lo,double hi) {return fmax(lo,fmin(x,hi));}
static int kmNearest(const KMGraph *g,double ms){
    int a=0,b=g->count-1;
    while(a<b){
        int m=a+(b-a)/2;
        if(g->rows[m].ms<ms)a=m+1;
        else b=m;
    }
    return a && ms-g->rows[a-1].ms<=g->rows[a].ms-ms ? a-1 : a;
}
static double kmFraction(const KMGraph *g,int i) {
    return g->count==1?.5:(g->rows[i].ms-g->start)/g->span;
}
static int kmAt(const KMGraph *g,double fraction) {
    int i=kmNearest(g,g->start+kmClamp(fraction,0,1)*g->span);
    if(g->rows[i].ms<g->start && i+1<g->count)i++;
    if(g->rows[i].ms>g->start+g->span && i>0)i--;
    return i;
}
static void kmMove(KMGraph *g,double start) {
    if(g->count==1)return;
    double lo=g->rows[0].ms,hi=g->rows[g->count-1].ms-g->span;
    start=kmClamp(start,lo,hi);
    // When a large gap fills the window, keep at least one sample visible.
    double center=g->rows[kmNearest(g,start+g->span/2)].ms;
    g->start=kmClamp(kmClamp(start,center-g->span,center),lo,hi);
    g->selected=kmAt(g,kmFraction(g,g->selected));
}
static void kmZoom(KMGraph *g,double factor,double anchor) {
    if(!isfinite(factor)||factor<=0 || g->count==1)return;
    anchor=kmClamp(anchor,0,1);
    double span=kmClamp(g->span/factor,g->minSpan,kmFull(g));
    double start=g->start+(g->span-span)*anchor;
    g->span=span;
    kmMove(g,start);
}
static void kmStep(KMGraph *g,int direction) {
    int i=g->selected+direction;
    if(i<0 || i>=g->count)return;
    double fraction=kmFraction(g,i);
    if(fraction<0 || fraction>1)kmMove(g,g->rows[i].ms-g->span*.5);
    g->selected=i;
}

// Mirror GraphScale on Android. A small number of isolated readings may
// dominate the scale. Keep the time range unchanged and flag those points.
typedef struct { double low,high; int below,above; } KMScale;
static int kmCompare(const void *a,const void *b) {
    double x=*(const double *)a,y=*(const double *)b;
    return (x>y)-(x<y);
}
// Only the two tails of the distribution are used to detect isolated
// readings. Partition in place so zooming six traces need not sort all rows.
static void kmPartition(double *v,int n,int k){
    int a=0,b=n-1;
    for(int pass=0;a<b;pass++){
        if(b-a<32 || pass>=28){
            qsort(v+a,b-a+1,sizeof(*v),kmCompare);return;
        }
        double x=v[a],y=v[(a+b)/2],z=v[b];
        double pivot=fmax(fmin(x,y),fmin(fmax(x,y),z));
        int i=a,j=b;
        while(i<=j){
            while(v[i]<pivot)++i;
            while(v[j]>pivot)--j;
            if(i<=j){double t=v[i];v[i++]=v[j];v[j--]=t;}
        }
        if(k<=j)b=j;
        else if(k>=i)a=i;
        else break;
    }
}
static void kmSortTails(double *v,int n,int limit){
    if(n<256){qsort(v,n,sizeof(*v),kmCompare);return;}
    kmPartition(v,n,limit);
    kmPartition(v+limit+1,n-limit-1,n-2*limit-2);
    qsort(v,limit+1,sizeof(*v),kmCompare);
    qsort(v+n-limit-1,limit+1,sizeof(*v),kmCompare);
}
static KMScale kmScale(const KMGraph *g,int column,int first,int last){
    int n=last-first+1,end=n-1,limit=n/50;
    double *v=malloc(n*sizeof(double));
    if(!v) {
        double lo=g->rows[first].value[column],hi=lo;
        for(int i=first+1;i<=last;i++){
            lo=fmin(lo,g->rows[i].value[column]);hi=fmax(hi,g->rows[i].value[column]);
        }
        return (KMScale){lo,hi,0,0};
    }
    int ordered=1;
    for(int i=0;i<n;i++){
        v[i]=g->rows[first+i].value[column];
        if(i && v[i]<v[i-1])ordered=0;
    }
    if(!ordered)kmSortTails(v,n,limit);
    double core=v[end-limit]-v[limit];
    int a=0,b=end;
    if(core>0)for(int i=1;i<=limit;i++){
        if(v[i]-v[i-1]>1.5*core)a=i;
        if(v[end-i+1]-v[end-i]>1.5*core)b=end-i;
    }
    if(v[b]<=v[a] || 2*(v[b]-v[a])>=v[end]-v[0]){a=0;b=end;}
    KMScale range={v[a],v[b],a,end-b};
    free(v);return range;
}
