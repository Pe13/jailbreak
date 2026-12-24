/* Two GLX contexts made before either is current, sharing textures, used on one window and on two.
 * Prints ok or FAILED per check; exit status 1 if one failed. Links with -lGL -lX11. */
#include <GL/gl.h>
#include <GL/glx.h>
#include <stdio.h>
#include <string.h>

static int bad;
static void check(const char *what, const unsigned char *want)
{
    unsigned char p[4] = {0};
    glReadPixels(50, 50, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, p);
    int ok = !memcmp(p, want, 3);
    printf("%s: %s (%d %d %d)\n", what, ok ? "ok" : "FAILED", p[0], p[1], p[2]);
    bad |= !ok;
}
static void quad(void)
{
    glViewport(0, 0, 100, 100);
    glClear(GL_COLOR_BUFFER_BIT);
    glBegin(GL_QUADS);
    glTexCoord2f(0, 0); glVertex2f(-1, -1); glTexCoord2f(1, 0); glVertex2f(1, -1);
    glTexCoord2f(1, 1); glVertex2f(1, 1);   glTexCoord2f(0, 1); glVertex2f(-1, 1);
    glEnd();
}
static void texture(GLuint t, const unsigned char *rgba)
{
    glBindTexture(GL_TEXTURE_2D, t);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, 1, 1, 0, GL_RGBA, GL_UNSIGNED_BYTE, rgba);
}

int main(void)
{
    static const unsigned char red[] = {255, 0, 0, 255}, green[] = {0, 255, 0, 255};
    Display *d = XOpenDisplay(NULL);
    if (!d) return puts("no display"), 1;
    int a[] = {GLX_RGBA, GLX_DOUBLEBUFFER, GLX_RED_SIZE, 8, GLX_DEPTH_SIZE, 24, None};
    XVisualInfo *v = glXChooseVisual(d, DefaultScreen(d), a);
    XSetWindowAttributes w = {.colormap = XCreateColormap(d, DefaultRootWindow(d), v->visual, AllocNone)};
    Window win[2];
    for (int i = 0; i < 2; i++) {
        win[i] = XCreateWindow(d, DefaultRootWindow(d), 0, 0, 100, 100, 0, v->depth, InputOutput, v->visual,
                               CWColormap | CWBorderPixel, &w);
        XMapWindow(d, win[i]);
    }
    GLXContext c1 = glXCreateContext(d, v, NULL, True), c2 = glXCreateContext(d, v, c1, True);
    GLuint t[2];

    bad |= !glXMakeCurrent(d, win[0], c1);
    glGenTextures(2, t);
    texture(t[0], red);
    glEnable(GL_TEXTURE_2D);
    quad();
    check("texture in its own context", red);
    glFinish();

    bad |= !glXMakeCurrent(d, win[1], c2);
    glEnable(GL_TEXTURE_2D);
    glBindTexture(GL_TEXTURE_2D, t[0]);
    quad();
    check("same texture, second context, second window", red);
    texture(t[1], green);
    glFinish();

    bad |= !glXMakeCurrent(d, win[0], c2);
    quad();
    check("second context on the first window", green);

    bad |= !glXMakeCurrent(d, win[0], c1);
    quad();
    check("first context again, own binding kept", red);
    glBindTexture(GL_TEXTURE_2D, t[1]);
    quad();
    check("texture made by the second context", green);

    glXDestroyContext(d, c2);
    quad();
    check("after the second context is gone", green);
    glXSwapBuffers(d, win[0]);
    glXMakeCurrent(d, None, NULL);
    glXDestroyContext(d, c1);
    puts(bad ? "FAILED" : "all ok");
    return bad;
}
