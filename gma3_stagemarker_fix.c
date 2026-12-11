#define _GNU_SOURCE
#include <dlfcn.h>
#include <signal.h>
#include <stddef.h>
#include <ucontext.h>
#include <unistd.h>

static int (*real_sigaction)(int, const struct sigaction *, struct sigaction *);
static struct sigaction original_sigsegv_action;
static int sigsegv_wrapped;
static sig_atomic_t fallback_reported;

static void sigsegv_handler(int signal_number, siginfo_t *info, void *context) {
#ifdef __x86_64__
    ucontext_t *machine_context = context;
    greg_t *registers = machine_context->uc_mcontext.gregs;

    /*
     * grandMA3 2.5.1.1 uses mesh index -1 for its built-in Stagemarker.
     * The renderer scales that unsigned index by 32 and reads before the
     * default-mesh table. Use mesh 0 (the generic cube) for this one access.
     */
    if ((unsigned long long)registers[REG_RDX] == 0x1fffffffe0ULL &&
        (unsigned long long)(registers[REG_RDI] - registers[REG_RIP]) ==
            0x5e2b34bULL) {
        static const char notice[] =
            "grandMA3 Stagemarker workaround: substituting generic cube mesh\n";
        if (!fallback_reported) {
            fallback_reported = 1;
            (void)write(STDERR_FILENO, notice, sizeof(notice) - 1);
        }
        registers[REG_RDX] = 0;
        return;
    }
#else
    (void)context;
#endif

    if (original_sigsegv_action.sa_flags & SA_SIGINFO) {
        original_sigsegv_action.sa_sigaction(signal_number, info, context);
    } else {
        original_sigsegv_action.sa_handler(signal_number);
    }
}

int sigaction(int signal_number, const struct sigaction *action,
              struct sigaction *old_action) {
    struct sigaction replacement;
    struct sigaction previous;
    int had_wrapped_action;
    int result;

    if (!real_sigaction) {
        real_sigaction = dlsym(RTLD_NEXT, "sigaction");
    }
    if (signal_number != SIGSEGV || !action || action->sa_handler == SIG_DFL ||
        action->sa_handler == SIG_IGN) {
        return real_sigaction(signal_number, action, old_action);
    }

    had_wrapped_action = sigsegv_wrapped;
    previous = original_sigsegv_action;
    original_sigsegv_action = *action;
    sigsegv_wrapped = 1;

    replacement = *action;
    replacement.sa_sigaction = sigsegv_handler;
    replacement.sa_flags |= SA_SIGINFO;
    result = real_sigaction(signal_number, &replacement, old_action);

    if (result == 0 && old_action && had_wrapped_action) {
        *old_action = previous;
    }
    return result;
}
