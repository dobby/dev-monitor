#include "MonitorBridgeC.h"

#include <errno.h>
#include <libproc.h>
#include <mach/host_info.h>
#include <mach/mach_host.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>
#include <sys/resource.h>
#include <unistd.h>

static MBProcessSampleError MBProcessSampleErrorFromErrno(int value) {
    switch (value) {
    case ESRCH:
        return MBProcessSampleErrorExited;
    case EPERM:
    case EACCES:
        return MBProcessSampleErrorPermissionDenied;
    case EINVAL:
    case ENOTSUP:
        return MBProcessSampleErrorUnsupported;
    case ENOMEM:
        return MBProcessSampleErrorUnavailable;
    default:
        return MBProcessSampleErrorUnknown;
    }
}

static void MBZeroIdentityRecord(MBProcessIdentityRecord *identity) {
    if (identity == NULL) {
        return;
    }

    memset(identity, 0, sizeof(*identity));
}

static void MBZeroMetricsRecord(MBProcessMetricsRecord *metrics) {
    if (metrics == NULL) {
        return;
    }

    memset(metrics, 0, sizeof(*metrics));
}

static void MBCopyString(char *destination, size_t capacity, const char *source) {
    if (destination == NULL || capacity == 0) {
        return;
    }

    if (source == NULL) {
        destination[0] = '\0';
        return;
    }

    strlcpy(destination, source, capacity);
}

static void MBCopyBasename(MBProcessIdentityRecord *identity, const struct proc_bsdinfo *bsd, const char *pathBuffer) {
    if (identity == NULL) {
        return;
    }

    const char *source = NULL;
    char fallback[PROC_PIDPATHINFO_MAXSIZE] = {0};

    if (pathBuffer != NULL && pathBuffer[0] != '\0') {
        const char *slash = strrchr(pathBuffer, '/');
        source = (slash != NULL && slash[1] != '\0') ? slash + 1 : pathBuffer;
    }

    if (source == NULL && bsd != NULL && bsd->pbi_comm[0] != '\0') {
        MBCopyString(fallback, sizeof(fallback), bsd->pbi_comm);
        source = fallback;
    }

    if (source == NULL) {
        source = "unknown";
    }

    MBCopyString(identity->basename, sizeof(identity->basename), source);
}

static uint64_t MBTimeValueToNanoseconds(uint64_t value) {
    return value;
}

static void MBSetCStringOutput(char **outValue, const char *source) {
    if (outValue == NULL) {
        return;
    }

    *outValue = NULL;
    if (source == NULL) {
        return;
    }

    *outValue = strdup(source);
}

static void MBAppendEscapedArgument(char *destination, size_t capacity, const char *argument) {
    if (destination == NULL || capacity == 0 || argument == NULL) {
        return;
    }

    bool needsQuotes = false;
    for (const char *cursor = argument; *cursor != '\0'; cursor++) {
        if (*cursor == ' ' || *cursor == '\t' || *cursor == '"' || *cursor == '\\') {
            needsQuotes = true;
            break;
        }
    }

    if (!needsQuotes) {
        strlcat(destination, argument, capacity);
        return;
    }

    strlcat(destination, "\"", capacity);
    for (const char *cursor = argument; *cursor != '\0'; cursor++) {
        if (*cursor == '"' || *cursor == '\\') {
            strlcat(destination, "\\", capacity);
        }

        char fragment[2] = {*cursor, '\0'};
        strlcat(destination, fragment, capacity);
    }
    strlcat(destination, "\"", capacity);
}

pid_t *MBProcessCopyAllPIDs(size_t *outCount) {
    if (outCount == NULL) {
        return NULL;
    }

    *outCount = 0;

    size_t capacity = 4096;
    pid_t *pids = NULL;

    for (;;) {
        pid_t *next = realloc(pids, capacity * sizeof(pid_t));
        if (next == NULL) {
            free(pids);
            return NULL;
        }

        pids = next;
        int bytes = proc_listpids(PROC_ALL_PIDS, 0, pids, (int)(capacity * sizeof(pid_t)));
        if (bytes < 0) {
            free(pids);
            return NULL;
        }

        size_t count = (size_t)bytes / sizeof(pid_t);
        if (count < capacity) {
            *outCount = count;
            return pids;
        }

        if (capacity >= 65536) {
            free(pids);
            return NULL;
        }

        capacity *= 2;
    }
}

void MBProcessFreePIDList(pid_t *pids) {
    free(pids);
}

