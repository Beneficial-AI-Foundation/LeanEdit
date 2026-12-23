/* Thin Tcl/Tk + POSIX/Win32 bridge. Editor behavior is in LeanEdit.lean.
   Built against Lean 4.35.0-rc3's C ABI and Tcl/Tk 9.0.4, for macOS (Aqua),
   Linux (X11) and Windows. */
#ifdef __linux__
#define _GNU_SOURCE   /* syscall, arc4random, O_DIRECTORY, fstatat with strict -std flags */
#endif
#include <lean/lean.h>
#include <tcl.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <errno.h>
#include <limits.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <tlhelp32.h>
#include <io.h>
#define EDITOR_PLATFORM "Windows"
/* Install tree: LeanEdit.exe and the Tcl/Tk DLLs side by side, scripts in lib\. */
#define EDITOR_RESOURCES "\\lib"
#define EDITOR_RESOURCES_NAME "lib"
/* UTF-8 path buffers; Win32 paths reach 32767 UTF-16 units. */
#define EDITOR_PATH_MAX 32768
#else
#include <unistd.h>
#include <sys/resource.h>
#include <pthread.h>
#include <signal.h>
#define EDITOR_PATH_MAX PATH_MAX
#ifdef __APPLE__
#include <sys/mount.h>
#include <mach-o/dyld.h>
#include <copyfile.h>
#define EDITOR_PLATFORM "macOS"
/* App bundle: Contents/MacOS/LeanEdit -> Contents/Resources. */
#define EDITOR_RESOURCES "/../Resources"
#define EDITOR_RESOURCES_NAME "Contents/Resources"
#else
#include <sys/syscall.h>
#include <sys/vfs.h>
#include <sys/xattr.h>
#define EDITOR_PLATFORM "Linux"
/* Install tree: bin/LeanEdit -> share/leanedit. */
#define EDITOR_RESOURCES "/../share/leanedit"
#define EDITOR_RESOURCES_NAME "share/leanedit"
#endif
#endif
extern int Tk_Init(Tcl_Interp *);
extern void Tk_MainLoop(void);
extern lean_object *editor_event(lean_object *);
extern uint8_t editor_file_allowed(uint8_t, uint8_t, uint8_t, size_t);
extern uint8_t editor_write_allowed(uint8_t, uint8_t, uint8_t);
extern lean_object *editor_private_clipboard(lean_object *, lean_object *);
extern uint8_t editor_preferences_path_allowed(lean_object *, lean_object *);
extern uint8_t editor_preferences_payload_allowed(lean_object *);
static Tcl_Interp *interp;
static int gui_test_mode;
/* Never create automatic diagnostic files or log document/error contents. */
static void trace_startup(const char *stage) { (void)stage; }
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
/* Malloc'd UTF-8 value of an environment variable, or NULL. */
static char *env_utf8(const char *name) {
    wchar_t *n = wide(name);
    const wchar_t *v = n ? _wgetenv(n) : NULL;
    free(n);
    return v && *v ? narrow(v) : NULL;
}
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
static char *env_utf8(const char *name) {
    const char *v = getenv(name);
    return v ? strdup(v) : NULL;
}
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
#ifdef _WIN32
/* LeanEdit.exe is a GUI-subsystem program, so a console never pops up when it
   is opened from Explorer. When it is started from a console without redirected
   output (e.g. `LeanEdit.exe --self-test` in cmd/PowerShell), attach to that
   console so the test report is visible. Redirected handles are left alone.
   Nothing is written to a file. */
static void attach_parent_console(void) {
    HANDLE out = GetStdHandle(STD_OUTPUT_HANDLE);
    if (out != NULL && out != INVALID_HANDLE_VALUE) return;
    if (!AttachConsole(ATTACH_PARENT_PROCESS)) return;
    freopen("CONOUT$", "w", stdout);
    freopen("CONOUT$", "w", stderr);
}
#endif
/* AppKit/Tk must execute on the OS main thread (and X11/Win32 Tk is kept there too).
   Lean 4.35 normally moves main onto a large-stack worker; set its supported switch
   before the generated main executes. This also covers Finder launches with no shell. */
__attribute__((constructor)) static void editor_configure_main_thread(void) {
#ifdef _WIN32
    main_thread_id = GetCurrentThreadId();
    attach_parent_console();
    /* LeanEdit.lean keeps its preferences below HOME. Windows calls the user's
       folder USERPROFILE and normally leaves HOME unset. */
    char *home = env_utf8("HOME"), *profile = home ? NULL : env_utf8("USERPROFILE");
    if (profile) set_env("HOME", profile);
    free(home); free(profile);
#endif
    set_env("LEAN_MAIN_USE_THREAD", "0");
}
/* The GUI self-test prints a PASS/FAIL report, which must survive Tk's stdio
   redirect when stdin is /dev/null (CI, launchd, non-interactive shells). */
