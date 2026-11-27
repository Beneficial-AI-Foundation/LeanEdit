/* Thin Tcl/Tk + POSIX bridge. Editor behavior is in LeanEdit.lean.
   Built against Lean 4.35.0-rc3's C ABI and Tcl/Tk 9.0.4. */
#include <lean/lean.h>
#include <tcl.h>
#include <sys/stat.h>
#include <sys/mount.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <pthread.h>
#include <mach-o/dyld.h>
extern int Tk_Init(Tcl_Interp *);
extern void Tk_MainLoop(void);
extern lean_object *editor_event(lean_object *);
extern uint8_t editor_file_allowed(uint8_t, uint8_t, uint8_t, size_t);
extern uint8_t editor_write_allowed(uint8_t, uint8_t, uint8_t);
extern lean_object *editor_private_clipboard(lean_object *, lean_object *);
extern uint8_t editor_preferences_path_allowed(lean_object *, lean_object *);
extern uint8_t editor_preferences_payload_allowed(lean_object *);
static Tcl_Interp *interp;
/* Never create automatic diagnostic files or log document/error contents. */
static void trace_startup(const char *stage) { (void)stage; }
/* AppKit/Tk must execute on the OS main thread. */
__attribute__((constructor)) static void editor_configure_main_thread(void) {
    setenv("LEAN_MAIN_USE_THREAD", "0", 1);
}
lean_object *editor_is_main_thread(void) {
    return lean_io_result_mk_ok(lean_box(pthread_main_np() != 0));
}
uint8_t editor_is_word(uint32_t c) {
    return c == '_' || Tcl_UniCharIsAlnum((int)c);
}
static lean_object *failure(const char *message) {
    return lean_io_result_mk_error(lean_mk_io_user_error(lean_mk_string(message)));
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
    if (gui && !pthread_main_np())
        return failure("LeanEdit must initialize its macOS GUI on the main thread.");
    char exe[PATH_MAX]; uint32_t size = sizeof(exe);
    if (_NSGetExecutablePath(exe,&size) != 0) return failure("Executable path is too long.");
    char resolved[PATH_MAX], library[PATH_MAX], startup[PATH_MAX] = "";
    if (realpath(exe, resolved)) {
        char *slash = strrchr(resolved, '/');
        if (slash) {
            *slash = 0;
            if (gui) {
                trace_startup("native GUI startup: LeanEdit 1.3.0");
            }
            snprintf(library,sizeof(library),"%s/../Resources/tcl9.0",resolved);
            if (access(library,R_OK)==0) setenv("TCL_LIBRARY",library,1);
            snprintf(library,sizeof(library),"%s/../Resources/tk9.0",resolved);
            if (access(library,R_OK)==0) setenv("TK_LIBRARY",library,1);
            snprintf(startup,sizeof(startup),"%s/../Resources/native-startup.tcl",resolved);
        }
    }
    trace_startup("initializing Tcl");
    Tcl_FindExecutable(exe);
    interp = Tcl_CreateInterp();
    Tcl_CreateObjCommand2(interp,"leanedit_private_clipboard",private_clipboard_callback,NULL,NULL);
    /* Finder supplies /dev/null as stdin. Without a startup script Tk treats
       this as an interactive Wish session and creates a second interpreter
       and console. Our native Lean main owns startup instead. */
    if (!startup[0] || access(startup,R_OK) != 0)
        return failure("The app is missing Resources/native-startup.tcl. Rebuild the complete app bundle.");
    Tcl_SetStartupScript(Tcl_NewStringObj(startup,-1),"utf-8");
    unsetenv("TK_CONSOLE");
    Tcl_SetVar(interp,"tcl_interactive","0",TCL_GLOBAL_ONLY);
    Tcl_SetVar(interp,"argv0",exe,TCL_GLOBAL_ONLY);
    Tcl_SetVar(interp,"argc","0",TCL_GLOBAL_ONLY);
    Tcl_SetVar(interp,"argv","",TCL_GLOBAL_ONLY);
    trace_startup("configured native noninteractive startup (no Wish console)");
    if (Tcl_Init(interp) != TCL_OK) return result(TCL_ERROR);
    trace_startup("Tcl initialized");
    Tcl_CreateObjCommand2(interp,"editor",event_callback,NULL,NULL);
    if (gui) {
        trace_startup("initializing macOS Tk");
        if (Tk_Init(interp) != TCL_OK) return result(TCL_ERROR);
        trace_startup("macOS Tk initialized");
    }
    return lean_io_result_mk_ok(lean_box(0));
}
lean_object *editor_startup_configured(void) {
    Tcl_Obj *startup = Tcl_GetStartupScript(NULL);
    const char *interactive = Tcl_GetVar(interp,"tcl_interactive",TCL_GLOBAL_ONLY);
    int ready = startup && access(Tcl_GetString(startup),R_OK)==0 &&
                interactive && strcmp(interactive,"0")==0 && !getenv("TK_CONSOLE");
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
    struct stat st; struct statfs fs;
    if (fstat(fd,&st)<0 || fstatfs(fd,&fs)<0) { int e=errno; close(fd); return failure(strerror(e)); }
    uint8_t local=(fs.f_flags & MNT_LOCAL)!=0;
    if (st.st_size<0 || (uint64_t)st.st_size>SIZE_MAX ||
        !editor_file_allowed(local_only,local,S_ISREG(st.st_mode),(size_t)st.st_size) ||
        (uint64_t)st.st_size>limit) { close(fd); return file_policy_error(); }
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
    lean_object *bytes=lean_alloc_sarray(1,used,used);
    if (used) memcpy(lean_sarray_cptr(bytes),buffer,used);
    free(buffer);
    lean_object *some=lean_alloc_ctor(1,1,0); lean_ctor_set(some,0,bytes);
    return lean_io_result_mk_ok(some);
}

