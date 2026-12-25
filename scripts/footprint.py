"""How much memory a program holds. Used by check-live.py and check-window.py."""
import ctypes


def megabytes(pid):
    """What Activity Monitor shows for it."""
    # rusage_info_v0: 16 bytes of id, then nine numbers. The eighth is the footprint.
    numbers = (ctypes.c_uint64 * 11)()
    if ctypes.CDLL(None).proc_pid_rusage(pid, 0, numbers):
        raise ProcessLookupError(pid)
    return round(numbers[9] / 2**20)
