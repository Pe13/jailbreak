/*
 * xios-gnome-session-client.c
 *
 * GNOME Shell normally registers with the built-in gnome-session manager
 * through Mutter's XSMP client.  Mutter builds that client only with X11,
 * which is intentionally absent from the native iOS backend.  This small
 * process adapter uses gnome-session's native D-Bus client protocol instead:
 * it registers the launched Shell, supervises it, and participates in the
 * normal end-session handshake.
 *
 * It registers only once the Shell owns org.gnome.Shell.Screenshot on the
 * session bus (or after REGISTER_TIMEOUT_S): the Shell's JavaScript takes that
 * name in main.js, after Mutter has set up Wayland and Xwayland.  Not
 * org.gnome.Shell: gnome-shell's C code takes it before Mutter starts.  Registering ends gnome-session's startup
 * phases, and Mutter hands DISPLAY, XAUTHORITY and WAYLAND_DISPLAY to the
 * session (Setenv, which gnome-session accepts only until the Initialization
 * phase ends and then refuses, silently on Mutter's side) while it starts.
 * Registering at launch ended those phases before Mutter got there, so
 * nothing the session started (Console, D-Bus activated apps) had DISPLAY.
 */

#include <gio/gio.h>
#include <glib-unix.h>

#include <signal.h>
#include <stdlib.h>

#define SESSION_NAME "org.gnome.SessionManager"
#define SESSION_PATH "/org/gnome/SessionManager"
#define SESSION_INTERFACE "org.gnome.SessionManager"
#define CLIENT_INTERFACE "org.gnome.SessionManager.ClientPrivate"
#define SHELL_APP_ID "org.gnome.Shell.desktop"
#define SHELL_BUS_NAME "org.gnome.Shell.Screenshot"
#define REGISTER_TIMEOUT_S 60

static GMainLoop *main_loop;
static GDBusConnection *session_bus;
static GSubprocess *shell_process;
static char *client_path;
static gboolean stopping;
static gboolean shell_running;
static int shell_status = EXIT_FAILURE;
static const char *startup_id;
static guint signal_subscription;
static guint name_watch;
static guint register_timeout;
static gboolean register_failed;

static void
stop_shell (void)
{
  if (shell_process != NULL && shell_running)
    g_subprocess_send_signal (shell_process, SIGTERM);
}

static void
respond_to_end_session (void)
{
  g_autoptr (GError) error = NULL;
  g_autoptr (GVariant) reply = NULL;

  reply = g_dbus_connection_call_sync (session_bus,
                                       SESSION_NAME,
                                       client_path,
                                       CLIENT_INTERFACE,
                                       "EndSessionResponse",
                                       g_variant_new ("(bs)", TRUE, ""),
                                       NULL,
                                       G_DBUS_CALL_FLAGS_NONE,
                                       -1,
                                       NULL,
                                       &error);
  if (reply == NULL)
    g_warning ("xios-gnome-session-client: EndSessionResponse failed: %s",
               error->message);
}

static void
session_signal (GDBusConnection *connection,
                const char      *sender_name,
                const char      *object_path,
                const char      *interface_name,
                const char      *signal_name,
                GVariant        *parameters,
                gpointer         user_data)
{
  (void) connection;
  (void) sender_name;
  (void) object_path;
  (void) interface_name;
  (void) parameters;
  (void) user_data;

  if (g_str_equal (signal_name, "QueryEndSession"))
    {
      respond_to_end_session ();
    }
  else if (g_str_equal (signal_name, "EndSession"))
    {
      stopping = TRUE;
      respond_to_end_session ();
      stop_shell ();
    }
  else if (g_str_equal (signal_name, "Stop"))
    {
      stopping = TRUE;
      stop_shell ();
    }
}

static gboolean
termination_signal (gpointer user_data)
{
  (void) user_data;

  stopping = TRUE;
  stop_shell ();
  return G_SOURCE_REMOVE;
}

static void
shell_exited (GObject      *source,
              GAsyncResult *result,
              gpointer      user_data)
{
  g_autoptr (GError) error = NULL;

  (void) user_data;

  shell_running = FALSE;
  if (!g_subprocess_wait_finish (G_SUBPROCESS (source), result, &error))
    {
      g_warning ("xios-gnome-session-client: waiting for GNOME Shell failed: %s",
                 error->message);
      shell_status = EXIT_FAILURE;
    }
  else if (g_subprocess_get_if_exited (shell_process))
    {
      shell_status = g_subprocess_get_exit_status (shell_process);
      if (!stopping && shell_status == EXIT_SUCCESS)
        shell_status = EXIT_FAILURE;
    }
  else
    {
      int signal_number = g_subprocess_get_term_sig (shell_process);

      shell_status = stopping ? EXIT_SUCCESS : 128 + signal_number;
    }

  g_main_loop_quit (main_loop);
}

static void
unregister_client (void)
{
  g_autoptr (GError) error = NULL;
  g_autoptr (GVariant) reply = NULL;

  if (session_bus == NULL || client_path == NULL || g_dbus_connection_is_closed (session_bus))
    return;

  reply = g_dbus_connection_call_sync (session_bus,
                                       SESSION_NAME,
                                       SESSION_PATH,
                                       SESSION_INTERFACE,
                                       "UnregisterClient",
                                       g_variant_new ("(o)", client_path),
                                       NULL,
                                       G_DBUS_CALL_FLAGS_NONE,
                                       -1,
                                       NULL,
                                       &error);
  if (reply == NULL && !stopping)
    g_warning ("xios-gnome-session-client: UnregisterClient failed: %s",
               error->message);
}

