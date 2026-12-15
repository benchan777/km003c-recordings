#include <assert.h>
#include "GraphCore.h"
#define HEADER "Voltage(V),Current(A),Power(W),Resistance(R),Energy(Wh),Capacity(Ah),Time(ms)\r\n"
#define LINE "11.901,1.934,23.0165,6.15357,0.031972,0.002686,"
static KMGraph load(const char *s) {
    KMGraph g={0};int line;
    assert(kmRead(&g,s,strlen(s),&line));assert(line==0);
    return g;
}
static void reject(const char *s){
    int line;KMGraph g={0};assert(!kmRead(&g,s,strlen(s),&line));
    assert(!g.text && !g.rows);
}
static void exercise(KMGraph *g) {
    for(int i=0;i<50000;i++){
        double anchor=rand()/(double)RAND_MAX;
        if(i%3==0)kmZoom(g,exp(anchor*3-1.4),anchor);
        else if(i%3==1)kmMove(g,g->start+g->span*(anchor-.5)*3);
        else kmStep(g,(i%2?1:-1));
        assert(g->span>=g->minSpan && g->span<=kmFull(g));
        assert(g->selected>=0 && g->selected<g->count);
        int l=kmAt(g,0),r=kmAt(g,1);
        assert(l<=g->selected && r>=g->selected);
        assert(kmFraction(g,l)>=-.00001 && kmFraction(g,r)<=1.00001);
        assert(kmAt(g,kmFraction(g,g->selected))==g->selected);
    }
}
int main(int argc,char **argv) {
    assert(argc==2 || argc==3);
    if(argc==3){
        FILE *a=fopen(argv[2],"r");assert(a);
        char *csv=calloc(1,1000000);
        assert(fread(csv,1,999999,a)>0);fclose(a);
        KMGraph log=load(csv);free(csv);
        KMScale volts=kmScale(&log,0,0,log.count-1);
        assert(log.count==4376 && volts.low==14.666 && volts.high==14.692);
        assert(volts.below==3 && volts.above==0);
        assert(log.rows[kmAt(&log,1)].value[0]==0.003);
        assert(kmScale(&log,0,4372,4375).low==0.003);
        assert(kmScale(&log,4,0,4375).below==0);
        kmFree(&log);
        puts("A04 focused range, full-scale final sample and zoom on the last four readings passed.");
    }
    FILE *f=fopen(argv[1],"r");assert(f);
    char fixture[65536]={0};assert(fread(fixture,1,sizeof(fixture)-1,f)>0);fclose(f);
    KMGraph g=load(fixture);
    assert(kmScale(&g,2,0,g.count-1).below==0);
    assert(g.count==140 && g.rows[139].ms==695000);
    assert(kmAt(&g,0)==0 && kmAt(&g,1)==139 && kmAt(&g,.5)==69);
    assert(kmNearest(&g,14250)==3 && g.rows[3].value[1]<0);
    const char *expected[]={"11.901","1.934","23.0165","6.15357","0.031972","0.002686"};
    for(int i=0;i<6;i++)assert(!strcmp(g.rows[1].raw[i],expected[i]));
    for(int i=0;i<g.count;i++)assert(g.rows[g.selected].value[2]>=g.rows[i].value[2]);
    kmZoom(&g,2,.25);assert(g.span==347500 && g.start==86875);
    kmMove(&g,0);assert(g.start==0);kmReset(&g);
    exercise(&g);kmFree(&g);
    g=load("\xef\xbb\xbf" HEADER "\"5.000\",1,5,5,0,0,0");
    assert(g.count==1 && !strcmp(g.rows[0].raw[0],"5.000"));
    exercise(&g);kmFree(&g);
    g=load(HEADER LINE "0\n" LINE "1\n" LINE "100\n" LINE "300\n" LINE "2000\n");
    assert(kmNearest(&g,199)==2 && kmNearest(&g,201)==3);
    exercise(&g);kmFree(&g);
    reject("");reject("not,a,csv");reject(HEADER);
    reject(HEADER LINE "0\n" LINE "0");reject(HEADER LINE "1\n" LINE "0");
    reject(HEADER "0,1,NaN,1,1,1,0");reject(HEADER "1,2,3");
    reject(HEADER LINE "-1");reject(HEADER LINE "1.2");
    char *large=malloc(6000000);assert(large);char *p=large;
    p+=sprintf(p,HEADER);
    for(int i=0;i<KM_MAX_ROWS;i++)p+=sprintf(p,LINE "%lld\r\n",120000LL*i);
    g=load(large);assert(g.count==KM_MAX_ROWS && kmFull(&g)==7864080000.0);
    kmZoom(&g,1000000,1);assert(kmAt(&g,0)==65533 && kmAt(&g,1)==65534);
    exercise(&g);kmFree(&g);
    sprintf(p,LINE "9000000000\n");reject(large);free(large);
    puts("CSV parser, precision, peak, hover, zoom, pan, step, gaps and 65,535 samples passed.");
}
