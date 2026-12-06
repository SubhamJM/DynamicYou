#define _GNU_SOURCE
#include <ctype.h>
#include <dirent.h>
#include <gio/gdesktopappinfo.h>
#include <gio/gio.h>
#include <gtk/gtk.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/stat.h>
#include <unistd.h>

#define MAX_VISIBLE_ROWS 10
#define MENU_WIDTH 660
#define ROW_HEIGHT 34
#define HEADER_HEIGHT 48
#define PAD_X 20

typedef struct {
    char *label;
    GAppInfo *app;
} MenuItem;

typedef struct {
    char menu_bg[16];
    char menu_fg[16];
    char menu_accent[16];
    char menu_selection_ink[16];
    char border[16];
    char muted[16];
} Palette;

typedef struct {
    GtkWidget *win;
    GtkWidget *entry;
    GtkWidget *hint_label;
    GtkWidget *row_boxes[MAX_VISIBLE_ROWS];
    GtkWidget *row_labels[MAX_VISIBLE_ROWS];
    int visible_rows;

    MenuItem *items;
    int item_count;
    int item_cap;

    int *filtered;
    int filtered_count;
    int selected;
    int scroll_offset;

    gboolean apps_mode;
    gboolean run_mode;
    char *result_text;
    GAppInfo *result_app;
    int exit_code;
} AppState;

static char *sway_dir_path(const char *rel) {
    char exe[4096];
    ssize_t n = readlink("/proc/self/exe", exe, sizeof(exe) - 1);
    if (n > 0) {
        exe[n] = '\0';
        char *slash = strrchr(exe, '/');
        if (slash) {
            *slash = '\0';
            return g_strdup_printf("%s/%s", exe, rel);
        }
    }
    const char *home = g_get_home_dir();
    return g_strdup_printf("%s/.config/sway/%s", home, rel);
}

static void load_palette(Palette *p) {
    g_strlcpy(p->menu_bg, "#141b18", sizeof(p->menu_bg));
    g_strlcpy(p->menu_fg, "#e1ebe3", sizeof(p->menu_fg));
    g_strlcpy(p->menu_accent, "#88b196", sizeof(p->menu_accent));
    g_strlcpy(p->menu_selection_ink, "#101014", sizeof(p->menu_selection_ink));
    g_strlcpy(p->border, "#42574b", sizeof(p->border));
    g_strlcpy(p->muted, "#adbfaf", sizeof(p->muted));

    char *mc = sway_dir_path("menu-colors");
    FILE *f = fopen(mc, "r");
    if (f) {
        char line[256];
        while (fgets(line, sizeof(line), f)) {
            char key[64], val[64];
            if (sscanf(line, " %63[^= ] = %63s", key, val) == 2 && strlen(val) == 6) {
                if (strcmp(key, "menu_bg") == 0) snprintf(p->menu_bg, sizeof(p->menu_bg), "#%s", val);
                else if (strcmp(key, "menu_fg") == 0) snprintf(p->menu_fg, sizeof(p->menu_fg), "#%s", val);
                else if (strcmp(key, "menu_accent") == 0) snprintf(p->menu_accent, sizeof(p->menu_accent), "#%s", val);
                else if (strcmp(key, "menu_selection_ink") == 0) snprintf(p->menu_selection_ink, sizeof(p->menu_selection_ink), "#%s", val);
            }
        }
        fclose(f);
    }
    g_free(mc);

    char *pc = sway_dir_path("palette.conf");
    f = fopen(pc, "r");
    if (f) {
        char line[256];
        while (fgets(line, sizeof(line), f)) {
            char role[64], val[64];
            if (sscanf(line, " set $theme_%63s %63s", role, val) == 2 && val[0] == '#' && strlen(val) == 7) {
                if (strcmp(role, "border") == 0) g_strlcpy(p->border, val, sizeof(p->border));
                else if (strcmp(role, "muted") == 0) g_strlcpy(p->muted, val, sizeof(p->muted));
            }
        }
        fclose(f);
    }
    g_free(pc);
}

static void add_item(AppState *st, const char *label, GAppInfo *app) {
    if (st->item_count == st->item_cap) {
        st->item_cap = st->item_cap ? st->item_cap * 2 : 128;
        st->items = g_realloc(st->items, (size_t)st->item_cap * sizeof(MenuItem));
    }
    st->items[st->item_count].label = g_strdup(label);
    st->items[st->item_count].app = app ? g_object_ref(app) : NULL;
    st->item_count++;
}

