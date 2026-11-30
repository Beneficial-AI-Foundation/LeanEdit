/* Thin Tcl/Tk + POSIX/Win32 bridge. Editor behavior is in EditorLean.lean.
   Built against Lean 4.35.0-rc3's C ABI and Tcl/Tk 9.0.4. */
#include <lean/lean.h>
#include <tcl.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <errno.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <tlhelp32.h>
#include <io.h>
#define EDITOR_PLATFORM "Windows"
/* Install tree: EditorLean.exe and the Tcl/Tk DLLs side by side, scripts in lib\. */
#define EDITOR_RESOURCES "\\lib"
#define EDITOR_RESOURCES_NAME "lib"
/* UTF-8 path buffers; Win32 paths reach 32767 UTF-16 units. */
#define EDITOR_PATH_MAX 32768
#else
#include <unistd.h>
#include <pthread.h>
#include <signal.h>
#define EDITOR_PATH_MAX PATH_MAX
#ifdef __APPLE__
#include <mach-o/dyld.h>
#define EDITOR_PLATFORM "macOS"
/* App bundle: Contents/MacOS/EditorLean -> Contents/Resources. */
#define EDITOR_RESOURCES "/../Resources"
#define EDITOR_RESOURCES_NAME "Contents/Resources"
#else
#include <sys/syscall.h>
#define EDITOR_PLATFORM "Linux"
/* Install tree: bin/EditorLean -> share/editorlean. */
#define EDITOR_RESOURCES "/../share/editorlean"
#define EDITOR_RESOURCES_NAME "share/editorlean"
#endif
#endif
extern int Tk_Init(Tcl_Interp *);
extern void Tk_MainLoop(void);
extern lean_object *editor_event(lean_object *);
static Tcl_Interp *interp;
static int diagnostics;
static int tracing_startup;
static FILE *diagnostic_stream;
static lean_object *failure(const char *message) {
    return lean_io_result_mk_error(lean_mk_io_user_error(lean_mk_string(message)));
}
#ifdef _WIN32
/* The thread that ran the C runtime's constructors is the process's initial thread. */
static DWORD main_thread_id;
/* Malloc'd UTF-16 copy of a UTF-8 string, or NULL (invalid UTF-8 / out of memory). */
static wchar_t *wide(const char *s) {
    int n = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, s, -1, NULL, 0);
    if (n <= 0) return NULL;
    wchar_t *w = malloc((size_t)n * sizeof(wchar_t));
    if (w && MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, s, -1, w, n) != n) { free(w); w = NULL; }
    return w;
}
/* Malloc'd UTF-8 copy of a UTF-16 string, or NULL. */
static char *narrow(const wchar_t *w) {
    int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, NULL, 0, NULL, NULL);
    if (n <= 0) return NULL;
    char *s = malloc((size_t)n);
    if (s && WideCharToMultiByte(CP_UTF8, 0, w, -1, s, n, NULL, NULL) != n) { free(s); s = NULL; }
    return s;
}
/* IO error carrying the system's message for a Win32 error code. */
static lean_object *win_failure(DWORD code) {
    wchar_t *text = NULL;
    char fallback[64];
    char *message = NULL;
    if (FormatMessageW(FORMAT_MESSAGE_ALLOCATE_BUFFER|FORMAT_MESSAGE_FROM_SYSTEM|FORMAT_MESSAGE_IGNORE_INSERTS,
                       NULL, code, 0, (LPWSTR)&text, 0, NULL) && text) {
        size_t n = wcslen(text);
        while (n && (text[n-1] == L'\r' || text[n-1] == L'\n' || text[n-1] == L' ' || text[n-1] == L'.')) text[--n] = 0;
        message = narrow(text);
        LocalFree(text);
    }
    if (!message) {
        snprintf(fallback, sizeof(fallback), "Windows error %lu", (unsigned long)code);
        return failure(fallback);
    }
    lean_object *r = failure(message);
    free(message);
    return r;
}
static void set_env(const char *name, const char *value) {
    wchar_t *n = wide(name), *v = wide(value);
    if (n && v) _wputenv_s(n, v);
    free(n); free(v);
}
static void unset_env(const char *name) { set_env(name, ""); }
static int readable(const char *path) {
    wchar_t *w = wide(path);
    int ok = w && _waccess(w, 4) == 0;
    free(w);
    return ok;
}
static unsigned long process_id(void) { return (unsigned long)GetCurrentProcessId(); }
/* Final path of an open handle (symlinks and junctions resolved), malloc'd UTF-16.
   The \\?\ prefix is kept only when the path needs it (long paths). */
