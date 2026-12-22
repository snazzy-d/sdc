module d.gc.thread;

import d.gc.capi;
import d.gc.tcache;
import d.gc.tstate;
import d.gc.types;

void createProcess() {
	enterBusyState();
	scope(exit) exitBusyState();

	import d.gc.fork;
	setupFork();

	import d.gc.signal;
	setupSignals();

	initThread();

	import d.gc.hooks;
	__sd_gc_register_global_segments();

	import d.rt.elf;
	registerTlsSegments();
}

void createThread(bool AllowStopTheWorld)() {
	enterBusyState();
	scope(exit) {
		if (AllowStopTheWorld) {
			allowStopTheWorld();
		}

		exitBusyState();
	}

	initThread();

	import d.rt.elf;
	registerTlsSegments();
}

void destroyThread() {
	/**
	 * Note: we are about to remove the thread from the active thread
	 * list, we do not want to suspend, because the thread will never be
	 * woken up. Therefore -- no exitBusyState.
	 */
	enterBusyState();

	threadCache.destroyThread();
	gThreadState.remove(&threadCache);
}

void preventStopTheWorld() {
	gThreadState.preventStopTheWorld();
}

void allowStopTheWorld() {
	gThreadState.allowStopTheWorld();
}

uint getRegisteredThreadCount() {
	return gThreadState.getRegisteredThreadCount();
}

uint getSuspendedThreadCount() {
	return gThreadState.getSuspendedThreadCount();
}

uint getRunningThreadCount() {
	return gThreadState.getRunningThreadCount();
}

void enterBusyState() {
	threadCache.state.enterBusyState();
}

void exitBusyState() {
	threadCache.state.exitBusyState();
}

void stopTheWorld() {
	gThreadState.stopTheWorld();
}

void restartTheWorld() {
	gThreadState.restartTheWorld();
}

void threadScan(ScanDg scan) {
	// Scan the registered TLS segments.
	foreach (s; threadCache.tlsSegments) {
		scan(s);
	}

	import d.gc.stack;
	scanStack(scan);
}

void scanSuspendedThreads(ScanDg scan) {
	gThreadState.scanSuspendedThreads(scan);
}

private:

void initThread() {
	assert(threadCache.state.busy, "Thread is not busy!");

	import d.gc.emap, d.gc.base;
	threadCache.initialize(&gExtentMap, &gBase);
	threadCache.activateGC();

	import d.gc.global;
	gThreadState.register(&threadCache);
}

struct ThreadState {
private:
	import d.sync.mutex;
	shared Mutex mStats;

	uint registeredThreadCount = 0;
	uint suspendedThreadCount = 0;

	Mutex mThreadList;
	ThreadRing registeredThreads;

	import d.sync.sharedlock;
	shared SharedLock stopTheWorldLock;

public:
	/**
	 * Stop the world prevention.
	 */
	void preventStopTheWorld() shared {
		stopTheWorldLock.sharedLock();
	}

	void allowStopTheWorld() shared {
		stopTheWorldLock.sharedUnlock();
	}

	/**
	 * Thread management.
	 */
	void register(ThreadCache* tcache) shared {
		mThreadList.lock();
		scope(exit) mThreadList.unlock();

		(cast(ThreadState*) &this).registerImpl(tcache);
	}

	void remove(ThreadCache* tcache) shared {
		mThreadList.lock();
		scope(exit) mThreadList.unlock();

		(cast(ThreadState*) &this).removeImpl(tcache);
	}

	auto getRegisteredThreadCount() shared {
		mStats.lock();
		scope(exit) mStats.unlock();

		return (cast(ThreadState*) &this).registeredThreadCount;
	}

	auto getSuspendedThreadCount() shared {
		mStats.lock();
		scope(exit) mStats.unlock();

		return (cast(ThreadState*) &this).suspendedThreadCount;
	}

	auto getRunningThreadCount() shared {
		mStats.lock();
		scope(exit) mStats.unlock();

		auto state = cast(ThreadState*) &this;
		return state.registeredThreadCount - state.suspendedThreadCount;
	}

	void stopTheWorld() shared {
		import d.gc.hooks;
		__sd_gc_pre_stop_the_world_hook();

		// Prevent any new threads from being created
		stopTheWorldLock.exclusiveLock();

		uint count;

		while (suspendRunningThreads(count++)) {
			import core.stdc.sched;
			sched_yield();
		}
	}

	void restartTheWorld() shared {
		while (resumeSuspendedThreads()) {
			import core.stdc.sched;
			sched_yield();
		}

		// Allow thread creation again.
		stopTheWorldLock.exclusiveUnlock();

		import d.gc.hooks;
		__sd_gc_post_restart_the_world_hook();
	}

