#include "screen.h"

#include <rudras.h>

#include <atomic>

G_DECLARE_FINAL_TYPE(GameTexture, game_texture, GAME, TEXTURE, FlPixelBufferTexture)
struct _GameTexture {
  FlPixelBufferTexture parent_instance;
};
G_DEFINE_TYPE(GameTexture, game_texture, fl_pixel_buffer_texture_get_type())

static gboolean game_texture_copy_pixels(FlPixelBufferTexture*, const uint8_t** out, uint32_t* width, uint32_t* height, GError**) {
  static const uint8_t black[4] = {0, 0, 0, 255};
  if (!rudras_frame(out, width, height)) {
    *out = black;
    *width = *height = 1;
  }
  return TRUE;
}

static void game_texture_class_init(GameTextureClass* klass) {
  FL_PIXEL_BUFFER_TEXTURE_CLASS(klass)->copy_pixels = game_texture_copy_pixels;
}
static void game_texture_init(GameTexture*) {}

static FlTextureRegistrar* textures;
static FlTexture* picture;
static FlMethodChannel* channel;
static std::atomic<bool> waiting{false};

static gboolean show_frame(gpointer) {
  waiting = false;
  fl_texture_registrar_mark_texture_frame_available(textures, picture);
  return G_SOURCE_REMOVE;
}

/// Comes from the console's thread.
static void frame_ready(void*) {
  if (!waiting.exchange(true)) g_idle_add_full(G_PRIORITY_HIGH, show_frame, nullptr, nullptr);
}

static void on_call(FlMethodChannel*, FlMethodCall* call, gpointer window) {
  const gchar* name = fl_method_call_get_name(call);
  g_autoptr(FlValue) answer = nullptr;
  if (g_strcmp0(name, "texture") == 0) {
    answer = fl_value_new_int(fl_texture_get_id(picture));
  } else if (g_strcmp0(name, "fullscreen") == 0) {
    GdkWindow* own = gtk_widget_get_window(GTK_WIDGET(window));
    if (own != nullptr && (gdk_window_get_state(own) & GDK_WINDOW_STATE_FULLSCREEN)) {
      gtk_window_unfullscreen(GTK_WINDOW(window));
    } else {
      gtk_window_fullscreen(GTK_WINDOW(window));
    }
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  fl_method_call_respond_success(call, answer, nullptr);
}

/// Buttons are read whether or not the window is the one in use: Dart has to know.
static void on_active(GtkWindow* window, GParamSpec*, gpointer) {
  g_autoptr(FlValue) on = fl_value_new_bool(gtk_window_is_active(window));
  fl_method_channel_invoke_method(channel, "active", on, nullptr, nullptr, nullptr);
}

/// Dart leaves what there is on the disk before closing.
static gboolean on_close(GtkWidget*, GdkEvent*, gpointer) {
  fl_method_channel_invoke_method(channel, "close", nullptr, nullptr, nullptr, nullptr);
  return TRUE;
}

void screen_start(FlView* view, GtkWindow* window) {
  FlEngine* engine = fl_view_get_engine(view);
  textures = fl_engine_get_texture_registrar(engine);
  picture = FL_TEXTURE(g_object_new(game_texture_get_type(), nullptr));
  fl_texture_registrar_register_texture(textures, picture);
  rudras_on_frame(frame_ready, nullptr);

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  channel = fl_method_channel_new(fl_engine_get_binary_messenger(engine), "rudras/window", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, on_call, window, nullptr);
  g_signal_connect(window, "notify::is-active", G_CALLBACK(on_active), nullptr);
  g_signal_connect(window, "delete-event", G_CALLBACK(on_close), nullptr);
}