static wchar_t *final_path(HANDLE h) {
    DWORD n = GetFinalPathNameByHandleW(h, NULL, 0, FILE_NAME_NORMALIZED|VOLUME_NAME_DOS);
    if (!n) return NULL;
    wchar_t *p = malloc(((size_t)n + 1) * sizeof(wchar_t));
    if (!p) { SetLastError(ERROR_NOT_ENOUGH_MEMORY); return NULL; }
    DWORD m = GetFinalPathNameByHandleW(h, p, n + 1, FILE_NAME_NORMALIZED|VOLUME_NAME_DOS);
    if (!m || m > n) { free(p); return NULL; }
    size_t len = wcslen(p);
    if (len < MAX_PATH + 8) {
        if (wcsncmp(p, L"\\\\?\\UNC\\", 8) == 0) {        /* \\?\UNC\srv\share -> \\srv\share */
            memmove(p + 2, p + 8, (len - 8 + 1) * sizeof(wchar_t));
        } else if (wcsncmp(p, L"\\\\?\\", 4) == 0 && p[5] == L':') {  /* \\?\C:\x -> C:\x */
            memmove(p, p + 4, (len - 4 + 1) * sizeof(wchar_t));
        }
    }
    return p;
}
/* Open an existing file or directory for metadata only, following links. */
static HANDLE open_existing(const wchar_t *path) {
    return CreateFileW(path, 0, FILE_SHARE_READ|FILE_SHARE_WRITE|FILE_SHARE_DELETE, NULL,
                       OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, NULL);
}
#else
static void set_env(const char *name, const char *value) { setenv(name, value, 1); }
static void unset_env(const char *name) { unsetenv(name); }
static int readable(const char *path) { return access(path, R_OK) == 0; }
static unsigned long process_id(void) { return (unsigned long)getpid(); }
#endif
/* Nonzero when the calling thread is the process's initial (OS main) thread. */
static int on_main_thread(void) {
#if defined(_WIN32)
    return GetCurrentThreadId() == main_thread_id;
#elif defined(__APPLE__)
    return pthread_main_np() != 0;
#else
    return (pid_t)syscall(SYS_gettid) == getpid();
#endif
}
/* Absolute path of the running executable, or -1 when unavailable. */
static int executable_path(char *buffer, size_t capacity) {
#if defined(_WIN32)
    static wchar_t module[EDITOR_PATH_MAX];
    DWORD n = GetModuleFileNameW(NULL, module, EDITOR_PATH_MAX);
    if (n == 0 || n >= EDITOR_PATH_MAX) return -1;
    int m = WideCharToMultiByte(CP_UTF8, 0, module, -1, buffer, (int)capacity, NULL, NULL);
    return m > 0 ? 0 : -1;
#elif defined(__APPLE__)
    uint32_t size = (uint32_t)capacity;
    return _NSGetExecutablePath(buffer,&size) == 0 ? 0 : -1;
#else
    ssize_t n = readlink("/proc/self/exe", buffer, capacity - 1);
    if (n < 0 || (size_t)n >= capacity - 1) return -1;
    buffer[n] = 0;
    return 0;
#endif
}
/* Directory holding the executable, symlinks resolved, or -1. */
static int executable_directory(const char *exe, char *buffer, size_t capacity) {
#ifdef _WIN32
    /* GetModuleFileNameW already names the loaded image; DLLs are found beside it. */
    if (strlen(exe) >= capacity) return -1;
    strcpy(buffer, exe);
    char *slash = strrchr(buffer, '\\');
#else
    (void)capacity;
    if (!realpath(exe, buffer)) return -1;
    char *slash = strrchr(buffer, '/');
#endif
    if (!slash) return -1;
    *slash = 0;
    return 0;
}
/* Log Finder launches beside the app when that directory is writable. This
   needs no Terminal and survives Tk replacing stdout/stderr with /dev/null.
   Linux desktop launchers keep stderr usable (journal/session log), and the
   install tree is often read-only, so there the log is opt-in via
   EDITORLEAN_DIAGNOSTICS only. Windows is opt-in as well. */