lean_object *editor_enable_gui_test_mode(void) {
    gui_test_mode = 1;
    return lean_io_result_mk_ok(lean_box(0));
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
        Tcl_SetObjResult(ip, Tcl_NewStringObj("Editor action failed.", -1));
    } else Tcl_ResetResult(ip);
    lean_dec(answer);
    return code;
}
/* This command communicates only with Lean's in-process clipboard reference. */
static int private_clipboard_callback(void *unused, Tcl_Interp *ip, Tcl_Size count, Tcl_Obj *const args[]) {
    (void)unused;
    if (count!=3) { Tcl_WrongNumArgs(ip,1,args,"operation value"); return TCL_ERROR; }
    Tcl_Size n, m;
    const char *op=Tcl_GetStringFromObj(args[1],&n);
    const char *value=Tcl_GetStringFromObj(args[2],&m);
    if (n>16 || m>8*1024*1024) {
        Tcl_SetObjResult(ip,Tcl_NewStringObj("Private clipboard input exceeds the limit.",-1));
        return TCL_ERROR;
    }
    lean_object *answer=editor_private_clipboard(lean_mk_string_from_bytes(op,(size_t)n),
                                               lean_mk_string_from_bytes(value,(size_t)m));
    int code=lean_io_result_is_ok(answer) ? TCL_OK : TCL_ERROR;
    if (code==TCL_OK) {
        lean_object *text=lean_io_result_get_value(answer);
        Tcl_SetObjResult(ip,Tcl_NewStringObj(lean_string_cstr(text),(Tcl_Size)lean_string_size(text)-1));
    } else Tcl_SetObjResult(ip,Tcl_NewStringObj("Private clipboard operation failed or exceeded its limit.",-1));
    lean_dec(answer);
    return code;
}
lean_object *editor_tk_init(uint8_t gui) {
    if (gui && !on_main_thread())
        return failure("LeanEdit must initialize its " EDITOR_PLATFORM " GUI on the main thread.");
    static char exe[EDITOR_PATH_MAX], resolved[EDITOR_PATH_MAX], library[EDITOR_PATH_MAX], startup[EDITOR_PATH_MAX];
    startup[0] = 0;
    if (executable_path(exe,sizeof(exe)) != 0) return failure("Cannot determine the executable path.");
    if (executable_directory(exe, resolved, sizeof(resolved)) == 0) {
        if (gui) trace_startup("native GUI startup: LeanEdit 1.4.3");
        snprintf(library,sizeof(library),"%s" EDITOR_RESOURCES "/tcl9.0",resolved);
        if (readable(library)) set_env("TCL_LIBRARY",library);
        snprintf(library,sizeof(library),"%s" EDITOR_RESOURCES "/tk9.0",resolved);
        if (readable(library)) set_env("TK_LIBRARY",library);
        snprintf(startup,sizeof(startup),"%s" EDITOR_RESOURCES "/native-startup.tcl",resolved);
    }
    trace_startup("initializing Tcl");
    Tcl_FindExecutable(exe);
    interp = Tcl_CreateInterp();
    Tcl_CreateObjCommand2(interp,"leanedit_private_clipboard",private_clipboard_callback,NULL,NULL);
    /* Finder (and many Linux launchers) supply /dev/null as stdin. Without a startup
       script Tk treats this as an interactive Wish session and creates a second
       interpreter and console. Our native Lean main owns startup instead. */
    if (!startup[0] || !readable(startup))
        return failure("LeanEdit is missing its native-startup.tcl resource ("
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
        trace_startup("initializing Tk");
#ifdef _WIN32
        int code = Tk_Init(interp);
#else
        /* With stdin at /dev/null, macOS Tk sends stdout/stderr to /dev/null.
           Restore them in test mode so results and failures stay visible. */
        int saved_out = -1, saved_err = -1;
        if (gui_test_mode) {
            fflush(stdout); fflush(stderr);
            saved_out = dup(STDOUT_FILENO); saved_err = dup(STDERR_FILENO);
        }
        int code = Tk_Init(interp);
        if (saved_out >= 0) { fflush(stdout); dup2(saved_out, STDOUT_FILENO); close(saved_out); }
        if (saved_err >= 0) { fflush(stderr); dup2(saved_err, STDERR_FILENO); close(saved_err); }
#endif
        if (code != TCL_OK) return result(TCL_ERROR);
        trace_startup("Tk initialized");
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
    size_t count = lean_array_size(args), total = 0;
    if (count > 1024) return failure("Too many widget arguments.");
    for (size_t i=0;i<count;++i) {
        size_t n=lean_string_size(lean_array_get_core(args,i))-1;
        if (n > 32*1024*1024-total) return failure("Widget arguments exceed the 32 MiB limit.");
        total+=n;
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
    Tk_MainLoop();
    trace_startup("GUI event loop exited");
    return lean_io_result_mk_ok(lean_box(0));
}

static int valid_path(b_lean_obj_arg path) {
    return strlen(lean_string_cstr(path)) == lean_string_size(path)-1;
}
static lean_object *file_policy_error(void) {
    return failure("File rejected: use a regular file of at most 16 MiB on a local volume in Local mode.");
}
/* The same decision as before, with the reason that applies (#43). */
static lean_object *read_policy_error(uint8_t local_only, uint8_t local, int regular) {
    if (!regular) return failure("This is not a regular file (for example a folder, device or pipe), so it cannot be opened.");
    if (local_only && !local) return failure("The file is on a network or cloud volume. Local mode opens only files on this computer; turn off Local mode to open it.");
    return failure("The file is larger than 16 MiB, LeanEdit's limit, so it was not opened.");
}
/* The authorization checks every application-owned write repeats natively: the
   proved Lean write gate, and for preferences the fixed file below HOME (on Windows
   the profile folder, see editor_configure_main_thread) with a canonical settings
   payload. NULL when the write may proceed. */
static lean_object *write_policy_error(b_lean_obj_arg path, b_lean_obj_arg bytes,
                                       uint8_t kind, uint8_t user_save, uint8_t preferences_on) {
    if (!editor_write_allowed(kind,user_save,preferences_on))
        return failure("File write was not authorized by Save or enabled preferences.");
    if (!valid_path(path)) return failure("A filename cannot contain NUL.");
    if (kind==1) {
        char *home=env_utf8("HOME");
        if (!home) return failure("Cannot locate the preferences folder.");
        lean_inc(path);
        uint8_t fixed=editor_preferences_path_allowed((lean_object *)path,lean_mk_string(home));
        free(home);
        if (!fixed) return failure("Preferences may only be written to the LeanEdit preferences file.");
        if (lean_sarray_size(bytes)>4096) return failure("Preferences exceed the 4 KiB limit.");
        lean_inc(bytes);
        if (!editor_preferences_payload_allowed((lean_object *)bytes))
            return failure("Preferences payload is not a canonical settings record.");
    }
    return NULL;
}
static lean_object *some_bytes(const unsigned char *buffer, size_t used) {
    lean_object *bytes=lean_alloc_sarray(1,used,used);
    if (used) memcpy(lean_sarray_cptr(bytes),buffer,used);
    lean_object *some=lean_alloc_ctor(1,1,0); lean_ctor_set(some,0,bytes);
    return lean_io_result_mk_ok(some);
}
#ifdef _WIN32
/* A file or folder handle is on a local volume unless it resolves to a UNC
   path or to a volume Windows reports as a network drive (DRIVE_REMOTE). */
static int handle_is_local(HANDLE h) {
    wchar_t *path = final_path(h);
    if (!path) return 0;
    int local = 0;
    if (wcsncmp(path, L"\\\\", 2) != 0 || wcsncmp(path, L"\\\\?\\", 4) == 0) {
        size_t n = wcslen(path) + 1;
        wchar_t *volume = malloc(n * sizeof(wchar_t));
        if (volume && GetVolumePathNameW(path, volume, (DWORD)n))
            local = wcsncmp(volume, L"\\\\?\\UNC\\", 8) != 0 && GetDriveTypeW(volume) != DRIVE_REMOTE;
        free(volume);
    }
    free(path);
    return local;
}
/* As on POSIX: the admission decision is the proved Lean fileAllowed function,
   applied to the opened handle (a regular disk file, its size and its volume),
   so a later path lookup cannot change the inspected file. */
lean_object *editor_read_file(b_lean_obj_arg path, size_t limit, uint8_t local_only) {
    if (!valid_path(path)) return failure("A filename cannot contain NUL.");
    if (limit > 16*1024*1024) limit=16*1024*1024;
    wchar_t *name = wide(lean_string_cstr(path));
    if (!name) return failure("The filename is not valid UTF-8.");
    HANDLE h = CreateFileW(name, GENERIC_READ, FILE_SHARE_READ|FILE_SHARE_WRITE|FILE_SHARE_DELETE, NULL,
                           OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    free(name);
    if (h == INVALID_HANDLE_VALUE) {
        DWORD e = GetLastError();
        if (e == ERROR_FILE_NOT_FOUND || e == ERROR_PATH_NOT_FOUND) return lean_io_result_mk_ok(lean_box(0));
        return win_failure(e);
    }
    BY_HANDLE_FILE_INFORMATION info;
    LARGE_INTEGER size;
    int regular = GetFileType(h) == FILE_TYPE_DISK && GetFileInformationByHandle(h, &info) &&
                  !(info.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) && GetFileSizeEx(h, &size);
    uint8_t local = regular && handle_is_local(h);
    if (!regular || size.QuadPart < 0 || (uint64_t)size.QuadPart > SIZE_MAX ||
        !editor_file_allowed(local_only, local, 1, (size_t)size.QuadPart) ||
        (uint64_t)size.QuadPart > limit) { CloseHandle(h); return read_policy_error(local_only, local, regular); }
    /* At most limit+1 bytes, even if a concurrent writer grows the file. */
    size_t capacity=(size_t)size.QuadPart+1, used=0;
    unsigned char *buffer=malloc(capacity);
    if (!buffer) { CloseHandle(h); return failure("Insufficient memory for the file buffer."); }
    for (;;) {
        if (used==capacity) {
            if (used>limit) { free(buffer); CloseHandle(h); return file_policy_error(); }
            size_t next=capacity > (limit+1)/2 ? limit+1 : capacity*2;
            unsigned char *grown=realloc(buffer,next);
            if (!grown) { free(buffer); CloseHandle(h); return failure("Insufficient memory for the file buffer."); }
            buffer=grown; capacity=next;
        }
        DWORD want = capacity-used > (1u<<30) ? (1u<<30) : (DWORD)(capacity-used), got = 0;
        if (!ReadFile(h, buffer+used, want, &got, NULL)) {
            DWORD e = GetLastError(); free(buffer); CloseHandle(h); return win_failure(e);
        }
        if (!got) break;
        used+=got;
        if (used>limit || !editor_file_allowed(local_only,local,1,used)) {
            free(buffer); CloseHandle(h); return file_policy_error();
        }
    }
    CloseHandle(h);
    lean_object *answer = some_bytes(buffer, used);
    free(buffer);
    return answer;
}
/* Atomic replacement on Windows. The target is resolved to its final path, so
   saving through a symbolic link or junction replaces the file it points to
   and leaves the link in place (as rename(2) of realpath does on POSIX). The
   bytes are staged in a new file beside it and flushed to disk; an existing
   file is then swapped with ReplaceFileW, which keeps its attributes, ACL and
   creation time (the counterpart of fchmod on POSIX); a new file is moved into
   place with MoveFileExW(REPLACE_EXISTING|WRITE_THROUGH). */
lean_object *editor_atomic_write(b_lean_obj_arg path, b_lean_obj_arg bytes, uint8_t local_only,
                                 uint8_t kind, uint8_t user_save, uint8_t preferences_on) {
    lean_object *refused = write_policy_error(path, bytes, kind, user_save, preferences_on);
    if (refused) return refused;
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
    /* The folder that will hold the file decides the Local-mode volume check. */
    {
        size_t length = wcslen(target);
        wchar_t *parent = malloc((length + 1) * sizeof(wchar_t));
        if (!parent) { error = ERROR_NOT_ENOUGH_MEMORY; goto fail; }
        wcscpy(parent, target);
        wchar_t *slash = wcsrchr(parent, L'\\');
        if (slash) slash[slash > parent && slash[-1] != L':' ? 0 : 1] = 0;
        HANDLE folder = open_existing(parent);
        free(parent);
        if (folder == INVALID_HANDLE_VALUE) { error = GetLastError(); goto fail; }
        uint8_t local = handle_is_local(folder);
        CloseHandle(folder);
        if (!editor_file_allowed(local_only, local, 1, lean_sarray_size(bytes))) {
            free(requested); free(target);
            return file_policy_error();
        }
    }
    size_t length = wcslen(target);
    temp = malloc((length + 32) * sizeof(wchar_t));
    if (!temp) { error = ERROR_NOT_ENOUGH_MEMORY; goto fail; }
    static volatile LONG counter;
    for (int attempt = 0; attempt < 100 && file == INVALID_HANDLE_VALUE; ++attempt) {
        unsigned long long seed = GetTickCount64() ^ ((unsigned long long)GetCurrentProcessId() << 20)
                                  ^ ((unsigned long long)InterlockedIncrement(&counter) * 0x9E3779B97F4A7C15ull);
        swprintf(temp, length + 32, L"%ls.leanedit-%06llx", target, (seed ^ (seed >> 29)) & 0xffffffull);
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
/* LeanEdit.lean starts programs by their POSIX names. build.py compiles the Windows
   app with -Dlean_io_process_spawn=editor_process_spawn, so every start passes here:
       /bin/sh -c COMMAND   runs   cmd.exe /d /s /c "COMMAND"
       xdg-open FILE        runs   explorer.exe FILE   (the default browser for .html)
   Anything else is passed on unchanged. Whether a command may start at all (Local
   mode) is decided in the Lean code before this point.
   Quotes, pipes, redirections and %VARIABLES% in COMMAND keep cmd's meaning: Lean's
   Windows spawn escapes each argument for C runtime parsing (\"), which cmd does not
   understand, but writes the program name verbatim inside quotes, so the switches and
   the command follow the program name. The native self-tests run quoted, redirected
   and failing commands through this path. */
extern lean_object *lean_io_process_spawn(lean_object *args);
lean_object *editor_process_spawn(lean_object *args) {
    /* IO.Process.SpawnArgs: stdio, cmd, args, cwd, env; then the inheritEnv and setsid bytes. */
    enum { STDIO, CMD, ARGS, CWD, ENV, OBJECTS, FLAGS = 2 };
    const char *program = lean_string_cstr(lean_ctor_get(args, CMD));
    lean_object *argv = lean_ctor_get(args, ARGS), *cmd, *rest;
    if (!strcmp(program, "/bin/sh") && lean_array_size(argv) == 2 &&
        !strcmp(lean_string_cstr(lean_array_get_core(argv, 0)), "-c")) {
        cmd = lean_string_append(lean_mk_string("cmd.exe\" /d /s /c \""), lean_array_get_core(argv, 1));
        rest = lean_mk_empty_array();
    } else if (!strcmp(program, "xdg-open")) {
        cmd = lean_mk_string("explorer.exe");
        rest = argv;
        lean_inc(rest);
    } else return lean_io_process_spawn(args);
    lean_object *mapped = lean_alloc_ctor(0, OBJECTS, FLAGS);
    for (unsigned i = 0; i < OBJECTS; ++i) {
        lean_object *field = i == CMD ? cmd : i == ARGS ? rest : lean_ctor_get(args, i);
        if (i != CMD && i != ARGS) lean_inc(field);
        lean_ctor_set(mapped, i, field);
    }
    for (unsigned i = 0; i < FLAGS; ++i)
        lean_ctor_set_uint8(mapped, OBJECTS * sizeof(void *) + i, lean_ctor_get_uint8(args, OBJECTS * sizeof(void *) + i));
    lean_dec(args);
    return lean_io_process_spawn(mapped);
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
/* Whether an open file or folder lives on a local volume. macOS marks local
   file systems MNT_LOCAL. Linux has no such flag, so network and FUSE file
   systems (NFS, SMB/CIFS, AFS, Coda, Ceph, Lustre, 9P, NCP, and FUSE mounts
   such as sshfs, rclone or GVfs) count as remote; everything else is local. */
static int fd_is_local(int fd, int *local) {
    struct statfs fs;
    if (fstatfs(fd,&fs)<0) return -1;
#ifdef __APPLE__
    *local=(fs.f_flags & MNT_LOCAL)!=0;
#else
    static const unsigned long remote[] = {
        0x6969,      /* NFS */          0x517B,      /* SMB */
        0xFF534D42,  /* CIFS */         0xFE534D42,  /* SMB2 */
        0x5346414F,  /* AFS */          0x6B414653,  /* kAFS */
        0x73757245,  /* Coda */         0x00C36400,  /* Ceph */
        0x0BD00BD0,  /* Lustre */       0x01021997,  /* 9P */
        0x564C,      /* NCP */          0x65735546,  /* FUSE */
    };
    *local=1;
    for (size_t i=0;i<sizeof(remote)/sizeof(*remote);++i)
        if ((unsigned long)(uint32_t)fs.f_type==remote[i]) *local=0;
#endif
    return 0;
}
/* The admission decision is compiled from the proved Lean fileAllowed function.
   Descriptor checks prevent a later path lookup from changing the inspected file. */
lean_object *editor_read_file(b_lean_obj_arg path, size_t limit, uint8_t local_only) {
    if (!valid_path(path)) return failure("A filename cannot contain NUL.");
    if (limit > 16*1024*1024) limit=16*1024*1024;
    int fd=open(lean_string_cstr(path),O_RDONLY|O_NONBLOCK|O_CLOEXEC);
    if (fd<0) {
        if (errno==ENOENT) return lean_io_result_mk_ok(lean_box(0));
        return failure(strerror(errno));
    }
    struct stat st; int is_local;
    if (fstat(fd,&st)<0 || fd_is_local(fd,&is_local)<0) { int e=errno; close(fd); return failure(strerror(e)); }
    uint8_t local=is_local!=0;
    if (st.st_size<0 || (uint64_t)st.st_size>SIZE_MAX ||
        !editor_file_allowed(local_only,local,S_ISREG(st.st_mode),(size_t)st.st_size) ||
        (uint64_t)st.st_size>limit) { close(fd); return read_policy_error(local_only,local,S_ISREG(st.st_mode)); }
    /* At most limit+1 bytes, even if a concurrent writer grows the file. */
    size_t capacity=(size_t)st.st_size+1, used=0;
    unsigned char *buffer=malloc(capacity);
    if (!buffer) { close(fd); return failure("Insufficient memory for the file buffer."); }
    for (;;) {
        if (used==capacity) {
            if (used>limit) { free(buffer); close(fd); return file_policy_error(); }
            size_t next=capacity > (limit+1)/2 ? limit+1 : capacity*2;
            unsigned char *grown=realloc(buffer,next);
            if (!grown) { free(buffer); close(fd); return failure("Insufficient memory for the file buffer."); }
            buffer=grown; capacity=next;
        }
        ssize_t n=read(fd,buffer+used,capacity-used);
        if (n<0 && errno==EINTR) continue;
        if (n<0) { int e=errno; free(buffer); close(fd); return failure(strerror(e)); }
        if (!n) break;
        used+=(size_t)n;
        if (used>limit || !editor_file_allowed(local_only,local,1,used)) {
            free(buffer); close(fd); return file_policy_error();
        }
    }
    close(fd);
    lean_object *answer=some_bytes(buffer,used);
    free(buffer);
    return answer;
}

/* The umask, read once at startup: umask(2) can only be read by setting it. */
static mode_t editor_umask;
__attribute__((constructor)) static void editor_read_umask(void) {
    editor_umask=umask(022); umask(editor_umask);
}
/* Best effort: give the staged file the replaced file's group, extended
   attributes and ACL (Linux keeps the ACL in system.posix_acl_access), so a
   save does not take away other people's access. Failures are ignored: the
   user may not be allowed to set them, and the text itself must still be saved. */
static void copy_metadata(int dir, const char *name, int fd, const struct stat *st) {
    if (fchown(fd,(uid_t)-1,st->st_gid)<0) { /* not in that group */ }
    int src=openat(dir,name,O_RDONLY|O_NOFOLLOW|O_NONBLOCK|O_CLOEXEC);
    if (src<0) return;
#ifdef __APPLE__
    fcopyfile(src,fd,NULL,COPYFILE_XATTR|COPYFILE_ACL);
#else
    ssize_t n=flistxattr(src,NULL,0);
    char *names=n>0 ? malloc((size_t)n) : NULL;
    if (names && (n=flistxattr(src,names,(size_t)n))>0) {
        for (char *k=names;k<names+n;k+=strlen(k)+1) {
            ssize_t m=fgetxattr(src,k,NULL,0);
            if (m<0 || m>65536) continue;
            char *value=malloc(m ? (size_t)m : 1);
            if (!value) continue;
            if ((m=fgetxattr(src,k,value,(size_t)m))>=0) fsetxattr(fd,k,value,(size_t)m,0);
            free(value);
        }
    }
    free(names);
#endif
    close(src);
}
/* Start at offset zero on both the first attempt and a possible rollback.
   The caller needs to know if a failed write could have changed any bytes. */
static int write_contents(int fd, const unsigned char *data, size_t size, int *changed) {
    size_t done=0;
    while (done<size) {
        ssize_t n=pwrite(fd,data+done,size-done,(off_t)done);
        if (n<0 && errno==EINTR) continue;
        if (n<0) return -1;
        if (!n) { errno=EIO; return -1; }
        *changed=1;
        done+=(size_t)n;
    }
    if (ftruncate(fd,(off_t)size)<0) return -1;
    *changed=1;
    return fsync(fd);
}

enum save_state { UNCHANGED, RESTORED, UNCERTAIN, SAVED };

/* Replacing the inode would break hard links or require directory rights.
   Keep a bounded, in-memory copy of the actual destination, which can differ
   from the document we opened (Save As or an authorized overwrite). */
static enum save_state save_in_place(int fd, size_t old_size, const unsigned char *data, size_t size) {
    struct rlimit limit;
    if (getrlimit(RLIMIT_FSIZE,&limit)<0) return UNCHANGED;
    if (limit.rlim_cur!=RLIM_INFINITY && (size>limit.rlim_cur || old_size>limit.rlim_cur)) {
        errno=EFBIG;
        return UNCHANGED;
    }
    unsigned char *old=malloc(old_size ? old_size : 1);
    if (!old) return UNCHANGED;
    enum save_state state=UNCHANGED;
    size_t done=0;
    while (done<old_size) {
        ssize_t n=pread(fd,old+done,old_size-done,(off_t)done);
        if (n<0 && errno==EINTR) continue;
        if (n<=0) { if (!n) errno=EIO; goto out; }
        done+=(size_t)n;
    }
#ifdef __linux__
    /* Catch space and quota errors without extending the file. Some file
       systems do not support preallocation, so rollback is still needed. */
    if (size && fallocate(fd,FALLOC_FL_KEEP_SIZE,0,(off_t)size)<0 &&
        errno!=EOPNOTSUPP && errno!=ENOSYS && errno!=EINVAL) goto out;
#endif
    int changed=0;
    if (write_contents(fd,data,size,&changed)==0) state=SAVED;
    else if (changed) {
        int cause=errno;
        state=write_contents(fd,old,old_size,&changed)==0 ? RESTORED : UNCERTAIN;
        errno=cause;
    }
out:;
    int e=errno;
    free(old);
    errno=e;
    return state;
}

lean_object *editor_atomic_write(b_lean_obj_arg path, b_lean_obj_arg bytes, uint8_t local_only,
                                 uint8_t kind, uint8_t user_save, uint8_t preferences_on) {
    lean_object *refused=write_policy_error(path,bytes,kind,user_save,preferences_on);
    if (refused) return refused;
    const char *target=lean_string_cstr(path);
    /* A symbolic link (for example a preferences file kept by a dotfile
       manager) is followed, so the file it names is updated and the link stays. */
    char resolved[PATH_MAX];
    struct stat link;
    if (lstat(target,&link)==0 && S_ISLNK(link.st_mode)) {
        if (!realpath(target,resolved)) return failure("The link points to a file that does not exist. Nothing was written.");
        target=resolved;
    }
    char parent[PATH_MAX], name[NAME_MAX+1], temp[80];
    const char *slash=strrchr(target,'/');
    size_t parent_len=slash ? (size_t)(slash-target) : 1;
    const char *leaf=slash ? slash+1 : target;
    if (!*leaf || strlen(leaf)>NAME_MAX || parent_len>=sizeof(parent)) return failure("Filename too long or empty.");
    strcpy(name,leaf);
    if (!slash) strcpy(parent,".");
    else if (!parent_len) strcpy(parent,"/");
    else { memcpy(parent,target,parent_len); parent[parent_len]=0; }
    int dir=open(parent,O_RDONLY|O_DIRECTORY|O_CLOEXEC);
    if (dir<0) return failure(strerror(errno));
    int local;
    if (fd_is_local(dir,&local)<0) { int e=errno; close(dir); return failure(strerror(e)); }
    size_t size=lean_sarray_size(bytes);
    if (!editor_file_allowed(local_only,local!=0,1,size)) { close(dir); return file_policy_error(); }
    /* The new bytes are staged in a hidden file beside the target. Where
       hidden names are refused (a strict snap may not create dot files in the
       home folder), a visible name is used instead; either way the target is
       replaced in one rename and the staging file never outlives the save. */
    struct stat st;
    int exists=fstatat(dir,name,&st,AT_SYMLINK_NOFOLLOW)==0 && S_ISREG(st.st_mode);
    if (exists && faccessat(dir,name,W_OK,AT_EACCESS)<0 && errno==EACCES) {
        close(dir);
        return failure("The file is read-only. Nothing was written. Use Save As to save a copy, or make the file writable first.");
    }
    const unsigned char *data=lean_sarray_cptr(bytes);
    /* Replacing a file that has other hard links would split them: the other
       names would keep the old text. Such a file is written in place. */
    if (exists && st.st_nlink>1) goto in_place;
    int fd=-1;
    for (unsigned visible=0;visible<2 && fd<0;++visible) {
        for (unsigned i=0;i<32;++i) {
            snprintf(temp,sizeof(temp),visible ? "leanedit-save-%08x-%08x.tmp" : ".leanedit-%08x-%08x",
                     arc4random(),arc4random());
            fd=openat(dir,temp,O_WRONLY|O_CREAT|O_EXCL|O_CLOEXEC|O_NOFOLLOW,0600);
            if (fd>=0 || errno!=EEXIST) break;
        }
        if (fd<0 && errno!=EACCES && errno!=EPERM) break;
    }
    if (fd<0) {
        int e=errno;
        /* The folder cannot take a new file, but the file itself is writable. */
        if (exists && (e==EACCES || e==EPERM || e==EROFS) && faccessat(dir,name,W_OK,AT_EACCESS)==0) {
            goto in_place;
        }
        close(dir);
        if (e==EACCES || e==EPERM) return failure("The folder is not writable, so the file cannot be created there. Use Save As to choose another folder.");
        return failure(strerror(e));
    }
    if (exists) {
        if (fchmod(fd,st.st_mode&07777)<0) goto fail;
        copy_metadata(dir,name,fd,&st);
    } else if (fchmod(fd,kind==1 ? 0600 : (0666 & ~editor_umask))<0) goto fail;
    size_t done=0;
    while (done<size) {
        ssize_t n=write(fd,data+done,size-done);
        if (n<0 && errno==EINTR) continue;
        if (n<=0) goto fail;
        done+=(size_t)n;
    }
    if (fsync(fd)<0) goto fail;
    if (close(fd)<0) { fd=-1; goto fail; }
    fd=-1;
    if (renameat(dir,temp,dir,name)<0) {
        /* A sticky folder (such as /tmp) refuses to replace another user's file. */
        if (exists && (errno==EPERM || errno==EACCES) && faccessat(dir,name,W_OK,AT_EACCESS)==0) {
            unlinkat(dir,temp,0);
            goto in_place;
        }
        goto fail;
    }
    close(dir);
    return lean_io_result_mk_ok(lean_box(0));
fail:;
    int error=errno;
    if (fd>=0) close(fd);
    unlinkat(dir,temp,0); close(dir);
    return failure(strerror(error));
in_place:;
    /* Recheck the opened descriptor before reading the rollback copy. */
    int dest=openat(dir,name,O_RDWR|O_NOFOLLOW|O_NONBLOCK|O_CLOEXEC);
    int cause=errno;
    close(dir);
    if (dest<0) return failure(strerror(cause));
    struct stat current;
    if (fstat(dest,&current)<0 || fd_is_local(dest,&local)<0) {
        cause=errno; close(dest); return failure(strerror(cause));
    }
    if (current.st_dev!=st.st_dev || current.st_ino!=st.st_ino || current.st_size!=st.st_size) {
        close(dest); return failure("The file changed during the save. Nothing was written.");
    }
    if (current.st_size<0 || (uint64_t)current.st_size>SIZE_MAX ||
        !editor_file_allowed(local_only,local!=0,S_ISREG(current.st_mode),(size_t)current.st_size)) {
        close(dest); return file_policy_error();
    }
    enum save_state state=save_in_place(dest,(size_t)current.st_size,data,size);
    cause=errno;
    if (close(dest)<0 && state!=UNCHANGED) {
        cause=errno;
        state=UNCERTAIN;
    }
    if (state==SAVED) return lean_io_result_mk_ok(lean_box(0));
    char message[512];
    const char *detail=state==UNCHANGED ? "Nothing was written." :
        state==RESTORED ? "The original file was restored." :
        "The file on disk may be damaged. Use Save As to save a copy in another folder.";
    snprintf(message,sizeof(message),"Save failed (%s). %s",strerror(cause),detail);
    return failure(message);
}
/* Stop a shell command and everything it started (used on Linux; macOS keeps
   Child.kill): a shell command runs in its own session (setsid), so its pid is
   also its process group id. */
lean_object *editor_kill_tree(uint32_t root) {
    if (kill(-(pid_t)root, SIGKILL) < 0 && kill((pid_t)root, SIGKILL) < 0) return failure(strerror(errno));
    return lean_io_result_mk_ok(lean_box(0));
}
#endif
