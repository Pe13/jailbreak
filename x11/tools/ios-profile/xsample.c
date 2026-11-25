// xsample pid secs [hz]: on-CPU stacks by frame-pointer walk. Output: one folded stack per sample "thread;leaf..." with image+off or symbol
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <mach-o/dyld_images.h>
#include <mach-o/loader.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
kern_return_t mach_vm_read_overwrite(vm_map_t,uint64_t,uint64_t,uint64_t,uint64_t*);
static task_t T; static struct {uint64_t b,e; char n[64];} im[3000]; static int ni;
static int rd(uint64_t a,void*d,size_t n){uint64_t o=0;return mach_vm_read_overwrite(T,a,n,(uint64_t)d,&o)==0&&o==n;}
static const char*nm(uint64_t a,char*buf){ for(int i=0;i<ni;i++) if(a>=im[i].b&&a<im[i].e){ sprintf(buf,"%s+0x%llx",im[i].n,a-im[i].b);return buf;} Dl_info d; if(dladdr((void*)a,&d)&&d.dli_fname){const char*f=strrchr(d.dli_fname,'/');snprintf(buf,300,"%s`%s",f?f+1:d.dli_fname,d.dli_sname?d.dli_sname:"?");return buf;} sprintf(buf,"0x%llx",a);return buf;}
int main(int c,char**v){ int pid=atoi(v[1]); double s=atof(v[2]); int hz=c>3?atoi(v[3]):200; if(task_for_pid(mach_task_self(),pid,&T)){puts("tfp failed");return 1;}
 struct task_dyld_info di; mach_msg_type_number_t n=TASK_DYLD_INFO_COUNT; task_info(T,TASK_DYLD_INFO,(task_info_t)&di,&n); struct dyld_all_image_infos ai; rd(di.all_image_info_addr,&ai,sizeof ai); struct dyld_image_info*ii=malloc(ai.infoArrayCount*sizeof*ii); rd((uint64_t)ai.infoArray,ii,ai.infoArrayCount*sizeof*ii);
 uint64_t sc=ai.sharedCacheBaseAddress;
 for(unsigned i=0;i<ai.infoArrayCount;i++){ uint64_t b=(uint64_t)ii[i].imageLoadAddress; if(b>=sc&&b<sc+0x180000000ull&&sc)continue; char p[512]={0}; for(int k=0;k<512;k+=64) if(!rd((uint64_t)ii[i].imageFilePath+k,p+k,64))break; p[511]=0; struct mach_header_64 h; if(!rd(b,&h,sizeof h))continue; char*lc=malloc(h.sizeofcmds); rd(b+sizeof h,lc,h.sizeofcmds); char*q=lc; uint64_t e=b; for(unsigned k=0;k<h.ncmds;k++){struct load_command*l=(void*)q; if(l->cmd==LC_SEGMENT_64){struct segment_command_64*g=(void*)q; if(!strcmp(g->segname,"__TEXT"))e=b+g->vmsize;} q+=l->cmdsize;} free(lc); char*f=strrchr(p,'/'); im[ni].b=b;im[ni].e=e;strncpy(im[ni].n,f?f+1:p,63);ni++; }
 int N=s*hz; for(int it=0;it<N;it++){ thread_act_array_t th; mach_msg_type_number_t tn; if(task_threads(T,&th,&tn))break; for(unsigned t=0;t<tn;t++){ struct thread_extended_info x; mach_msg_type_number_t xn=THREAD_EXTENDED_INFO_COUNT; if(thread_info(th[t],THREAD_EXTENDED_INFO,(thread_info_t)&x,&xn)==0 && x.pth_run_state==TH_STATE_RUNNING){ if(!thread_suspend(th[t])){ arm_thread_state64_t st; mach_msg_type_number_t sn=ARM_THREAD_STATE64_COUNT; uint64_t fr[80];int nf=0; if(!thread_get_state(th[t],ARM_THREAD_STATE64,(thread_state_t)&st,&sn)){ fr[nf++]=st.__pc; fr[nf++]=st.__lr; uint64_t fp=st.__fp; while(fp&&nf<80){uint64_t p[2]; if(!rd(fp,p,16))break; fr[nf++]=p[1]&0x7fffffffffull; if(p[0]<=fp)break; fp=p[0];} } thread_resume(th[t]); printf("%s",x.pth_name[0]?x.pth_name:"-"); char b[400]; for(int k=0;k<nf;k++)printf(";%s",nm(fr[k]&0x7fffffffffull,b)); putchar('\n'); } } mach_port_deallocate(mach_task_self(),th[t]); } vm_deallocate(mach_task_self(),(vm_address_t)th,tn*sizeof*th); usleep(1000000/hz);} printf("#samples %d\n",N); }
