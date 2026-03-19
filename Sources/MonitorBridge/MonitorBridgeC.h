#ifndef MONITOR_BRIDGE_C_H
#define MONITOR_BRIDGE_C_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <sys/proc_info.h>
#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    MBProcessSampleErrorNone = 0,
    MBProcessSampleErrorExited = 1,
    MBProcessSampleErrorPermissionDenied = 2,
    MBProcessSampleErrorUnsupported = 3,
    MBProcessSampleErrorUnavailable = 4,
    MBProcessSampleErrorUnknown = 5,
} MBProcessSampleError;

typedef enum {
    MBProcessSampleStageIdentity = 0,
    MBProcessSampleStageMetrics = 1,
} MBProcessSampleStage;

typedef struct {
    int32_t pid;
    int32_t ppid;
    uid_t uid;
    int32_t pgid;
    int32_t session_id;
    bool has_session_id;
    uint64_t start_tvsec;
    uint32_t start_tvusec;
    bool has_executable_path;
    char executable_path[PROC_PIDPATHINFO_MAXSIZE];
    char basename[PROC_PIDPATHINFO_MAXSIZE];
} MBProcessIdentityRecord;

typedef struct {
    bool has_cpu_user_nanoseconds;
    uint64_t cpu_user_nanoseconds;
    bool has_cpu_system_nanoseconds;
    uint64_t cpu_system_nanoseconds;
    bool has_footprint_bytes;
    uint64_t footprint_bytes;
    bool has_resident_bytes;
    uint64_t resident_bytes;
    bool has_virtual_bytes;
    uint64_t virtual_bytes;
    bool has_disk_read_bytes;
    uint64_t disk_read_bytes;
    bool has_disk_write_bytes;
    uint64_t disk_write_bytes;
    bool has_energy_nj;
    uint64_t energy_nj;
    bool has_thread_count;
    uint32_t thread_count;
    bool used_rusage;
    bool used_taskinfo_fallback;
} MBProcessMetricsRecord;

typedef struct {
    uint32_t user_ticks;
    uint32_t system_ticks;
    uint32_t idle_ticks;
    uint32_t nice_ticks;
} MBHostCPUCounters;

typedef struct {
    MBProcessSampleStage stage;
    MBProcessSampleError error;
} MBProcessFailureContext;

pid_t *MBProcessCopyAllPIDs(size_t *outCount);
void MBProcessFreePIDList(pid_t *pids);

bool MBProcessCopyIdentity(pid_t pid, MBProcessIdentityRecord *outIdentity, MBProcessSampleError *outError);
bool MBProcessCopyMetrics(pid_t pid, MBProcessMetricsRecord *outMetrics, MBProcessSampleError *outError);
bool MBHostCopyCPUCounters(MBHostCPUCounters *outCounters);
bool MBProcessCopyCommandLine(pid_t pid, char **outCommandLine, MBProcessSampleError *outError);
bool MBProcessCopyCurrentDirectory(pid_t pid, char **outCurrentDirectory, MBProcessSampleError *outError);
void MBProcessFreeCString(char *value);

#ifdef __cplusplus
}
#endif

#endif /* MONITOR_BRIDGE_C_H */