static int cmp_items(const void *a, const void *b) {
    const MenuItem *ia = (const MenuItem *)a;
    const MenuItem *ib = (const MenuItem *)b;
    return strcasecmp(ia->label, ib->label);
}

static char *normalize_ws(const char *s) {
    GString *out = g_string_new(NULL);
    gboolean in_ws = TRUE;
    for (const char *p = s; *p; p++) {
        if (isspace((unsigned char)*p)) {
            if (!in_ws) {
                g_string_append_c(out, ' ');
                in_ws = TRUE;
            }
        } else {
            g_string_append_c(out, *p);
            in_ws = FALSE;
        }
    }
    if (out->len > 0 && out->str[out->len - 1] == ' ')
        g_string_truncate(out, out->len - 1);
    return g_string_free(out, FALSE);
}

static void load_apps(AppState *st) {
    GList *all = g_app_info_get_all();
    GHashTable *seen = g_hash_table_new_full(g_str_hash, g_str_equal, g_free, NULL);

    for (GList *l = all; l; l = l->next) {
        GAppInfo *app = G_APP_INFO(l->data);
        if (!g_app_info_should_show(app)) continue;
        const char *disp = g_app_info_get_display_name(app);
        if (!disp || !*disp) continue;
        char *title = normalize_ws(disp);
        if (g_hash_table_contains(seen, title)) {
            const char *id = g_app_info_get_id(app);
            const char *exe = g_app_info_get_executable(app);
            char *alt = g_strdup_printf("%s (%s)", title, id ? id : (exe ? exe : ""));
            g_free(title);
            title = alt;
        }
        g_hash_table_add(seen, g_strdup(title));
        add_item(st, title, app);
        g_free(title);
    }
    g_hash_table_destroy(seen);
    g_list_free_full(all, g_object_unref);
    qsort(st->items, (size_t)st->item_count, sizeof(MenuItem), cmp_items);
}

static void load_path_commands(AppState *st) {
    const char *path_env = getenv("PATH");
    if (!path_env) return;
    GHashTable *seen = g_hash_table_new_full(g_str_hash, g_str_equal, g_free, NULL);
    char **dirs = g_strsplit(path_env, ":", -1);
    for (int i = 0; dirs[i]; i++) {
        if (!*dirs[i]) continue;
        DIR *d = opendir(dirs[i]);
        if (!d) continue;
        struct dirent *ent;
        while ((ent = readdir(d)) != NULL) {
            if (ent->d_name[0] == '.') continue;
            if (g_hash_table_contains(seen, ent->d_name)) continue;
            char *full = g_strdup_printf("%s/%s", dirs[i], ent->d_name);
            struct stat sb;
            if (stat(full, &sb) == 0 && !S_ISDIR(sb.st_mode) && access(full, X_OK) == 0) {
                g_hash_table_add(seen, g_strdup(ent->d_name));
                add_item(st, ent->d_name, NULL);
            }
            g_free(full);
        }
        closedir(d);
    }
    g_strfreev(dirs);
    g_hash_table_destroy(seen);
    qsort(st->items, (size_t)st->item_count, sizeof(MenuItem), cmp_items);
}

static void load_stdin(AppState *st) {
    char *line = NULL;
    size_t cap = 0;
    ssize_t n;
    while ((n = getline(&line, &cap, stdin)) != -1) {
        while (n > 0 && (line[n - 1] == '\n' || line[n - 1] == '\r'))
            line[--n] = '\0';
        if (n > 0) add_item(st, line, NULL);
    }
    free(line);
}

