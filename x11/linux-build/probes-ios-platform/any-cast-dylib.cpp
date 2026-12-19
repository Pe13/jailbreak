// any-cast-dylib: does std::any_cast<T *> work on a std::any made in another image (dylib) when T is
// an incomplete type, as Wayland protocol structs are (struct xdg_toplevel;)? QtWaylandClient
// returns a window's xdg_toplevel / xdg_popup in a std::any, and QNativeInterface::Private::
// QWaylandWindow::surfaceRole<T>() any_casts it in the caller's image (KWindowSystem, layer-shell-qt).
// One source, two roles:
//   -DSTORE: libanystore.dylib, makes the std::any values and also casts them itself;
//   otherwise: the program, which casts the library's values.
// Build (host):
//   CXX="aarch64-apple-darwin-clang++ -arch arm64 -miphoneos-version-min=16.0 -std=c++17 -O2 -isysroot $HOME/cctools/SDK/iPhoneOS.sdk"
//   $CXX -DSTORE -dynamiclib -install_name @rpath/libanystore.dylib any-cast-dylib.cpp -o libanystore.dylib
//   $CXX -DSTORE -D_LIBCPP_TYPEINFO_COMPARISON_IMPLEMENTATION=2 -dynamiclib \
//        -install_name @rpath/libanystore.dylib any-cast-dylib.cpp -o str/libanystore.dylib
//   $CXX any-cast-dylib.cpp -L. -lanystore -Wl,-rpath,@executable_path -o any-cast-dylib
//   $CXX any-cast-dylib.cpp -L. -lanystore -Wl,-rpath,@executable_path/str -o any-cast-dylib-str
//   ldid -S each file.
// Run: ./any-cast-dylib (library built as Apple's default), ./any-cast-dylib-str (library built with
// the string comparison). Results: any-cast-dylib-results-2026-12-06.txt.
#include <any>
#include <cstdio>
#include <string_view>
#include <typeinfo>

struct Incomplete;                 // like struct xdg_toplevel; in a generated protocol header
struct Complete { int x; };        // a complete type with default visibility

#define EXPORT __attribute__((visibility("default")))

#ifdef STORE
EXPORT std::any storeIncomplete() { return std::any(reinterpret_cast<Incomplete *>(0x1234)); }
EXPORT std::any storeComplete() { static Complete c; return std::any(&c); }
EXPORT bool castIncompleteHere(const std::any &a) { return std::any_cast<Incomplete *>(&a) != nullptr; }
EXPORT const std::type_info &typeIncompleteHere() { return typeid(Incomplete *); }
#else
std::any storeIncomplete();
std::any storeComplete();
bool castIncompleteHere(const std::any &a);
const std::type_info &typeIncompleteHere();

int main()
{
    const std::any inc = storeIncomplete();
    const std::any com = storeComplete();
    std::printf("RESULT: library casts its own Incomplete*: %s\n", castIncompleteHere(inc) ? "ok" : "FAILS");
    std::printf("RESULT: program casts the library's Incomplete*: %s\n",
                std::any_cast<Incomplete *>(&inc) ? "ok" : "FAILS");
    std::printf("RESULT: program casts the library's Complete*: %s\n",
                std::any_cast<Complete *>(&com) ? "ok" : "FAILS");
    std::printf("RESULT: typeid(Incomplete*) names equal: %d, type_info== in program: %d, name pointers %p %p\n",
                std::string_view(typeIncompleteHere().name()) == typeid(Incomplete *).name(),
                typeIncompleteHere() == typeid(Incomplete *), (const void *)typeIncompleteHere().name(),
                (const void *)typeid(Incomplete *).name());
    return 0;
}
#endif
