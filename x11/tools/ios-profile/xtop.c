// xtop <seconds> [min%]: per-process CPU%, wakeups/s, GIPS over an interval
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <stdint.h>
#include <mach/mach_time.h>
#include <sys/resource.h>
typedef void *rusage_info_t_;
struct v4 { uint8_t uuid[16]; uint64_t user,sys,pkgw,intw,pagein,wired,res,phys,start,exitt,cu,cs,cp,ci,cpg,ce,dr,dw,q0,q1,q2,q3,q4,q5,q6,billed_sys,serviced_sys,lw,lifemax,instr,cyc,billed_e,serv_e,imax,run; };
int proc_listpids(uint32_t,uint32_t,void*,int); int proc_pid_rusage(int,int,void*); int proc_name(int,void*,uint32_t);
static struct { struct v4 r; int ok; } a[100000];
int main(int c,char**v){ double s=c>1?atof(v[1]):10, m=c>2?atof(v[2]):0.3; static int p[4096]; mach_timebase_info_data_t tb; mach_timebase_info(&tb); double k=(double)tb.numer/tb.denom/1e9;
 int n=proc_listpids(1,0,p,sizeof p)/4; for(int i=0;i<n;i++) if(p[i]>0&&p[i]<100000) a[p[i]].ok=!proc_pid_rusage(p[i],4,&a[p[i]].r);
 usleep(s*1e6); n=proc_listpids(1,0,p,sizeof p)/4; double tot=0,tw=0;
 printf("%6s %7s %9s %8s %7s %s\n","pid","cpu%","wakes/s","Minstr/s","mJ/s","name");
 for(int i=0;i<n;i++){int q=p[i]; struct v4 r; if(q<=0||q>=100000||!a[q].ok||proc_pid_rusage(q,4,&r))continue; double d=((r.user+r.sys)-(a[q].r.user+a[q].r.sys))*k/s*100; double w=((r.pkgw+r.intw)-(a[q].r.pkgw+a[q].r.intw))/s; tot+=d;tw+=w; if(d<m&&w<30)continue; char nm[256]="";proc_name(q,nm,255); printf("%6d %7.2f %9.1f %8.0f %7.2f %s\n",q,d,w,(r.instr-a[q].r.instr)/s/1e6,(r.billed_e-a[q].r.billed_e)/s/1e6,nm);}
 printf("TOTAL cpu %.1f%% wakes/s %.0f\n",tot,tw);}