bool MBProcessCopyIdentity(pid_t pid, MBProcessIdentityRecord *outIdentity, MBProcessSampleError *outError) {
    MBZeroIdentityRecord(outIdentity);
    if (outError != NULL) {
        *outError = MBProcessSampleErrorNone;
    }

    if (outIdentity == NULL) {
        if (outError != NULL) {
            *outError = MBProcessSampleErrorUnknown;
        }
        return false;
    }

    struct proc_bsdinfo bsd;
    memset(&bsd, 0, sizeof(bsd));

    int result = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, PROC_PIDTBSDINFO_SIZE);
    if (result <= 0) {
        if (outError != NULL) {
            *outError = MBProcessSampleErrorFromErrno(errno);
        }
        return false;
    }

    outIdentity->pid = (int32_t)bsd.pbi_pid;
    outIdentity->ppid = (int32_t)bsd.pbi_ppid;
    outIdentity->uid = bsd.pbi_uid;
    outIdentity->pgid = (int32_t)bsd.pbi_pgid;
    outIdentity->session_id = -1;
    outIdentity->has_session_id = false;
    outIdentity->start_tvsec = bsd.pbi_start_tvsec;
    outIdentity->start_tvusec = (uint32_t)bsd.pbi_start_tvusec;

    pid_t sessionID = getsid(pid);
    if (sessionID != (pid_t)-1) {
        outIdentity->session_id = (int32_t)sessionID;
        outIdentity->has_session_id = true;
    }

    char executablePath[PROC_PIDPATHINFO_MAXSIZE] = {0};
    int pathLength = proc_pidpath(pid, executablePath, sizeof(executablePath));
    if (pathLength > 0) {
        MBCopyString(outIdentity->executable_path, sizeof(outIdentity->executable_path), executablePath);
        outIdentity->has_executable_path = true;
    } else {
        outIdentity->executable_path[0] = '\0';
        outIdentity->has_executable_path = false;
    }

    MBCopyBasename(outIdentity, &bsd, executablePath);
    return true;
}

bool MBProcessCopyMetrics(pid_t pid, MBProcessMetricsRecord *outMetrics, MBProcessSampleError *outError) {
    MBZeroMetricsRecord(outMetrics);
    if (outError != NULL) {
        *outError = MBProcessSampleErrorNone;
    }

    if (outMetrics == NULL) {
        if (outError != NULL) {
            *outError = MBProcessSampleErrorUnknown;
        }
        return false;
    }

    bool collectedAnyMetrics = false;

    rusage_info_current rusage;
    memset(&rusage, 0, sizeof(rusage));
    if (proc_pid_rusage(pid, RUSAGE_INFO_CURRENT, (rusage_info_t)&rusage) == 0) {
        outMetrics->has_cpu_user_nanoseconds = true;
        outMetrics->cpu_user_nanoseconds = MBTimeValueToNanoseconds(rusage.ri_user_ptime);
        outMetrics->has_cpu_system_nanoseconds = true;
        outMetrics->cpu_system_nanoseconds = MBTimeValueToNanoseconds(rusage.ri_system_ptime);
        outMetrics->has_footprint_bytes = true;
        outMetrics->footprint_bytes = rusage.ri_phys_footprint;
        outMetrics->has_disk_read_bytes = true;
        outMetrics->disk_read_bytes = rusage.ri_diskio_bytesread;
        outMetrics->has_disk_write_bytes = true;
        outMetrics->disk_write_bytes = rusage.ri_diskio_byteswritten;
        outMetrics->has_energy_nj = true;
        outMetrics->energy_nj = rusage.ri_energy_nj;
        outMetrics->used_rusage = true;
        collectedAnyMetrics = true;
    }

    struct proc_taskinfo taskInfo;
    memset(&taskInfo, 0, sizeof(taskInfo));
    if (proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &taskInfo, PROC_PIDTASKINFO_SIZE) > 0) {
        if (!outMetrics->has_cpu_user_nanoseconds) {
            outMetrics->has_cpu_user_nanoseconds = true;
            outMetrics->cpu_user_nanoseconds = MBTimeValueToNanoseconds(taskInfo.pti_total_user);
        }
        if (!outMetrics->has_cpu_system_nanoseconds) {
            outMetrics->has_cpu_system_nanoseconds = true;
            outMetrics->cpu_system_nanoseconds = MBTimeValueToNanoseconds(taskInfo.pti_total_system);
        }
        outMetrics->has_resident_bytes = true;
        outMetrics->resident_bytes = taskInfo.pti_resident_size;
        outMetrics->has_virtual_bytes = true;
        outMetrics->virtual_bytes = taskInfo.pti_virtual_size;
        outMetrics->has_thread_count = true;
        outMetrics->thread_count = (uint32_t)taskInfo.pti_threadnum;
        outMetrics->used_taskinfo_fallback = true;
        collectedAnyMetrics = true;
    }

    if (!collectedAnyMetrics) {
        if (outError != NULL) {
            *outError = MBProcessSampleErrorFromErrno(errno);
        }
        return false;
    }

    return true;
}

bool MBHostCopyCPUCounters(MBHostCPUCounters *outCounters) {
    if (outCounters == NULL) {
        return false;
    }

    memset(outCounters, 0, sizeof(*outCounters));

    host_cpu_load_info_data_t loadInfo;
    mach_msg_type_number_t count = HOST_CPU_LOAD_INFO_COUNT;
    kern_return_t kr = host_statistics64(mach_host_self(), HOST_CPU_LOAD_INFO, (host_info64_t)&loadInfo, &count);
    if (kr != KERN_SUCCESS || count < HOST_CPU_LOAD_INFO_COUNT) {
        return false;
    }

    outCounters->user_ticks = loadInfo.cpu_ticks[CPU_STATE_USER];
    outCounters->system_ticks = loadInfo.cpu_ticks[CPU_STATE_SYSTEM];
    outCounters->idle_ticks = loadInfo.cpu_ticks[CPU_STATE_IDLE];
    outCounters->nice_ticks = loadInfo.cpu_ticks[CPU_STATE_NICE];
    return true;
}

