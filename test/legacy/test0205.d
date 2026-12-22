//T compiles:yes
//T has-passed:yes
//T retval:0
// Test that a thread is not signaled again while it suspends.

import d.gc.signal;
import d.gc.thread;
import d.gc.tcache;
import d.gc.tstate;

import d.sync.mutex;

import core.stdc.dlfcn;
import core.stdc.pthread;
import core.stdc.signal;
import core.stdc.unistd;

alias PthreadKillType = int function(pthread_t, int);
__gshared PthreadKillType real_pthread_kill;

shared int suspendSignals = 0;

extern(C) int pthread_kill(pthread_t th, int sig) {
	if (sig == SIGSUSPEND) {
		suspendSignals++;
	}

	if (real_pthread_kill is null) {
		real_pthread_kill =
			cast(PthreadKillType) dlsym(RTLD_NEXT, "pthread_kill");
	}

	return real_pthread_kill(th, sig);
}

extern(C) void __sd_gc_signal_suspend(int sig, siginfo_t* info, void* context);

// Keep the suspend signal blocked for a while before suspending, as it is
// while the thread suspends, so the GC has time to signal it again.
extern(C) void slowSuspend(int sig, siginfo_t* info, void* context) {
	usleep(100000);
	__sd_gc_signal_suspend(sig, info, context);
}

shared Mutex mutex;

void* collectorThread(void* arg) {
	auto tc = cast(ThreadCache*) arg;

	mutex.lock();
	scope(exit) mutex.unlock();

	stopTheWorld();
	assert(tc.state.suspendState == SuspendState.Suspended);
	assert(suspendSignals == 1);

	restartTheWorld();
	assert(tc.state.suspendState == SuspendState.None);

	return null;
}

void main() {
	sigaction_t action;
	sigfillset(&action.sa_mask);
	action.sa_flags = SA_RESTART | SA_SIGINFO;
	action.sa_sigaction = slowSuspend;

	auto sr = sigaction(SIGSUSPEND, &action, null);
	assert(sr == 0, "Failed to set the suspend handler!");

	mutex.lock();

	pthread_t collector;
	auto pr = pthread_create(&collector, null, &collectorThread, &threadCache);
	assert(pr == 0, "Failed to start collector thread!");

	mutex.unlock();

	void* ret;
	pr = pthread_join(collector, &ret);
	assert(pr == 0, "Failed to join collector thread!");
}