static void start_finder_diagnostics(const char *executable_directory) {
#ifdef __APPLE__
    if (diagnostics || isatty(STDIN_FILENO)) return;
    char path[PATH_MAX];
    if (snprintf(path,sizeof(path),"%s/../../../EditorLean-Finder-startup.log",
                 executable_directory) >= sizeof(path)) return;
    int fd = open(path,O_WRONLY|O_CREAT|O_TRUNC|O_CLOEXEC|O_NOFOLLOW,0600);
    if (fd < 0) return;
    diagnostic_stream = fdopen(fd,"w");
    if (!diagnostic_stream) { close(fd); return; }
    diagnostics = tracing_startup = 1;
#else
    (void)executable_directory;
#endif
}
static void trace_startup(const char *stage) {
    if (!diagnostics) return;
    fprintf(diagnostic_stream, "[EditorLean pid=%lu main-thread=%d] %s\n",
            process_id(), on_main_thread(), stage);
    fflush(diagnostic_stream);
}
#ifdef _WIN32
/* EditorLean.exe is a GUI-subsystem program, so a console never pops up when it
   is opened from Explorer. When it is started from a console without redirected
   output (e.g. `EditorLean.exe --self-test` in cmd/PowerShell), attach to that
   console so the test report is visible. Redirected handles are left alone. */
static void attach_parent_console(void) {
    HANDLE out = GetStdHandle(STD_OUTPUT_HANDLE);
    if (out != NULL && out != INVALID_HANDLE_VALUE) return;
    if (!AttachConsole(ATTACH_PARENT_PROCESS)) return;
    freopen("CONOUT$", "w", stdout);
    freopen("CONOUT$", "w", stderr);
}
/* Diagnostic copy of stderr, or a log file in %TEMP% when this GUI program has none. */
static FILE *open_diagnostic_stream(void) {
    HANDLE err = GetStdHandle(STD_ERROR_HANDLE);
    if (err != NULL && err != INVALID_HANDLE_VALUE) {
        int fd = _dup(_fileno(stderr));
        if (fd >= 0) { FILE *f = _fdopen(fd, "w"); if (f) return f; _close(fd); }
    }
    wchar_t temp[MAX_PATH + 1];
    DWORD n = GetTempPathW(MAX_PATH + 1, temp);
    if (!n || n + 24 > MAX_PATH) return NULL;
    wcscat(temp, L"EditorLean-startup.log");
    return _wfopen(temp, L"w");
}
#endif
/* Lean 4.35 normally moves main onto a large-stack worker. AppKit/Tk must
   instead run on the OS main thread (and X11 Tk is kept there too). Set Lean's supported switch before its
   generated main executes; this also covers Finder launches with no shell. */