static void refresh_rows(AppState *st) {
    if (st->filtered_count == 0) {
        st->selected = -1;
        st->scroll_offset = 0;
    } else {
        if (st->selected < 0) st->selected = 0;
        if (st->selected >= st->filtered_count) st->selected = st->filtered_count - 1;
        if (st->selected < st->scroll_offset) st->scroll_offset = st->selected;
        if (st->selected >= st->scroll_offset + st->visible_rows)
            st->scroll_offset = st->selected - st->visible_rows + 1;
        if (st->scroll_offset < 0) st->scroll_offset = 0;
    }

    for (int i = 0; i < st->visible_rows; i++) {
        int fidx = st->scroll_offset + i;
        GtkStyleContext *ctx = gtk_widget_get_style_context(st->row_boxes[i]);
        gtk_style_context_remove_class(ctx, "selected");
        if (fidx < st->filtered_count) {
            int item_idx = st->filtered[fidx];
            gtk_label_set_text(GTK_LABEL(st->row_labels[i]), st->items[item_idx].label);
            if (fidx == st->selected)
                gtk_style_context_add_class(ctx, "selected");
            gtk_widget_set_visible(st->row_boxes[i], TRUE);
        } else {
            gtk_label_set_text(GTK_LABEL(st->row_labels[i]), "");
            gtk_widget_set_visible(st->row_boxes[i], FALSE);
        }
    }
}

static void apply_filter(AppState *st, const char *query) {
    char *q = g_ascii_strdown(query ? query : "", -1);
    char **tokens = g_strsplit_set(q, " \t", -1);

    st->filtered_count = 0;
    for (int i = 0; i < st->item_count; i++) {
        gboolean ok = TRUE;
        if (tokens[0] != NULL) {
            char *hay = g_ascii_strdown(st->items[i].label, -1);
            for (int t = 0; tokens[t]; t++) {
                if (!*tokens[t]) continue;
                if (!strstr(hay, tokens[t])) {
                    ok = FALSE;
                    break;
                }
            }
            g_free(hay);
        }
        if (ok) st->filtered[st->filtered_count++] = i;
    }

    g_strfreev(tokens);
    g_free(q);
    st->selected = 0;
    st->scroll_offset = 0;
    refresh_rows(st);
}

static void on_entry_changed(GtkEditable *editable, gpointer data) {
    AppState *st = (AppState *)data;
    const char *text = gtk_entry_get_text(GTK_ENTRY(editable));
    if (st->hint_label)
        gtk_widget_set_visible(st->hint_label, text[0] == '\0');
    apply_filter(st, text);
}

static void accept_selected(AppState *st, gboolean raw_submit) {
    const char *raw = gtk_entry_get_text(GTK_ENTRY(st->entry));
    if (raw_submit) {
        st->result_text = g_strdup(raw);
        st->result_app = NULL;
        st->exit_code = 0;
    } else if (st->selected >= 0 && st->selected < st->filtered_count) {
        int idx = st->filtered[st->selected];
        st->result_text = g_strdup(st->items[idx].label);
        st->result_app = st->items[idx].app;
        st->exit_code = 0;
    } else if (raw[0] != '\0') {
        st->result_text = g_strdup(raw);
        st->result_app = NULL;
        st->exit_code = 0;
    } else {
        st->exit_code = 1;
    }
    gtk_window_close(GTK_WINDOW(st->win));
}

static gboolean on_key_press(GtkWidget *w, GdkEventKey *ev, gpointer data) {
    (void)w;
    AppState *st = (AppState *)data;
    guint k = ev->keyval;
    gboolean ctrl = (ev->state & GDK_CONTROL_MASK) != 0;
    gboolean shift = (ev->state & GDK_SHIFT_MASK) != 0;

    if (k == GDK_KEY_Escape || (ctrl && (k == GDK_KEY_c || k == GDK_KEY_g || k == GDK_KEY_bracketleft))) {
        st->exit_code = 1;
        gtk_window_close(GTK_WINDOW(st->win));
        return TRUE;
    }
    if (k == GDK_KEY_Return || k == GDK_KEY_KP_Enter) {
        accept_selected(st, shift);
        return TRUE;
    }
    if (k == GDK_KEY_Tab) {
        if (st->selected >= 0 && st->selected < st->filtered_count) {
            const char *lbl = st->items[st->filtered[st->selected]].label;
            gtk_entry_set_text(GTK_ENTRY(st->entry), lbl);
            gtk_editable_set_position(GTK_EDITABLE(st->entry), -1);
        }
        return TRUE;
    }
    if (k == GDK_KEY_Down || (ctrl && k == GDK_KEY_n)) {
        if (st->filtered_count > 0) {
            st->selected = (st->selected + 1) % st->filtered_count;
            refresh_rows(st);
        }
        return TRUE;
    }
    if (k == GDK_KEY_Up || (ctrl && k == GDK_KEY_p)) {
        if (st->filtered_count > 0) {
            st->selected = (st->selected - 1 + st->filtered_count) % st->filtered_count;
            refresh_rows(st);
        }
        return TRUE;
    }
    if (k == GDK_KEY_Page_Down) {
        if (st->filtered_count > 0) {
            st->selected = MIN(st->filtered_count - 1, st->selected + st->visible_rows);
            refresh_rows(st);
        }
        return TRUE;
    }
    if (k == GDK_KEY_Page_Up) {
        if (st->filtered_count > 0) {
            st->selected = MAX(0, st->selected - st->visible_rows);
            refresh_rows(st);
        }
        return TRUE;
    }
    return FALSE;
}

