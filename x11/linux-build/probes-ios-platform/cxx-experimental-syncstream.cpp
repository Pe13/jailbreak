#include <syncstream>
#include <iostream>
#include <sstream>
#include <thread>
#include <vector>
int main() {
	std::ostringstream out;
	std::vector<std::thread> t;
	for (int i = 0; i < 8; i++) t.emplace_back([&, i] { for (int j = 0; j < 1000; j++) std::osyncstream(out) << "thread " << i << " line " << j << "\n"; });
	for (auto &x : t) x.join();
	std::istringstream in(out.str()); std::string l; int n = 0, bad = 0;
	while (std::getline(in, l)) { n++; if (l.rfind("thread ", 0) != 0 || l.find(" line ") == std::string::npos) bad++; }
	std::osyncstream(std::cout) << "syncstream lines " << n << " garbled " << bad << "\n";
}
