#include <vector>
#include <cstdio>
int main(int argc, char **) { std::vector<int> v(3); int x = v[argc + 5]; printf("observe semantic: continued after out-of-bounds (value %d)\n", x & 0); }