static gboolean on_row_click(GtkWidget *w, GdkEventButton *ev, gpointer data) {
    AppState *st = (AppState *)data;
    if (ev->button != 1) return FALSE;
    int idx = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(w), "row-slot"));
    int fidx = st->scroll_offset + idx;
    if (fidx >= 0 && fidx < st->filtered_count) {
        st->selected = fidx;
        accept_selected(st, FALSE);
        return TRUE;
    }
    return FALSE;
}

static gboolean on_scroll(GtkWidget *w, GdkEventScroll *ev, gpointer data) {
    (void)w;
    AppState *st = (AppState *)data;
    if (st->filtered_count <= 0) return FALSE;
    if (ev->direction == GDK_SCROLL_DOWN) {
        st->selected = MIN(st->filtered_count - 1, st->selected + 1);
        refresh_rows(st);
        return TRUE;
    }
    if (ev->direction == GDK_SCROLL_UP) {
        st->selected = MAX(0, st->selected - 1);
        refresh_rows(st);
        return TRUE;
    }
    return FALSE;
}

static void apply_css(const Palette *p) {
    char *css = g_strdup_printf(
        "* { font-family: \"Readex Pro\", sans-serif; font-size: 11pt; }"
        "window, .z-root, .z-list { background-color: %s; color: %s; }"
        ".z-header { background-color: %s; padding: 8px 20px; }"
        ".z-prompt { color: %s; font-weight: 600; }"
        ".z-hint { color: %s; font-size: 9.5pt; }"
        ".z-entry { background-color: %s; color: %s; caret-color: %s; border: none; box-shadow: none; padding: 2px 4px; }"
        ".z-entry selection { background-color: %s; color: %s; }"
        ".z-sep { background-color: %s; min-height: 1px; }"
        ".z-row { background-color: %s; color: %s; border-radius: 0px; }"
        ".z-row:hover { background-color: alpha(%s, 0.14); }"
        ".z-row.selected, .z-row.selected:hover { background-color: %s; color: %s; border-radius: 0px; }",
        p->menu_bg, p->menu_fg,
        p->menu_bg,
        p->menu_accent,
        p->muted,
        p->menu_bg, p->menu_fg, p->menu_accent,
        p->menu_accent, p->menu_selection_ink,
        p->border,
        p->menu_bg, p->menu_fg,
        p->menu_accent,
        p->menu_accent, p->menu_selection_ink
    );
    GtkCssProvider *prov = gtk_css_provider_new();
    gtk_css_provider_load_from_data(prov, css, -1, NULL);
    gtk_style_context_add_provider_for_screen(
        gdk_screen_get_default(),
        GTK_STYLE_PROVIDER(prov),
        GTK_STYLE_PROVIDER_PRIORITY_APPLICATION
    );
    g_object_unref(prov);
    g_free(css);
}