__attribute__((constructor)) static void editor_configure_main_thread(void) {
#ifdef _WIN32
    main_thread_id = GetCurrentThreadId();
    attach_parent_console();
#endif
    set_env("LEAN_MAIN_USE_THREAD", "0");
    diagnostics = getenv("EDITORLEAN_DIAGNOSTICS") != NULL;
    tracing_startup = diagnostics;
    if (diagnostics) {
        /* Keep a private copy: Tk may replace the standard channels. */
#ifdef _WIN32
        diagnostic_stream = open_diagnostic_stream();
#else
        diagnostic_stream = fdopen(dup(STDERR_FILENO), "w");
#endif
        if (!diagnostic_stream) { diagnostics = 0; tracing_startup = 0; }
    }
    trace_startup("native executable entered (diagnostic build 1.0.4, " EDITOR_PLATFORM ")");
}
lean_object *editor_is_main_thread(void) {
    return lean_io_result_mk_ok(lean_box(on_main_thread()));
}
uint8_t editor_is_word(uint32_t c) {
    return c == '_' || Tcl_UniCharIsAlnum((int)c);
}
static lean_object *result(int code) {
    Tcl_Size n; const char *s = Tcl_GetStringFromObj(Tcl_GetObjResult(interp), &n);
    lean_object *value = lean_mk_string_from_bytes(s, (size_t)n);
    if (code != TCL_OK && tracing_startup) trace_startup(s);
    return code == TCL_OK ? lean_io_result_mk_ok(value) : lean_io_result_mk_error(lean_mk_io_user_error(value));
}
static int event_callback(void *unused, Tcl_Interp *ip, Tcl_Size count, Tcl_Obj *const words[]) {
    (void)unused;
    lean_object *args = lean_mk_empty_array();
    for (Tcl_Size i=1; i<count; ++i) {
        Tcl_Size n; const char *s = Tcl_GetStringFromObj(words[i], &n);
        args = lean_array_push(args, lean_mk_string_from_bytes(s, (size_t)n));
    }
    lean_object *answer = editor_event(args);
    int code = lean_io_result_is_ok(answer) ? TCL_OK : TCL_ERROR;
    if (code != TCL_OK) {
        lean_io_result_show_error(answer);
        Tcl_SetObjResult(ip, Tcl_NewStringObj("Editor action failed; see diagnostic output.", -1));
    } else Tcl_ResetResult(ip);
    lean_dec(answer);
    return code;
}
lean_object *editor_tk_init(uint8_t gui) {
    if (gui && !on_main_thread())
        return failure("EditorLean must initialize its " EDITOR_PLATFORM " GUI on the main thread.");
    static char exe[EDITOR_PATH_MAX], resolved[EDITOR_PATH_MAX], library[EDITOR_PATH_MAX], startup[EDITOR_PATH_MAX];
    startup[0] = 0;
    if (executable_path(exe,sizeof(exe)) != 0) return failure("Cannot determine the executable path.");
    if (executable_directory(exe, resolved, sizeof(resolved)) == 0) {
        if (gui) {
            start_finder_diagnostics(resolved);
            trace_startup("native GUI startup: EditorLean 1.0.4");
        }
        snprintf(library,sizeof(library),"%s" EDITOR_RESOURCES "/tcl9.0",resolved);
        if (readable(library)) set_env("TCL_LIBRARY",library);
        snprintf(library,sizeof(library),"%s" EDITOR_RESOURCES "/tk9.0",resolved);
        if (readable(library)) set_env("TK_LIBRARY",library);
        snprintf(startup,sizeof(startup),"%s" EDITOR_RESOURCES "/native-startup.tcl",resolved);
    }
    trace_startup("initializing Tcl");
    Tcl_FindExecutable(exe);
    interp = Tcl_CreateInterp();
    /* Finder (and many Linux launchers) supply /dev/null as stdin. Without a startup script Tk treats
       this as an interactive Wish session and creates a second interpreter
       and console. Our native Lean main owns startup instead. */
    if (!startup[0] || !readable(startup))
        return failure("EditorLean is missing its native-startup.tcl resource ("
                       EDITOR_RESOURCES_NAME "). Rebuild the complete application.");
    Tcl_SetStartupScript(Tcl_NewStringObj(startup,-1),"utf-8");
    unset_env("TK_CONSOLE");
    Tcl_SetVar(interp,"tcl_interactive","0",TCL_GLOBAL_ONLY);
    Tcl_SetVar(interp,"argv0",exe,TCL_GLOBAL_ONLY);
    Tcl_SetVar(interp,"argc","0",TCL_GLOBAL_ONLY);
    Tcl_SetVar(interp,"argv","",TCL_GLOBAL_ONLY);
    trace_startup("configured native noninteractive startup (no Wish console)");
    if (Tcl_Init(interp) != TCL_OK) return result(TCL_ERROR);
    trace_startup("Tcl initialized");
    Tcl_CreateObjCommand2(interp,"editor",event_callback,NULL,NULL);
    if (gui) {
        trace_startup("initializing " EDITOR_PLATFORM " Tk");
        if (Tk_Init(interp) != TCL_OK) return result(TCL_ERROR);
        trace_startup(EDITOR_PLATFORM " Tk initialized");
    }
    return lean_io_result_mk_ok(lean_box(0));
}
lean_object *editor_startup_configured(void) {
    Tcl_Obj *startup = Tcl_GetStartupScript(NULL);
    const char *interactive = Tcl_GetVar(interp,"tcl_interactive",TCL_GLOBAL_ONLY);
    const char *console = getenv("TK_CONSOLE");
    int ready = startup && readable(Tcl_GetString(startup)) &&
                interactive && strcmp(interactive,"0")==0 && !(console && console[0]);
    return lean_io_result_mk_ok(lean_box(ready));
}
lean_object *editor_tk_call(b_lean_obj_arg args) {
    size_t count = lean_array_size(args);
    if (tracing_startup && count) {
        /* Only command names; never document text or command arguments. */
        trace_startup(lean_string_cstr(lean_array_get_core(args,0)));
    }
    Tcl_Obj **words = calloc(count ? count : 1,sizeof(*words));
    if (!words) return failure("Out of memory.");
    for (size_t i=0;i<count;++i) {
        lean_object *s = lean_array_get_core(args,i);
        words[i] = Tcl_NewStringObj(lean_string_cstr(s),(Tcl_Size)lean_string_size(s)-1);
        Tcl_IncrRefCount(words[i]);
    }
    int code = Tcl_EvalObjv(interp,(Tcl_Size)count,words,TCL_EVAL_GLOBAL);
    lean_object *answer = result(code);
    for (size_t i=0;i<count;++i) Tcl_DecrRefCount(words[i]);
    free(words); return answer;
}
lean_object *editor_tk_eval(b_lean_obj_arg script) {
    return result(Tcl_EvalEx(interp,lean_string_cstr(script),(Tcl_Size)lean_string_size(script)-1,TCL_EVAL_GLOBAL));
}
lean_object *editor_tk_words(b_lean_obj_arg value) {
    Tcl_Obj *object = Tcl_NewStringObj(lean_string_cstr(value),(Tcl_Size)lean_string_size(value)-1);
    Tcl_IncrRefCount(object);
    Tcl_Size count; Tcl_Obj **words;
    if (Tcl_ListObjGetElements(interp,object,&count,&words) != TCL_OK) { Tcl_DecrRefCount(object); return result(TCL_ERROR); }
    lean_object *args = lean_mk_empty_array();
    for (Tcl_Size i=0;i<count;++i) {
        Tcl_Size n; const char *s = Tcl_GetStringFromObj(words[i],&n);
        args = lean_array_push(args,lean_mk_string_from_bytes(s,(size_t)n));
    }
    Tcl_DecrRefCount(object);
    return lean_io_result_mk_ok(args);
}
lean_object *editor_tk_loop(void) {
    trace_startup("window construction finished; entering GUI event loop");
    tracing_startup = 0;
    Tk_MainLoop();
    trace_startup("GUI event loop exited");
    return lean_io_result_mk_ok(lean_box(0));
}
#ifdef _WIN32
/* Atomic replacement on Windows. The target is resolved to its final path, so
   saving through a symbolic link or junction replaces the file it points to
   and leaves the link in place (as rename(2) of realpath does on POSIX). The
   bytes are staged in a new file beside it and flushed to disk; an existing
   file is then swapped with ReplaceFileW, which keeps its attributes, ACL and
   creation time (the counterpart of fchmod on POSIX); a new file is moved into
   place with MoveFileExW(REPLACE_EXISTING|WRITE_THROUGH). */