lean_object *editor_atomic_write(b_lean_obj_arg path, b_lean_obj_arg bytes, uint8_t local_only,
                                 uint8_t kind, uint8_t user_save, uint8_t preferences_on) {
    if (!editor_write_allowed(kind,user_save,preferences_on))
        return failure("File write was not authorized by Save or enabled preferences.");
    if (!valid_path(path)) return failure("A filename cannot contain NUL.");
    if (kind==1) {
        const char *home=getenv("HOME");
        if (!home) return failure("Cannot locate the preferences folder.");
        lean_inc(path);
        if (!editor_preferences_path_allowed((lean_object *)path,lean_mk_string(home)))
            return failure("Preferences may only be written to the LeanEdit preferences file.");
        if (lean_sarray_size(bytes)>4096) return failure("Preferences exceed the 4 KiB limit.");
        lean_inc(bytes);
        if (!editor_preferences_payload_allowed((lean_object *)bytes))
            return failure("Preferences payload is not a canonical settings record.");
    }
    const char *target=lean_string_cstr(path);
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
    struct statfs fs;
    if (fstatfs(dir,&fs)<0) { int e=errno; close(dir); return failure(strerror(e)); }
    size_t size=lean_sarray_size(bytes);
    if (!editor_file_allowed(local_only,(fs.f_flags&MNT_LOCAL)!=0,1,size)) { close(dir); return file_policy_error(); }
    int fd=-1;
    for (unsigned i=0;i<32;++i) {
        snprintf(temp,sizeof(temp),".leanedit-%08x-%08x",arc4random(),arc4random());
        fd=openat(dir,temp,O_WRONLY|O_CREAT|O_EXCL|O_CLOEXEC|O_NOFOLLOW,0600);
        if (fd>=0 || errno!=EEXIST) break;
    }
    if (fd<0) { int e=errno; close(dir); return failure(strerror(e)); }
    struct stat st;
    if (fstatat(dir,name,&st,AT_SYMLINK_NOFOLLOW)==0 && S_ISREG(st.st_mode) && fchmod(fd,st.st_mode&0777)<0) goto fail;
    size_t done=0;
    while (done<size) {
        ssize_t n=write(fd,lean_sarray_cptr(bytes)+done,size-done);
        if (n<0 && errno==EINTR) continue;
        if (n<=0) goto fail;
        done+=(size_t)n;
    }
    if (fsync(fd)<0) goto fail;
    if (close(fd)<0) { fd=-1; goto fail; }
    fd=-1;
    if (renameat(dir,temp,dir,name)<0) goto fail;
    close(dir);
    return lean_io_result_mk_ok(lean_box(0));
fail:;
    int error=errno;
    if (fd>=0) close(fd);
    unlinkat(dir,temp,0); close(dir);
    return failure(strerror(error));
}