static char *run_single_prompt(const char *prompt, const char *only_item) {
    const char *items[] = { only_item };
    (void)items;
    AppState st = {0};
    st.exit_code = 1;
    add_item(&st, only_item, NULL);
    st.filtered = g_new(int, 1);
    st.visible_rows = 1;

    Palette pal;
    load_palette(&pal);
    apply_css(&pal);

    st.win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_title(GTK_WINDOW(st.win), "zenith-menu");
    gtk_window_set_decorated(GTK_WINDOW(st.win), FALSE);
    gtk_window_set_resizable(GTK_WINDOW(st.win), FALSE);
    gtk_window_set_position(GTK_WINDOW(st.win), GTK_WIN_POS_CENTER);
    gtk_window_set_default_size(GTK_WINDOW(st.win), MENU_WIDTH, HEADER_HEIGHT + 1 + ROW_HEIGHT + 10);

    GtkWidget *root = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_style_context_add_class(gtk_widget_get_style_context(root), "z-root");
    gtk_container_add(GTK_CONTAINER(st.win), root);

    GtkWidget *hdr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_style_context_add_class(gtk_widget_get_style_context(hdr), "z-header");
    gtk_widget_set_size_request(hdr, -1, HEADER_HEIGHT);
    gtk_box_pack_start(GTK_BOX(root), hdr, FALSE, FALSE, 0);

    GtkWidget *pl = gtk_label_new(prompt);
    gtk_style_context_add_class(gtk_widget_get_style_context(pl), "z-prompt");
    gtk_box_pack_start(GTK_BOX(hdr), pl, FALSE, FALSE, 0);

    st.entry = gtk_entry_new();
    gtk_style_context_add_class(gtk_widget_get_style_context(st.entry), "z-entry");
    gtk_entry_set_has_frame(GTK_ENTRY(st.entry), FALSE);
    gtk_box_pack_start(GTK_BOX(hdr), st.entry, TRUE, TRUE, 0);

    GtkWidget *sep = gtk_separator_new(GTK_ORIENTATION_HORIZONTAL);
    gtk_style_context_add_class(gtk_widget_get_style_context(sep), "z-sep");
    gtk_box_pack_start(GTK_BOX(root), sep, FALSE, FALSE, 0);

    GtkWidget *list_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_style_context_add_class(gtk_widget_get_style_context(list_box), "z-list");
    gtk_widget_set_margin_top(list_box, 4);
    gtk_widget_set_margin_bottom(list_box, 6);
    gtk_box_pack_start(GTK_BOX(root), list_box, TRUE, TRUE, 0);

    GtkWidget *eb = gtk_event_box_new();
    gtk_style_context_add_class(gtk_widget_get_style_context(eb), "z-row");
    gtk_widget_set_size_request(eb, MENU_WIDTH, ROW_HEIGHT);
    g_object_set_data(G_OBJECT(eb), "row-slot", GINT_TO_POINTER(0));
    g_signal_connect(eb, "button-press-event", G_CALLBACK(on_row_click), &st);
    GtkWidget *inner = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    GtkWidget *lbl = gtk_label_new("");
    gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
    gtk_box_pack_start(GTK_BOX(inner), lbl, TRUE, TRUE, PAD_X);
    gtk_container_add(GTK_CONTAINER(eb), inner);
    gtk_box_pack_start(GTK_BOX(list_box), eb, FALSE, FALSE, 0);
    st.row_boxes[0] = eb;
    st.row_labels[0] = lbl;

    g_signal_connect(st.entry, "changed", G_CALLBACK(on_entry_changed), &st);
    g_signal_connect(st.entry, "key-press-event", G_CALLBACK(on_key_press), &st);
    g_signal_connect(st.win, "key-press-event", G_CALLBACK(on_key_press), &st);
    g_signal_connect(st.win, "destroy", G_CALLBACK(gtk_main_quit), NULL);

    apply_filter(&st, "");
    gtk_widget_show_all(st.win);
    gtk_widget_grab_focus(st.entry);
    gtk_main();

    g_free(st.filtered);
    g_free(st.items[0].label);
    g_free(st.items);
    return st.exit_code == 0 ? st.result_text : NULL;
}