lean_object *editor_atomic_write(b_lean_obj_arg path, b_lean_obj_arg bytes) {
    wchar_t *requested = wide(lean_string_cstr(path));
    if (!requested) return failure("The filename is not valid UTF-8.");
    wchar_t *target = NULL, *temp = NULL;
    HANDLE file = INVALID_HANDLE_VALUE;
    DWORD error = 0;
    int exists = 0;
    HANDLE probe = open_existing(requested);
    if (probe != INVALID_HANDLE_VALUE) {
        BY_HANDLE_FILE_INFORMATION info;
        exists = 1;
        target = final_path(probe);
        if (!target) error = GetLastError();
        else if (GetFileInformationByHandle(probe, &info) && (info.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY))
            error = ERROR_DIRECTORY_NOT_SUPPORTED;
        CloseHandle(probe);
        if (error) goto fail;
    } else {
        error = GetLastError();
        if (error != ERROR_FILE_NOT_FOUND) goto fail;
        error = 0;
        DWORD n = GetFullPathNameW(requested, 0, NULL, NULL);
        target = n ? malloc((size_t)n * sizeof(wchar_t)) : NULL;
        if (!target || !GetFullPathNameW(requested, n, target, NULL)) { error = target ? GetLastError() : ERROR_NOT_ENOUGH_MEMORY; goto fail; }
    }
    size_t length = wcslen(target);
    temp = malloc((length + 32) * sizeof(wchar_t));
    if (!temp) { error = ERROR_NOT_ENOUGH_MEMORY; goto fail; }
    static volatile LONG counter;
    for (int attempt = 0; attempt < 100 && file == INVALID_HANDLE_VALUE; ++attempt) {
        unsigned long long seed = GetTickCount64() ^ ((unsigned long long)GetCurrentProcessId() << 20)
                                  ^ ((unsigned long long)InterlockedIncrement(&counter) * 0x9E3779B97F4A7C15ull);
        swprintf(temp, length + 32, L"%ls.editor-%06llx", target, (seed ^ (seed >> 29)) & 0xffffffull);
        file = CreateFileW(temp, GENERIC_WRITE, 0, NULL, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, NULL);
        if (file == INVALID_HANDLE_VALUE && GetLastError() != ERROR_FILE_EXISTS && GetLastError() != ERROR_ALREADY_EXISTS) break;
    }
    if (file == INVALID_HANDLE_VALUE) { error = GetLastError(); free(temp); temp = NULL; goto fail; }
    const uint8_t *data = lean_sarray_cptr(bytes);
    size_t size = lean_sarray_size(bytes), done = 0;
    while (done < size) {
        DWORD chunk = size - done > (1u << 30) ? (1u << 30) : (DWORD)(size - done), written = 0;
        if (!WriteFile(file, data + done, chunk, &written, NULL) || written == 0) { error = GetLastError(); goto fail; }
        done += written;
    }
    if (!FlushFileBuffers(file)) { error = GetLastError(); goto fail; }
    if (!CloseHandle(file)) { file = INVALID_HANDLE_VALUE; error = GetLastError(); goto fail; }
    file = INVALID_HANDLE_VALUE;
    int replaced = 0;
    if (exists) {
        replaced = ReplaceFileW(target, temp, NULL, REPLACEFILE_IGNORE_MERGE_ERRORS|REPLACEFILE_IGNORE_ACL_ERRORS, NULL, NULL);
        /* Deleted after the check: fall through to a plain move, as rename(2) would. */
        if (!replaced && GetLastError() != ERROR_FILE_NOT_FOUND) { error = GetLastError(); goto fail; }
    }
    if (!replaced && !MoveFileExW(temp, target, MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH)) { error = GetLastError(); goto fail; }
    free(requested); free(target); free(temp);
    return lean_io_result_mk_ok(lean_box(0));
fail:
    if (file != INVALID_HANDLE_VALUE) CloseHandle(file);
    if (temp) DeleteFileW(temp);
    free(requested); free(target); free(temp);
    return win_failure(error);
}
/* Terminate a process and all of its descendants (a shell command started
   through cmd.exe and whatever it ran). POSIX uses setsid + a process group. */
