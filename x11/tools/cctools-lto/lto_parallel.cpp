// Xios: parallel code generation for ld64's full (monolithic) LTO.
//
// libLTO's C API generates code for the merged module on one thread
// (lto_codegen_compile_optimized), so a full-LTO link uses one core however large it is.
// LLVM's C++ LTOCodeGenerator can split the optimized module into N partitions and
// generate them on N threads (what lld's --lto-partitions does). ld64 reaches it here:
// the lto_code_gen_t it holds is libLTO's LibLTOCodeGenerator, whose only base is
// LTOCodeGenerator, and libLTO.so and this file share the one libLLVM.so.
//
// Built with llvm-config's flags and linked into ld64 with -lLLVM by
// x11/tools/install-cctools-lto.sh (patch 0001 calls it from parsers/lto_file.cpp).
#include "llvm-c/lto.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/LTO/legacy/LTOCodeGenerator.h"
#include "llvm/Support/Caching.h"
#include "llvm/Support/raw_ostream.h"

#include <cstdlib>
#include <cstring>
#include <memory>
#include <vector>

using namespace llvm;

// Runs code generation for the already optimized module in `cg` as `partitions`
// partitions. Calls `emit` once per non-empty object (a malloc'd buffer the callee owns).
// Returns the number of objects, or -1 if code generation failed.
extern "C" int xios_lto_codegen_compile_parallel(lto_code_gen_t cg, unsigned partitions,
                                                 void (*emit)(void *ctx, void *buf, size_t len),
                                                 void *ctx)
{
	LTOCodeGenerator *gen = reinterpret_cast<LTOCodeGenerator *>(cg);
	std::vector<SmallString<0>> objects(partitions);
	AddStreamFn addStream = [&](size_t task, const Twine &) -> Expected<std::unique_ptr<CachedFileStream>> {
		return std::make_unique<CachedFileStream>(std::make_unique<raw_svector_ostream>(objects[task]));
	};
	if (!gen->compileOptimized(addStream, partitions))
		return -1;
	int n = 0;
	for (auto &o : objects) {
		if (o.empty())
			continue;
		void *buf = std::malloc(o.size());
		if (!buf)
			return -1;
		std::memcpy(buf, o.data(), o.size());
		emit(ctx, buf, o.size());
		n++;
	}
	return n;
}
