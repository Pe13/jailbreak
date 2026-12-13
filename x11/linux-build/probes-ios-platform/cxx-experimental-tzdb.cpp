#include <chrono>
#include <cstdio>
int main() { auto z = std::chrono::current_zone(); printf("zone %s\n", std::string(z->name()).c_str()); }