lean_object *editor_kill_tree(uint32_t root) {
    HANDLE snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snapshot == INVALID_HANDLE_VALUE) return win_failure(GetLastError());
    size_t capacity = 256, count = 0;
    PROCESSENTRY32W *all = malloc(capacity * sizeof(*all));
    PROCESSENTRY32W entry; entry.dwSize = sizeof(entry);
    for (BOOL more = all && Process32FirstW(snapshot, &entry); more; more = Process32NextW(snapshot, &entry)) {
        if (count == capacity) {
            PROCESSENTRY32W *grown = realloc(all, 2 * capacity * sizeof(*all));
            if (!grown) break;
            all = grown; capacity *= 2;
        }
        all[count++] = entry;
    }
    CloseHandle(snapshot);
    if (!all) return failure("Out of memory.");
    /* Breadth-first list of the tree's process ids, the root first. */
    DWORD *tree = malloc((count + 1) * sizeof(DWORD));
    if (!tree) { free(all); return failure("Out of memory."); }
    size_t size = 0;
    tree[size++] = root;
    for (size_t i = 0; i < size; ++i)
        for (size_t j = 0; j < count; ++j)
            if (all[j].th32ParentProcessID == tree[i] && all[j].th32ProcessID != root && size <= count) {
                int seen = 0;
                for (size_t k = 0; k < size; ++k) if (tree[k] == all[j].th32ProcessID) { seen = 1; break; }
                if (!seen) tree[size++] = all[j].th32ProcessID;
            }
    free(all);
    for (size_t i = 0; i < size; ++i) {
        HANDLE h = OpenProcess(PROCESS_TERMINATE, FALSE, tree[i]);
        if (h) { TerminateProcess(h, 1); CloseHandle(h); }
    }
    free(tree);
    return lean_io_result_mk_ok(lean_box(0));
}
#else
lean_object *editor_atomic_write(b_lean_obj_arg path, b_lean_obj_arg bytes) {
    const char *target = lean_string_cstr(path);
    char temp[PATH_MAX];
    if (snprintf(temp,sizeof(temp),"%s.editor-XXXXXX",target) >= sizeof(temp)) return failure("Filename too long.");
    int fd = mkstemp(temp);
    if (fd < 0) return failure(strerror(errno));
    struct stat st;
    if (stat(target,&st)==0 && fchmod(fd,st.st_mode & 0777)<0) goto fail;
    size_t size = lean_sarray_size(bytes), done=0;
    while (done<size) {
        ssize_t n = write(fd,lean_sarray_cptr(bytes)+done,size-done);
        if (n<0 && errno==EINTR) continue;
        if (n<=0) goto fail;
        done+=(size_t)n;
    }
    if (fsync(fd)<0) goto fail;
    if (close(fd)<0) { fd=-1; goto fail; }
    fd=-1;
    if (rename(temp,target)<0) goto fail;
    return lean_io_result_mk_ok(lean_box(0));
fail:;
    int error=errno;
    if (fd>=0) close(fd);
    unlink(temp);
    return failure(strerror(error));
}
/* POSIX counterpart of the Windows process-tree kill; the Lean code uses
   Child.kill on the setsid process group there instead. */
lean_object *editor_kill_tree(uint32_t root) {
    if (kill(-(pid_t)root, SIGKILL) < 0 && kill((pid_t)root, SIGKILL) < 0) return failure(strerror(errno));
    return lean_io_result_mk_ok(lean_box(0));
}
#endif