int main(int argc, char **argv) {
    const char *prompt = "Menu";
    gboolean apps_mode = FALSE;
    gboolean run_mode = FALSE;

    for (int i = 1; i < argc; i++) {
        if ((strcmp(argv[i], "-p") == 0 || strcmp(argv[i], "--prompt") == 0) && i + 1 < argc) {
            prompt = argv[++i];
        } else if (strcmp(argv[i], "--apps") == 0) {
            apps_mode = TRUE;
        } else if (strcmp(argv[i], "--run") == 0) {
            run_mode = TRUE;
        }
    }

    g_set_prgname("zenith-menu");
    setenv("NO_AT_BRIDGE", "1", 1);
    gtk_init(&argc, &argv);

    AppState st = {0};
    st.apps_mode = apps_mode;
    st.run_mode = run_mode;
    st.exit_code = 1;

    if (apps_mode) {
        if (strcmp(prompt, "Menu") == 0)
            prompt = "Apps  ·  = calculate  ·  ? search  ·  Shift+Enter submits text";
        load_apps(&st);
    } else if (run_mode) {
        if (strcmp(prompt, "Menu") == 0) prompt = "Run";
        load_path_commands(&st);
    } else {
        load_stdin(&st);
    }

    st.filtered = g_new(int, MAX(1, st.item_count));
    st.visible_rows = MIN(MAX(st.item_count, 1), MAX_VISIBLE_ROWS);

    Palette pal;
    load_palette(&pal);
    apply_css(&pal);

    st.win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_title(GTK_WINDOW(st.win), "zenith-menu");
    gtk_window_set_decorated(GTK_WINDOW(st.win), FALSE);
    gtk_window_set_resizable(GTK_WINDOW(st.win), FALSE);
    gtk_window_set_position(GTK_WINDOW(st.win), GTK_WIN_POS_CENTER);
    gtk_window_set_default_size(
        GTK_WINDOW(st.win),
        MENU_WIDTH,
        HEADER_HEIGHT + 1 + st.visible_rows * ROW_HEIGHT + 10
    );

    GtkWidget *root = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_style_context_add_class(gtk_widget_get_style_context(root), "z-root");
    gtk_widget_add_events(root, GDK_SCROLL_MASK);
    g_signal_connect(root, "scroll-event", G_CALLBACK(on_scroll), &st);
    gtk_container_add(GTK_CONTAINER(st.win), root);

    GtkWidget *hdr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
    gtk_style_context_add_class(gtk_widget_get_style_context(hdr), "z-header");
    gtk_widget_set_size_request(hdr, -1, HEADER_HEIGHT);
    gtk_box_pack_start(GTK_BOX(root), hdr, FALSE, FALSE, 0);

    char *prompt_copy = g_strdup(prompt);
    char *sep_pos = strstr(prompt_copy, "  ·  ");
    char *hint_text = NULL;
    if (sep_pos) {
        *sep_pos = '\0';
        hint_text = sep_pos + strlen("  ·  ");
    }

    GtkWidget *prompt_lbl = gtk_label_new(prompt_copy);
    gtk_style_context_add_class(gtk_widget_get_style_context(prompt_lbl), "z-prompt");
    gtk_label_set_xalign(GTK_LABEL(prompt_lbl), 0.0f);
    gtk_box_pack_start(GTK_BOX(hdr), prompt_lbl, FALSE, FALSE, 0);

    st.entry = gtk_entry_new();
    gtk_style_context_add_class(gtk_widget_get_style_context(st.entry), "z-entry");
    gtk_entry_set_has_frame(GTK_ENTRY(st.entry), FALSE);
    gtk_box_pack_start(GTK_BOX(hdr), st.entry, TRUE, TRUE, 0);

    if (hint_text && *hint_text) {
        st.hint_label = gtk_label_new(hint_text);
        gtk_style_context_add_class(gtk_widget_get_style_context(st.hint_label), "z-hint");
        gtk_label_set_xalign(GTK_LABEL(st.hint_label), 1.0f);
        gtk_box_pack_end(GTK_BOX(hdr), st.hint_label, FALSE, FALSE, 0);
    }

    GtkWidget *sep = gtk_separator_new(GTK_ORIENTATION_HORIZONTAL);
    gtk_style_context_add_class(gtk_widget_get_style_context(sep), "z-sep");
    gtk_box_pack_start(GTK_BOX(root), sep, FALSE, FALSE, 0);

    GtkWidget *list_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_style_context_add_class(gtk_widget_get_style_context(list_box), "z-list");
    gtk_widget_set_margin_top(list_box, 4);
    gtk_widget_set_margin_bottom(list_box, 6);
    gtk_box_pack_start(GTK_BOX(root), list_box, TRUE, TRUE, 0);

    for (int i = 0; i < st.visible_rows; i++) {
        GtkWidget *eb = gtk_event_box_new();
        gtk_style_context_add_class(gtk_widget_get_style_context(eb), "z-row");
        gtk_widget_set_size_request(eb, MENU_WIDTH, ROW_HEIGHT);
        gtk_widget_add_events(eb, GDK_BUTTON_PRESS_MASK);
        g_object_set_data(G_OBJECT(eb), "row-slot", GINT_TO_POINTER(i));
        g_signal_connect(eb, "button-press-event", G_CALLBACK(on_row_click), &st);

        GtkWidget *inner = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
        GtkWidget *lbl = gtk_label_new("");
        gtk_label_set_xalign(GTK_LABEL(lbl), 0.0f);
        gtk_label_set_ellipsize(GTK_LABEL(lbl), PANGO_ELLIPSIZE_END);
        gtk_box_pack_start(GTK_BOX(inner), lbl, TRUE, TRUE, PAD_X);
        gtk_container_add(GTK_CONTAINER(eb), inner);
        gtk_box_pack_start(GTK_BOX(list_box), eb, FALSE, FALSE, 0);
        st.row_boxes[i] = eb;
        st.row_labels[i] = lbl;
    }

    g_signal_connect(st.entry, "changed", G_CALLBACK(on_entry_changed), &st);
    g_signal_connect(st.entry, "key-press-event", G_CALLBACK(on_key_press), &st);
    g_signal_connect(st.win, "key-press-event", G_CALLBACK(on_key_press), &st);
    g_signal_connect(st.win, "destroy", G_CALLBACK(gtk_main_quit), NULL);

    apply_filter(&st, "");
    gtk_widget_show_all(st.win);
    gtk_widget_grab_focus(st.entry);
    gtk_main();

    g_free(prompt_copy);

    if (st.exit_code == 0 && st.result_text != NULL) {
        if (apps_mode) {
            if (st.result_app) {
                g_app_info_launch(st.result_app, NULL, NULL, NULL);
            } else if (st.result_text[0] == '?') {
                const char *q = st.result_text + 1;
                while (*q && isspace((unsigned char)*q)) q++;
                if (*q) {
                    char *esc = g_uri_escape_string(q, NULL, FALSE);
                    char *url = g_strdup_printf("https://www.google.com/search?q=%s", esc);
                    g_app_info_launch_default_for_uri(url, NULL, NULL);
                    g_free(url);
                    g_free(esc);
                }
            } else if (st.result_text[0] == '=') {
                const char *expr = st.result_text + 1;
                while (*expr && isspace((unsigned char)*expr)) expr++;
                if (*expr) {
                    const char *argv_q[] = {"qalc", "-t", "-m", "2000", "--", expr, NULL};
                    char *qout = NULL;
                    int qstat = 0;
                    if (g_spawn_sync(NULL, (char **)argv_q, NULL, G_SPAWN_SEARCH_PATH,
                                     NULL, NULL, &qout, NULL, &qstat, NULL) &&
                        qstat == 0 && qout) {
                        char *clean = normalize_ws(qout);
                        if (*clean) {
                            char *picked = run_single_prompt("Copy result", clean);
                            if (picked && strcmp(picked, clean) == 0) {
                                const char *argv_cp[] = {"wl-copy", "--", clean, NULL};
                                g_spawn_sync(NULL, (char **)argv_cp, NULL, G_SPAWN_SEARCH_PATH,
                                             NULL, NULL, NULL, NULL, NULL, NULL);
                            }
                            g_free(picked);
                        } else {
                            g_free(run_single_prompt("Calculator", "Could not evaluate expression"));
                        }
                        g_free(clean);
                    } else {
                        g_free(run_single_prompt("Calculator", "Could not evaluate expression"));
                    }
                    g_free(qout);
                }
            }
        } else if (run_mode) {
            if (st.result_text[0] != '\0') {
                const char *argv_sway[] = {"swaymsg", "-q", "exec", "--", st.result_text, NULL};
                g_spawn_async(NULL, (char **)argv_sway, NULL, G_SPAWN_SEARCH_PATH,
                              NULL, NULL, NULL, NULL);
            }
        } else {
            printf("%s\n", st.result_text);
            fflush(stdout);
        }
    }

    for (int i = 0; i < st.item_count; i++) {
        g_free(st.items[i].label);
        if (st.items[i].app) g_object_unref(st.items[i].app);
    }
    g_free(st.items);
    g_free(st.filtered);
    g_free(st.result_text);
    return st.exit_code;
}