bool MBProcessCopyCommandLine(pid_t pid, char **outCommandLine, MBProcessSampleError *outError) {
    if (outCommandLine != NULL) {
        *outCommandLine = NULL;
    }
    if (outError != NULL) {
        *outError = MBProcessSampleErrorNone;
    }

    if (outCommandLine == NULL) {
        if (outError != NULL) {
            *outError = MBProcessSampleErrorUnknown;
        }
        return false;
    }

    int argmaxMib[2] = {CTL_KERN, KERN_ARGMAX};
    int argmax = 0;
    size_t argmaxSize = sizeof(argmax);
    if (sysctl(argmaxMib, 2, &argmax, &argmaxSize, NULL, 0) == -1 || argmax <= 0) {
        if (outError != NULL) {
            *outError = MBProcessSampleErrorFromErrno(errno);
        }
        return false;
    }

    char *argumentBuffer = calloc((size_t)argmax, sizeof(char));
    if (argumentBuffer == NULL) {
        if (outError != NULL) {
            *outError = MBProcessSampleErrorUnavailable;
        }
        return false;
    }

    int procArgsMib[3] = {CTL_KERN, KERN_PROCARGS2, pid};
    size_t argumentBufferSize = (size_t)argmax;
    if (sysctl(procArgsMib, 3, argumentBuffer, &argumentBufferSize, NULL, 0) == -1) {
        if (outError != NULL) {
            *outError = MBProcessSampleErrorFromErrno(errno);
        }
        free(argumentBuffer);
        return false;
    }

    int argc = 0;
    memcpy(&argc, argumentBuffer, sizeof(argc));
    if (argc <= 0) {
        if (outError != NULL) {
            *outError = MBProcessSampleErrorUnavailable;
        }
        free(argumentBuffer);
        return false;
    }

    char *cursor = argumentBuffer + sizeof(argc);
    char *end = argumentBuffer + argumentBufferSize;

    while (cursor < end && *cursor != '\0') {
        cursor++;
    }
    while (cursor < end && *cursor == '\0') {
        cursor++;
    }

    size_t commandLineCapacity = argumentBufferSize * 2 + 1;
    char *commandLine = calloc(commandLineCapacity, sizeof(char));
    if (commandLine == NULL) {
        if (outError != NULL) {
            *outError = MBProcessSampleErrorUnavailable;
        }
        free(argumentBuffer);
        return false;
    }

    int parsedArguments = 0;
    while (cursor < end && parsedArguments < argc) {
        size_t argumentLength = strnlen(cursor, (size_t)(end - cursor));
        if (argumentLength == 0) {
            cursor++;
            continue;
        }

        if (parsedArguments > 0) {
            strlcat(commandLine, " ", commandLineCapacity);
        }
        MBAppendEscapedArgument(commandLine, commandLineCapacity, cursor);
        parsedArguments += 1;
        cursor += argumentLength + 1;
    }

    if (parsedArguments == 0 || commandLine[0] == '\0') {
        if (outError != NULL) {
            *outError = MBProcessSampleErrorUnavailable;
        }
        free(commandLine);
        free(argumentBuffer);
        return false;
    }

    MBSetCStringOutput(outCommandLine, commandLine);
    free(commandLine);
    free(argumentBuffer);
    return *outCommandLine != NULL;
}

bool MBProcessCopyCurrentDirectory(pid_t pid, char **outCurrentDirectory, MBProcessSampleError *outError) {
    if (outCurrentDirectory != NULL) {
        *outCurrentDirectory = NULL;
    }
    if (outError != NULL) {
        *outError = MBProcessSampleErrorNone;
    }

    if (outCurrentDirectory == NULL) {
        if (outError != NULL) {
            *outError = MBProcessSampleErrorUnknown;
        }
        return false;
    }

    struct proc_vnodepathinfo vnodeInfo;
    memset(&vnodeInfo, 0, sizeof(vnodeInfo));

    int result = proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &vnodeInfo, PROC_PIDVNODEPATHINFO_SIZE);
    if (result <= 0) {
        if (outError != NULL) {
            *outError = MBProcessSampleErrorFromErrno(errno);
        }
        return false;
    }

    if (vnodeInfo.pvi_cdir.vip_path[0] == '\0') {
        if (outError != NULL) {
            *outError = MBProcessSampleErrorUnavailable;
        }
        return false;
    }

    MBSetCStringOutput(outCurrentDirectory, vnodeInfo.pvi_cdir.vip_path);
    if (*outCurrentDirectory == NULL) {
        if (outError != NULL) {
            *outError = MBProcessSampleErrorUnavailable;
        }
        return false;
    }

    return true;
}

void MBProcessFreeCString(char *value) {
    free(value);
}
