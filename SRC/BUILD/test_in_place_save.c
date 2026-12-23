/* Linux regression for #55. From the repository root:
   mkdir -p .leanedit-build
   cc -O2 -ffunction-sections -fdata-sections -I"$(lean --print-prefix)/include" \
      -ISRC/NATIVE/vendor/tcl9.0.4 SRC/BUILD/test_in_place_save.c -Wl,--gc-sections \
      -Wl,--wrap=pwrite,--wrap=fsync,--wrap=fallocate,--wrap=ftruncate -o .leanedit-build/test-in-place
   .leanedit-build/test-in-place

   Only the test executable wraps system calls. Use an unlinked scratch file
   and deterministic failures to exercise the same helper the editor uses. */
#include "../NATIVE/bridge.c"
#include <assert.h>

static int writes, space_error, fail_sync, fail_write, fail_restore, fail_truncate;
ssize_t __real_pwrite(int, const void *, size_t, off_t);
ssize_t __wrap_pwrite(int fd, const void *data, size_t size, off_t offset) {
    ++writes;
    if (fail_write && writes==1) return __real_pwrite(fd,data,2,offset);
    if (fail_write && (writes==2 || fail_restore)) { errno=ENOSPC; return -1; }
    return __real_pwrite(fd,data,size,offset);
}
int __real_ftruncate(int, off_t);
int __wrap_ftruncate(int fd, off_t size) {
    if (fail_truncate) { fail_truncate=0; errno=EIO; return -1; }
    return __real_ftruncate(fd,size);
}
int __real_fsync(int);
int __wrap_fsync(int fd) {
    if (fail_sync) { fail_sync=0; errno=EIO; return -1; }
    return __real_fsync(fd);
}
int __real_fallocate(int, int, off_t, off_t);
int __wrap_fallocate(int fd, int mode, off_t start, off_t len) {
    if (space_error) { errno=space_error; return -1; }
    return __real_fallocate(fd,mode,start,len);
}

static void expect(int fd, const char *bytes) {
    char actual[64];
    assert(pread(fd,actual,sizeof(actual),0)==(ssize_t)strlen(bytes));
    assert(!memcmp(actual,bytes,strlen(bytes)));
}

int main(void) {
    char path[]="/tmp/leanedit-save-XXXXXX";
    int fd=mkstemp(path);
    assert(fd>=0 && !unlink(path));
    assert(write(fd,"original",8)==8);
    const unsigned char text[]="replacement";

    struct rlimit before;
    assert(!getrlimit(RLIMIT_FSIZE,&before));
    struct rlimit limited=before;
    limited.rlim_cur=9;
    assert(!setrlimit(RLIMIT_FSIZE,&limited));
    assert(save_in_place(fd,8,text,11)==UNCHANGED && errno==EFBIG && !writes);
    assert(!setrlimit(RLIMIT_FSIZE,&before));
    expect(fd,"original");

    space_error=EDQUOT;
    assert(save_in_place(fd,8,text,11)==UNCHANGED && errno==EDQUOT && !writes);
    space_error=0;
    expect(fd,"original");

    space_error=EOPNOTSUPP;
    fail_write=1;
    assert(save_in_place(fd,8,text,11)==RESTORED && errno==ENOSPC);
    fail_write=0;
    space_error=0;
    expect(fd,"original");

    fail_truncate=1;
    assert(save_in_place(fd,8,text,11)==RESTORED && errno==EIO);
    expect(fd,"original");

    /* Restore the old tail after truncation and discard new bytes after growth. */
    for (size_t n=0;n<=11;++n) {
        fail_sync=1;
        assert(save_in_place(fd,8,text,n)==RESTORED && errno==EIO);
        expect(fd,"original");
    }
    assert(save_in_place(fd,8,text,11)==SAVED);
    expect(fd,"replacement");
    assert(save_in_place(fd,11,text,0)==SAVED);
    expect(fd,"");
    assert(save_in_place(fd,0,text,11)==SAVED);
    expect(fd,"replacement");

    writes=0;
    fail_write=fail_restore=1;
    assert(save_in_place(fd,11,(const unsigned char *)"other",5)==UNCERTAIN);
    assert(!close(fd));
    puts("PASS: file limit, quota, short write, truncate, sync, retry and failed rollback");
}