static void
register_client (const char *why)
{
  g_autoptr (GError) error = NULL;
  g_autoptr (GVariant) reply = NULL;

  if (client_path != NULL || !shell_running)
    return;
  g_clear_handle_id (&register_timeout, g_source_remove);
  if (name_watch != 0)
    {
      g_bus_unwatch_name (name_watch);
      name_watch = 0;
    }

  reply = g_dbus_connection_call_sync (session_bus,
                                       SESSION_NAME,
                                       SESSION_PATH,
                                       SESSION_INTERFACE,
                                       "RegisterClient",
                                       g_variant_new ("(ss)", SHELL_APP_ID, startup_id),
                                       G_VARIANT_TYPE ("(o)"),
                                       G_DBUS_CALL_FLAGS_NONE,
                                       -1,
                                       NULL,
                                       &error);
  if (reply == NULL)
    {
      g_printerr ("xios-gnome-session-client: RegisterClient failed: %s\n",
                  error->message);
      register_failed = TRUE;
      stopping = TRUE;
      stop_shell ();
      return;
    }

  g_variant_get (reply, "(o)", &client_path);
  g_message ("xios-gnome-session-client: registered %s at %s (%s)",
             SHELL_APP_ID, client_path, why);

  signal_subscription =
    g_dbus_connection_signal_subscribe (session_bus,
                                        SESSION_NAME,
                                        CLIENT_INTERFACE,
                                        NULL,
                                        client_path,
                                        NULL,
                                        G_DBUS_SIGNAL_FLAGS_NONE,
                                        session_signal,
                                        NULL,
                                        NULL);
}

static void
shell_name_appeared (GDBusConnection *connection,
                     const char      *name,
                     const char      *name_owner,
                     gpointer         user_data)
{
  (void) connection;
  (void) name;
  (void) name_owner;
  (void) user_data;

  register_client ("the Shell owns " SHELL_BUS_NAME);
}

static gboolean
register_timed_out (gpointer user_data)
{
  (void) user_data;

  register_timeout = 0;
  g_warning ("xios-gnome-session-client: no %s after %d s; registering anyway",
             SHELL_BUS_NAME, REGISTER_TIMEOUT_S);
  register_client ("timeout");
  return G_SOURCE_REMOVE;
}

int
main (int argc, char **argv)
{
  g_autoptr (GError) error = NULL;
  g_autoptr (GSubprocessLauncher) launcher = NULL;

  if (argc < 2)
    {
      g_printerr ("usage: %s COMMAND [ARG...]\n", argv[0]);
      return EXIT_FAILURE;
    }

  startup_id = g_getenv ("DESKTOP_AUTOSTART_ID");
  if (startup_id == NULL || startup_id[0] == '\0')
    {
      g_printerr ("xios-gnome-session-client: DESKTOP_AUTOSTART_ID is missing\n");
      return EXIT_FAILURE;
    }
  startup_id = g_strdup (startup_id);

  session_bus = g_bus_get_sync (G_BUS_TYPE_SESSION, NULL, &error);
  if (session_bus == NULL)
    {
      g_printerr ("xios-gnome-session-client: session bus unavailable: %s\n",
                  error->message);
      return EXIT_FAILURE;
    }

  launcher = g_subprocess_launcher_new (G_SUBPROCESS_FLAGS_NONE);
  g_subprocess_launcher_unsetenv (launcher, "DESKTOP_AUTOSTART_ID");
  shell_process = g_subprocess_launcher_spawnv (launcher,
                                                (const char * const *) &argv[1],
                                                &error);
  if (shell_process == NULL)
    {
      g_printerr ("xios-gnome-session-client: could not launch GNOME Shell: %s\n",
                  error->message);
      g_clear_object (&session_bus);
      return EXIT_FAILURE;
    }
  shell_running = TRUE;

  main_loop = g_main_loop_new (NULL, FALSE);
  g_subprocess_wait_async (shell_process, NULL, shell_exited, NULL);
  g_unix_signal_add (SIGTERM, termination_signal, NULL);
  g_unix_signal_add (SIGINT, termination_signal, NULL);
  name_watch = g_bus_watch_name_on_connection (session_bus, SHELL_BUS_NAME,
                                               G_BUS_NAME_WATCHER_FLAGS_NONE,
                                               shell_name_appeared, NULL, NULL, NULL);
  register_timeout = g_timeout_add_seconds (REGISTER_TIMEOUT_S, register_timed_out, NULL);
  g_main_loop_run (main_loop);

  g_clear_handle_id (&register_timeout, g_source_remove);
  if (name_watch != 0)
    g_bus_unwatch_name (name_watch);
  unregister_client ();
  if (signal_subscription != 0)
    g_dbus_connection_signal_unsubscribe (session_bus, signal_subscription);
  g_clear_pointer (&client_path, g_free);
  g_clear_pointer (&main_loop, g_main_loop_unref);
  g_clear_object (&shell_process);
  g_clear_object (&session_bus);

  return register_failed ? EXIT_FAILURE : shell_status;
}
