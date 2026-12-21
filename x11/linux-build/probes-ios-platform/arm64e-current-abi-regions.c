/* regions <pid> <needle>: mapped files of a process whose path contains needle (root). */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
int proc_regionfilename(int pid, uint64_t address, void *buffer, uint32_t buffersize);
int proc_pidinfo(int pid, int flavor, uint64_t arg, void *buffer, int buffersize);
struct rwpi { uint32_t pri_protection, pri_max_protection, pri_inheritance, pri_flags; uint64_t pri_offset; uint32_t pri_behavior, pri_user_wired_count, pri_user_tag, pri_pages_resident, pri_pages_shared_now_private, pri_pages_swapped_out, pri_pages_dirtied, pri_ref_count, pri_shadow_depth, pri_share_mode, pri_private_pages_resident, pri_shared_pages_resident, pri_obj_id, pri_depth; uint64_t pri_address, pri_size; };
int main(int c, char **v) { int pid = atoi(v[1]); uint64_t a = 0; char last[1024] = "", p[1024]; struct rwpi r;
	while (proc_pidinfo(pid, 7 /* PROC_PIDREGIONINFO */, a, &r, sizeof r) == sizeof r) {
		if (proc_regionfilename(pid, r.pri_address, p, sizeof p) > 0 && strstr(p, v[2]) && strcmp(p, last)) { puts(p); strcpy(last, p); }
		a = r.pri_address + r.pri_size; }
}