	void scanSuspendedThreads(ScanDg scan) shared {
		assert(stopTheWorldLock.count == SharedLock.Exclusive);

		mThreadList.lock();
		scope(exit) mThreadList.unlock();

		(cast(ThreadState*) &this).scanSuspendedThreadsImpl(scan);
	}

private:
	void registerImpl(ThreadCache* tcache) {
		assert(mThreadList.isHeld(), "Mutex not held!");

		{
			mStats.lock();
			scope(exit) mStats.unlock();
			registeredThreadCount++;
		}

		registeredThreads.insert(tcache);
	}

	void removeImpl(ThreadCache* tcache) {
		assert(mThreadList.isHeld(), "Mutex not held!");

		{
			mStats.lock();
			scope(exit) mStats.unlock();
			registeredThreadCount--;
		}

		registeredThreads.remove(tcache);
	}

	bool suspendRunningThreads(uint count) shared {
		mThreadList.lock();
		scope(exit) mThreadList.unlock();

		return (cast(ThreadState*) &this).suspendRunningThreadsImpl(count);
	}

	bool suspendRunningThreadsImpl(uint count) {
		assert(mThreadList.isHeld(), "Mutex not held!");

		bool retry = false;
		uint suspended = 0;

		auto r = registeredThreads.range;
		while (!r.empty) {
			auto tc = r.front;
			scope(success) r.popFront();

			// Make sure we do not self suspend!
			if (tc is &threadCache) {
				continue;
			}

			auto ss = tc.state.suspendState;
			switch (ss) {
				case SuspendState.Detached:
					// We do not try to suspend detached threads.
					continue;

				case SuspendState.Delayed:
					// The thread will suspend by itself but hasn't yet.
					retry = true;
					continue;

				case SuspendState.Suspended:
					// The thread is already suspended.
					suspended++;
					continue;

				case SuspendState.None:
					// Notify the thread that it needs to be suspended.
					tc.state.notify();
					break;

				case SuspendState.Notified:
					// If after several attempts, the thread still hasn't suspended,
					// we check whether it should be detached.
					import d.gc.proc;
					if (count > 32 && isDetached(tc.tid)) {
						tc.state.detach();
						continue;
					}

					// The notification is cancelled when the signal cannot be
					// sent, so the thread was signaled. Signaling it again would
					// leave a blocked signal behind while it suspends, which
					// looks like a detached thread.
					retry = true;
					continue;

				default:
					assert(0, "Invalid thread state!");
			}

			retry = true;

			import d.gc.signal;
			if (suspendThread(tc) != 0) {
				tc.state.cancelNotification();
			}
		}

		mStats.lock();
		scope(exit) mStats.unlock();

		suspendedThreadCount = suspended;
		return retry;
	}

	bool resumeSuspendedThreads() shared {
		mThreadList.lock();
		scope(exit) mThreadList.unlock();

		return (cast(ThreadState*) &this).resumeSuspendedThreadsImpl();
	}

	bool resumeSuspendedThreadsImpl() {
		assert(mThreadList.isHeld(), "Mutex not held!");

		bool retry = false;
		uint suspended = 0;

		auto r = registeredThreads.range;
		while (!r.empty) {
			auto tc = r.front;
			scope(success) r.popFront();

			auto ss = tc.state.suspendState;
			switch (ss) {
				case SuspendState.Detached:
					// We do not try to resume detached threads.
					continue;

				case SuspendState.None:
					// The thread has resumed.
					continue;

				case SuspendState.Suspended:
					// The thread is suspended, we need to resume it.
					suspended++;
					tc.state.resume();
					break;

				case SuspendState.Resumed:
					// The thread was told to resume, but hasn't yet.
					break;

				default:
					assert(0, "Invalid thread state!");
			}

			retry = true;

			import d.gc.signal;
			resumeThread(tc);
		}

		mStats.lock();
		scope(exit) mStats.unlock();

		suspendedThreadCount = suspended;
		return retry;
	}

	void scanSuspendedThreadsImpl(ScanDg scan) {
		assert(mThreadList.isHeld(), "Mutex not held!");

		auto r = registeredThreads.range;
		while (!r.empty) {
			auto tc = r.front;
			scope(success) r.popFront();

			// If the thread isn't suspended or detached, move on.
			auto ss = tc.state.suspendState;
			if (ss != SuspendState.Suspended && ss != SuspendState.Detached) {
				continue;
			}

			// Scan the registered TLS segments.
			foreach (s; tc.tlsSegments) {
				scan(s);
			}

			// Only suspended thread have their stack properly set.
			// For detached threads, we just hope nothing's in there.
			if (ss == SuspendState.Suspended) {
				import d.gc.stack;
				scanStackRange(scan, tc.stackTop, tc.stackBottom);
			}
		}
	}
}

shared ThreadState gThreadState;
