#include <optional>
#include <cstdio>
int main() { int s = 0; for (int v : std::optional<int>{42}) s += v; for (int v : std::optional<int>{}) s += v; printf("optional range sum %d\n", s); }
