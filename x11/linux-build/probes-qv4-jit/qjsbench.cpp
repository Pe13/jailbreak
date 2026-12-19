// qjsbench: QV4 JIT versus interpreter with no QML, QPA or display, so it runs from an ssh shell.
// Each workload is a function called 8 times (QV4 compiles a function after QV4_JIT_CALL_THRESHOLD,
// default 3, interpreted calls, and has no on-stack replacement); the best of 3 runs of those 8 calls
// is printed in ms.
// Run:   ./qjsbench                           (JIT, if the executable-memory probe passes)
//        QV4_FORCE_INTERPRETER=1 ./qjsbench   (interpreter)
//        QV4_JIT_PROBE_LOG=1 ./qjsbench       (prints the probe verdict and each JIT chunk)
// Build (host, against build_base's Qt):
//   B=/home/pi/repos/Procursus-roothide/build_base/iphoneos-arm64-rootless/1900/var/jb/usr
//   aarch64-apple-darwin-clang++ -arch arm64 -miphoneos-version-min=16.0 -std=c++17 -O2 \
//     -isysroot ~/cctools/SDK/iPhoneOS.sdk -I$B/include -I$B/include/QtCore -I$B/include/QtQml \
//     qjsbench.cpp -L$B/lib -lQt6Qml -lQt6Core -Wl,-rpath,/var/jb/usr/lib -o qjsbench
//   ldid -S qjsbench
// Results (iPad Air 5, M1): port review O3, x11/docs/handoff/port-review/O3.md, "Measurements".
#include <QCoreApplication>
#include <QElapsedTimer>
#include <QJSEngine>
#include <QJSValue>
#include <cstdio>

static const char *kScript = R"JS(
function fib(n) { return n < 2 ? n : fib(n - 1) + fib(n - 2) }
function intLoop() { var s = 0; for (var i = 0; i < 2000000; i++) s = (s + i * 7) | 0; return s }
function propLoop() {
    var o = { a: 1, b: 2 }, s = 0
    for (var i = 0; i < 300000; i++) { s += o.a + o.b + (i & 7); o.a = i & 3 }
    return s
}
function arrays() {
    var a = []
    for (var i = 0; i < 20000; i++) a.push({ id: i, w: i % 13 })
    return a.filter(function (x) { return x.w > 5 }).map(function (x) { return x.id * 2 })
            .reduce(function (p, c) { return p + c }, 0)
}
function strings() { var arr = []; for (var j = 0; j < 30000; j++) arr.push("x" + (j % 100)); return arr.join(",").length }
function regex() { var re = /([a-z]+)-(\d+)/g, s = "", n = 0; for (var i = 0; i < 2000; i++) s += "abc-" + i + " "; while (re.exec(s)) n++; return n }
)JS";

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QJSEngine engine;
    QJSValue r = engine.evaluate(QString::fromUtf8(kScript));
    if (r.isError()) {
        std::fprintf(stderr, "script error: %s\n", qPrintable(r.toString()));
        return 1;
    }
    const struct { const char *name; const char *call; } work[] = {
        { "fib(25)", "fib(25)" }, { "intLoop", "intLoop()" }, { "propLoop", "propLoop()" },
        { "arrays", "arrays()" }, { "strings", "strings()" }, { "regex", "regex()" },
    };
    double total = 0;
    for (const auto &w : work) {
        QJSValue fn = engine.evaluate(QStringLiteral("(function () { return %1 })").arg(QLatin1String(w.call)));
        double best = 1e18;
        for (int run = 0; run < 3; ++run) {
            QElapsedTimer t;
            t.start();
            for (int i = 0; i < 8; ++i) {
                QJSValue v = fn.call();
                if (v.isError()) {
                    std::fprintf(stderr, "%s: %s\n", w.name, qPrintable(v.toString()));
                    return 1;
                }
            }
            const double ms = t.nsecsElapsed() / 1e6;
            if (ms < best)
                best = ms;
        }
        total += best;
        std::printf("%-9s %8.1f ms\n", w.name, best);
    }
    std::printf("%-9s %8.1f ms (%s)\n", "total", total,
                qEnvironmentVariableIsSet("QV4_FORCE_INTERPRETER") ? "interpreter" : "default");
    return 0;
}
