// TouchDeck hardware probe.
//
// A standalone feasibility test, separate from the app. It answers, on this
// Mac's own trackpad, the questions the gesture engine depends on:
//   1. Do raw finger coordinates arrive, and can edges and corners be told apart?
//   2. Does the sensor go quiet when nobody touches it?
//   3. Which way of holding the pointer still works from a background process?
//   4. Do haptics fire from a background process?
//   5. Do brightness, volume and keyboard light read and write?
//
// Everything stays on this Mac: the only output is one log file next to the probe.

#import <Cocoa/Cocoa.h>
#import <CoreAudio/CoreAudio.h>
#import <AudioToolbox/AudioToolbox.h>
#import <IOKit/hidsystem/IOHIDLib.h>
#include <dlfcn.h>
#include <pthread.h>
#include <signal.h>
#include <sys/resource.h>
#include <sys/select.h>
#include <sys/sysctl.h>
#include <termios.h>
#include <unistd.h>

// MARK: Private framework, resolved at run time

typedef struct { float x, y; } MTPoint;
typedef struct { MTPoint position, velocity; } MTVector;
typedef struct {
    int32_t frame;
    double timestamp;
    int32_t identifier;
    int32_t state;
    int32_t fingerID;
    int32_t handID;
    MTVector normalized;
    float total;
    float pressure;
    float angle;
    float majorAxis;
    float minorAxis;
    MTVector absolute;
    int32_t unknown14;
    int32_t unknown15;
    float density;
} MTTouch;
_Static_assert(sizeof(MTTouch) == 96, "unexpected touch layout");

typedef void *MTDeviceRef;
typedef void (*MTFrameCallback)(MTDeviceRef, MTTouch *, int, double, int);

static struct {
    CFMutableArrayRef (*createList)(void);
    void (*registerFrame)(MTDeviceRef, MTFrameCallback);
    void (*unregisterFrame)(MTDeviceRef, MTFrameCallback);
    int (*start)(MTDeviceRef, int);
    int (*stop)(MTDeviceRef);
    int (*surface)(MTDeviceRef, int *, int *);
    int (*sensor)(MTDeviceRef, int *, int *);
    int (*family)(MTDeviceRef, int *);
    int (*deviceID)(MTDeviceRef, uint64_t *);
    bool (*builtIn)(MTDeviceRef);
    bool (*force)(MTDeviceRef);
    bool (*actuation)(MTDeviceRef);
    CFTypeRef (*actuatorCreate)(uint64_t);
    int (*actuatorOpen)(CFTypeRef, uint32_t);
    int (*actuatorClose)(CFTypeRef);
    int (*actuate)(CFTypeRef, int32_t, uint32_t, float, float);
} MT;

static bool loadMultitouch(void) {
    void *h = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY);
    if (!h) { printf("  Could not open MultitouchSupport: %s\n", dlerror()); return false; }
#define SYM(field, name) MT.field = dlsym(h, name)
    SYM(createList, "MTDeviceCreateList");
    SYM(registerFrame, "MTRegisterContactFrameCallback");
    SYM(unregisterFrame, "MTUnregisterContactFrameCallback");
    SYM(start, "MTDeviceStart");
    SYM(stop, "MTDeviceStop");
    SYM(surface, "MTDeviceGetSensorSurfaceDimensions");
    SYM(sensor, "MTDeviceGetSensorDimensions");
    SYM(family, "MTDeviceGetFamilyID");
    SYM(deviceID, "MTDeviceGetDeviceID");
    SYM(builtIn, "MTDeviceIsBuiltIn");
    SYM(force, "MTDeviceSupportsForce");
    SYM(actuation, "MTDeviceSupportsActuation");
    SYM(actuatorCreate, "MTActuatorCreateFromDeviceID");
    SYM(actuatorOpen, "MTActuatorOpen");
    SYM(actuatorClose, "MTActuatorClose");
    SYM(actuate, "MTActuatorActuate");
    return MT.createList && MT.registerFrame && MT.unregisterFrame && MT.start && MT.stop;
}

// MARK: Log

static FILE *logFile;
static pthread_mutex_t logLock = PTHREAD_MUTEX_INITIALIZER;

static void logLine(const char *fmt, ...) {
    va_list ap; va_start(ap, fmt);
    pthread_mutex_lock(&logLock);
    vfprintf(logFile, fmt, ap);
    fputc('\n', logFile);
    pthread_mutex_unlock(&logLock);
    va_end(ap);
}

// MARK: Pointer hold strategies

typedef enum { HoldNone = 0, HoldDetach = 1, HoldWarp = 2, HoldBoth = 3 } Hold;
static const char *holdName(Hold h) {
    return (const char *[]){"none", "detach", "warp", "detach+warp"}[h];
}

static CGPoint pointerLocation(void) {
    CGEventRef e = CGEventCreate(NULL);
    CGPoint p = CGEventGetLocation(e);
    CFRelease(e);
    return p;
}

// MARK: Step state, written from the framework's callback thread

typedef struct {
    int step;
    Hold hold;
    bool active;
    long callbacks, touchingFrames;
    double firstStamp, lastStamp, touchTime, travelMM;
    float minX, maxX, minY, maxY, maxPressure, maxTotal, maxMajor;
    int maxFingers, touches;
    MTPoint last;
    int lastID;
    bool haveLast, anchored;
    CGPoint anchor;
    double maxDrift, sumDrift;
    long driftSamples;
    int zoneHits[5];   // left, right, top, bottom, centre
    int cornerHits[4]; // TL, TR, BR, BL
} StepState;

static StepState S;
static pthread_mutex_t stateLock = PTHREAD_MUTEX_INITIALIZER;
static int hexDumps;
static uint64_t mainDeviceID;

static void releasePointer(void) { CGAssociateMouseAndMouseCursorPosition(true); }
static void restoreTerminal(void);
static void onSignal(int sig) {
    releasePointer();
    if (logFile) fflush(logFile);
    restoreTerminal();
    _exit(130);
}

static void frameCallback(MTDeviceRef dev, MTTouch *t, int n, double stamp, int frame) {
    pthread_mutex_lock(&stateLock);
    S.callbacks++;
    if (!S.firstStamp) S.firstStamp = stamp;
    double dt = S.lastStamp ? stamp - S.lastStamp : 0;
    S.lastStamp = stamp;
    int down = 0;
    for (int i = 0; i < n; i++) if (t[i].state == 3 || t[i].state == 4) down++;
    if (down > S.maxFingers) S.maxFingers = down;

    CGPoint ptr = pointerLocation();
    if (S.active && down > 0) {
        S.touchingFrames++;
        if (dt > 0 && dt < 0.1) S.touchTime += dt;
        if (!S.anchored) {
            S.anchored = true;
            S.anchor = ptr;
            if (S.hold == HoldDetach || S.hold == HoldBoth) CGAssociateMouseAndMouseCursorPosition(false);
        }
        if (S.hold == HoldWarp || S.hold == HoldBoth) CGWarpMouseCursorPosition(S.anchor);
        double d = hypot(ptr.x - S.anchor.x, ptr.y - S.anchor.y);
        S.sumDrift += d; S.driftSamples++;
        if (d > S.maxDrift) S.maxDrift = d;
    }
    for (int i = 0; i < n; i++) {
        MTTouch *f = &t[i];
        if (f->state != 3 && f->state != 4) continue;
        float x = f->normalized.position.x, y = f->normalized.position.y;
        if (S.touchingFrames <= 1) { S.minX = S.maxX = x; S.minY = S.maxY = y; }
        S.minX = fminf(S.minX, x); S.maxX = fmaxf(S.maxX, x);
        S.minY = fminf(S.minY, y); S.maxY = fmaxf(S.maxY, y);
        S.maxPressure = fmaxf(S.maxPressure, f->pressure);
        S.maxTotal = fmaxf(S.maxTotal, f->total);
        S.maxMajor = fmaxf(S.maxMajor, f->majorAxis);
        if (f->state == 3) {
            S.touches++;
            if (x < 0.2 && y > 0.75) S.cornerHits[0]++;
            else if (x > 0.8 && y > 0.75) S.cornerHits[1]++;
            else if (x > 0.8 && y < 0.25) S.cornerHits[2]++;
            else if (x < 0.2 && y < 0.25) S.cornerHits[3]++;
        }
        if (x < 0.10) S.zoneHits[0]++;
        else if (x > 0.90) S.zoneHits[1]++;
        else if (y > 0.86) S.zoneHits[2]++;
        else if (y < 0.14) S.zoneHits[3]++;
        else S.zoneHits[4]++;
        if (i == 0) {
            if (S.haveLast && S.lastID == f->identifier)
                S.travelMM += hypot(f->absolute.position.x - S.last.x, f->absolute.position.y - S.last.y);
            S.last = f->absolute.position; S.lastID = f->identifier; S.haveLast = true;
        }
    }
    int step = S.step; Hold hold = S.hold;
    pthread_mutex_unlock(&stateLock);

    if (n == 0) { logLine("{\"k\":\"f\",\"s\":%d,\"t\":%.4f,\"n\":0}", step, stamp); return; }
    if (hexDumps < 6 && down > 0) {
        hexDumps++;
        char hex[96 * 2 + 1];
        for (int i = 0; i < 96; i++) sprintf(hex + i * 2, "%02x", ((uint8_t *)t)[i]);
        logLine("{\"k\":\"raw\",\"stride\":%zu,\"hex\":\"%s\"}", sizeof(MTTouch), hex);
    }
    char buf[4096]; int o = 0;
    o += snprintf(buf + o, sizeof buf - o, "{\"k\":\"f\",\"s\":%d,\"h\":%d,\"t\":%.4f,\"n\":%d,\"cx\":%.1f,\"cy\":%.1f,\"c\":[", step, hold, stamp, n, ptr.x, ptr.y);
    for (int i = 0; i < n && o < 3500; i++) {
        MTTouch *f = &t[i];
        o += snprintf(buf + o, sizeof buf - o, "%s[%d,%d,%.4f,%.4f,%.2f,%.2f,%.3f,%.2f,%.2f,%.2f,%.2f]", i ? "," : "",
                      f->identifier, f->state, f->normalized.position.x, f->normalized.position.y,
                      f->absolute.position.x, f->absolute.position.y, f->total, f->pressure,
                      f->majorAxis, f->minorAxis, f->density);
    }
    snprintf(buf + o, sizeof buf - o, "]}");
    logLine("%s", buf);
}

// MARK: Terminal

static struct termios savedTerm;
static void rawMode(bool on) {
    if (on) {
        tcgetattr(0, &savedTerm);
        struct termios r = savedTerm;
        r.c_lflag &= ~(ICANON | ECHO);
        tcsetattr(0, TCSANOW, &r);
    } else tcsetattr(0, TCSANOW, &savedTerm);
}
static void restoreTerminal(void) { rawMode(false); }
static int keyWithin(double seconds) {
    fd_set fds; FD_ZERO(&fds); FD_SET(0, &fds);
    struct timeval tv = { (long)seconds, (int)((seconds - (long)seconds) * 1e6) };
    if (select(1, &fds, NULL, NULL, &tv) <= 0) return -1;
    char c; return read(0, &c, 1) == 1 ? c : -1;
}
static void flushKeys(void) { while (keyWithin(0) >= 0) {} }

static StepState snapshot(void) {
    pthread_mutex_lock(&stateLock); StepState s = S; pthread_mutex_unlock(&stateLock); return s;
}
static void beginStep(int step, Hold hold, bool active) {
    pthread_mutex_lock(&stateLock);
    memset(&S, 0, sizeof S); S.step = step; S.hold = hold; S.active = active;
    pthread_mutex_unlock(&stateLock);
}

typedef bool (^Done)(StepState s);

static StepState guided(int step, const char *title, Hold hold, double timeout, Done done) {
    printf("\n  \033[1m%s\033[0m\n", title);
    beginStep(step, hold, true);
    double t0 = CFAbsoluteTimeGetCurrent();
    for (;;) {
        StepState s = snapshot();
        double left = timeout - (CFAbsoluteTimeGetCurrent() - t0);
        int bar = (int)fmin(24, s.touchTime * 8);
        printf("\r  [%-24.*s] %2.0fs ", bar, "########################", fmax(0, left));
        fflush(stdout);
        if (done(s)) { printf("\r  \033[32mGot it.\033[0m Lift your finger.            \n"); break; }
        if (left <= 0) { printf("\r  Moving on.                                   \n"); break; }
        int k = keyWithin(0.08);
        if (k == 's') { printf("\r  Skipped.                                     \n"); break; }
    }
    StepState s = snapshot();
    releasePointer();
    logLine("{\"k\":\"step\",\"s\":%d,\"title\":\"%s\",\"hold\":\"%s\",\"callbacks\":%ld,\"touchingFrames\":%ld,\"touchTime\":%.2f,"
            "\"travelMM\":%.1f,\"x\":[%.3f,%.3f],\"y\":[%.3f,%.3f],\"maxPressure\":%.2f,\"maxTotal\":%.3f,\"maxMajor\":%.2f,"
            "\"maxFingers\":%d,\"touches\":%d,\"maxDrift\":%.1f,\"meanDrift\":%.1f,\"zones\":[%d,%d,%d,%d,%d],\"corners\":[%d,%d,%d,%d]}",
            step, title, holdName(hold), s.callbacks, s.touchingFrames, s.touchTime, s.travelMM, s.minX, s.maxX, s.minY, s.maxY,
            s.maxPressure, s.maxTotal, s.maxMajor, s.maxFingers, s.touches, s.maxDrift,
            s.driftSamples ? s.sumDrift / s.driftSamples : 0,
            s.zoneHits[0], s.zoneHits[1], s.zoneHits[2], s.zoneHits[3], s.zoneHits[4],
            s.cornerHits[0], s.cornerHits[1], s.cornerHits[2], s.cornerHits[3]);
    pthread_mutex_lock(&logLock); fflush(logFile); pthread_mutex_unlock(&logLock);
    usleep(500000);
    return s;
}

static bool ask(const char *question, const char *key) {
    flushKeys();
    printf("  %s (y/n) ", question); fflush(stdout);
    int k = -1;
    double t0 = CFAbsoluteTimeGetCurrent();
    while (k != 'y' && k != 'n' && k != 'Y' && k != 'N' && CFAbsoluteTimeGetCurrent() - t0 < 25) k = keyWithin(0.5);
    bool yes = k == 'y' || k == 'Y';
    printf("%s\n", k < 0 ? "no answer" : yes ? "yes" : "no");
    logLine("{\"k\":\"answer\",\"q\":\"%s\",\"a\":\"%s\"}", key, k < 0 ? "none" : yes ? "yes" : "no");
    return yes;
}

// MARK: System checks

static NSString *sysctlString(const char *name) {
    char buf[256]; size_t len = sizeof buf;
    return sysctlbyname(name, buf, &len, NULL, 0) == 0 ? @(buf) : @"?";
}
static NSString *quoted(id v) { return [[NSString stringWithFormat:@"%@", v ?: @"nil"] stringByReplacingOccurrencesOfString:@"\"" withString:@"'"]; }

static void logEnvironment(void) {
    NSOperatingSystemVersion v = NSProcessInfo.processInfo.operatingSystemVersion;
    logLine("{\"k\":\"env\",\"macOS\":\"%ld.%ld.%ld\",\"build\":\"%s\",\"model\":\"%s\",\"chip\":\"%s\"}",
            (long)v.majorVersion, (long)v.minorVersion, (long)v.patchVersion,
            sysctlString("kern.osversion").UTF8String, sysctlString("hw.model").UTF8String, sysctlString("machdep.cpu.brand_string").UTF8String);
    logLine("{\"k\":\"perm\",\"accessibility\":%d,\"listenPreflight\":%d,\"postPreflight\":%d,\"screenPreflight\":%d,\"hidListen\":%d}",
            AXIsProcessTrusted(), CGPreflightListenEventAccess(), CGPreflightPostEventAccess(), CGPreflightScreenCaptureAccess(),
            (int)IOHIDCheckAccess(kIOHIDRequestTypeListenEvent));
    for (NSString *domain in @[@"com.apple.AppleMultitouchTrackpad", @"com.apple.driver.AppleBluetoothMultitouch.trackpad"]) {
        NSArray *keys = @[@"Clicking", @"DragLock", @"Dragging", @"TrackpadThreeFingerDrag", @"ActuateDetents", @"ForceSuppressed",
                          @"FirstClickThreshold", @"TrackpadTwoFingerFromRightEdgeSwipeGesture", @"TrackpadCornerSecondaryClick"];
        NSMutableString *line = [NSMutableString string];
        for (NSString *key in keys) {
            id value = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, (__bridge CFStringRef)domain));
            [line appendFormat:@"%@\"%@\":\"%@\"", line.length ? @"," : @"", key, quoted(value)];
        }
        logLine("{\"k\":\"prefs\",\"domain\":\"%s\",%s}", domain.UTF8String, line.UTF8String);
    }
    NSDictionary *hot = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("AppleSymbolicHotKeys"), CFSTR("com.apple.symbolichotkeys")));
    for (NSString *key in @[@"28", @"29", @"30", @"31", @"184", @"32", @"33", @"36", @"64", @"65", @"79", @"81", @"160", @"163", @"175", @"190"]) {
        NSDictionary *e = hot[key];
        logLine("{\"k\":\"hotkey\",\"id\":%s,\"enabled\":\"%s\",\"params\":\"%s\"}", key.UTF8String, quoted(e[@"enabled"]).UTF8String,
                [[quoted([e[@"value"][@"parameters"] componentsJoinedByString:@","]) componentsSeparatedByString:@"\n"] componentsJoinedByString:@" "].UTF8String);
    }
    for (NSScreen *s in NSScreen.screens) {
        CGDirectDisplayID d = [s.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
        logLine("{\"k\":\"display\",\"id\":%u,\"builtin\":%d,\"frame\":\"%s\",\"scale\":%.1f,\"notch\":%.0f}", d, CGDisplayIsBuiltin(d),
                NSStringFromRect(s.frame).UTF8String, s.backingScaleFactor, s.safeAreaInsets.top);
    }
    NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
    logLine("{\"k\":\"front\",\"bundle\":\"%s\"}", quoted(front.bundleIdentifier).UTF8String);
}

static void checkBrightness(void) {
    void *h = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY);
    int (*get)(CGDirectDisplayID, float *) = h ? dlsym(h, "DisplayServicesGetBrightness") : NULL;
    int (*set)(CGDirectDisplayID, float) = h ? dlsym(h, "DisplayServicesSetBrightness") : NULL;
    bool (*can)(CGDirectDisplayID) = h ? dlsym(h, "DisplayServicesCanChangeBrightness") : NULL;
    if (!get || !set) { logLine("{\"k\":\"brightness\",\"ok\":0,\"why\":\"symbols missing\"}"); return; }
    CGDirectDisplayID ids[8]; uint32_t n = 0; CGGetActiveDisplayList(8, ids, &n);
    for (uint32_t i = 0; i < n; i++) {
        float before = -1, during = -1, after = -1;
        int rg = get(ids[i], &before);
        int canChange = can ? can(ids[i]) : -1;
        int rs = -999, rr = -999;
        if (rg == 0) {
            float target = before > 0.5 ? before - 0.08f : before + 0.08f;
            rs = set(ids[i], target); usleep(250000);
            get(ids[i], &during);
            rr = set(ids[i], before); usleep(150000);
            get(ids[i], &after);
            printf("  Brightness, display %u: read %.0f%%, moved to %.0f%%, back to %.0f%%\n", ids[i], before * 100, during * 100, after * 100);
        } else printf("  Brightness, display %u: not controllable this way (%d)\n", ids[i], rg);
        logLine("{\"k\":\"brightness\",\"id\":%u,\"get\":%d,\"can\":%d,\"set\":%d,\"restore\":%d,\"before\":%.3f,\"during\":%.3f,\"after\":%.3f}",
                ids[i], rg, canChange, rs, rr, before, during, after);
    }
}

static void checkKeyboardLight(void) {
    dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY);
    Class cls = NSClassFromString(@"KeyboardBrightnessClient");
    id client = [cls new];
    SEL idsSel = NSSelectorFromString(@"copyKeyboardBacklightIDs"), getSel = NSSelectorFromString(@"brightnessForKeyboard:"),
        setSel = NSSelectorFromString(@"setBrightness:forKeyboard:");
    if (![client respondsToSelector:idsSel] || ![client respondsToSelector:getSel]) {
        logLine("{\"k\":\"keyboard\",\"class\":%d,\"ok\":0}", cls != nil); printf("  Keyboard light: not available\n"); return;
    }
    NSArray *(*ids)(id, SEL) = (void *)[client methodForSelector:idsSel];
    float (*get)(id, SEL, unsigned long long) = (void *)[client methodForSelector:getSel];
    BOOL (*set)(id, SEL, float, unsigned long long) = (void *)[client methodForSelector:setSel];
    NSArray *list = ids(client, idsSel);
    for (NSNumber *k in list) {
        unsigned long long kid = k.unsignedLongLongValue;
        float before = get(client, getSel, kid);
        float target = before > 0.5 ? before - 0.2f : before + 0.2f;
        BOOL ok = set ? set(client, setSel, target, kid) : NO; usleep(350000);
        float during = get(client, getSel, kid);
        if (set) set(client, setSel, before, kid);
        printf("  Keyboard light: read %.0f%%, moved to %.0f%%, restored\n", before * 100, during * 100);
        logLine("{\"k\":\"keyboard\",\"id\":%llu,\"before\":%.3f,\"set\":%d,\"during\":%.3f}", kid, before, ok, during);
    }
    if (!list.count) logLine("{\"k\":\"keyboard\",\"ids\":0}");
}

static void checkVolume(void) {
    AudioObjectPropertyAddress a = { kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    AudioDeviceID dev = 0; UInt32 size = sizeof dev;
    OSStatus e = AudioObjectGetPropertyData(kAudioObjectSystemObject, &a, 0, NULL, &size, &dev);
    AudioObjectPropertyAddress va = { kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput, kAudioObjectPropertyElementMain };
    AudioObjectPropertyAddress ma = { kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput, kAudioObjectPropertyElementMain };
    Float32 before = -1, during = -1, after = -1; UInt32 fs = sizeof(Float32);
    Boolean settable = false, hasMute = AudioObjectHasProperty(dev, &ma);
    OSStatus g = AudioObjectGetPropertyData(dev, &va, 0, NULL, &fs, &before);
    AudioObjectIsPropertySettable(dev, &va, &settable);
    OSStatus s = -1;
    if (g == noErr && settable) {
        Float32 target = before > 0.5 ? before - 0.06f : before + 0.06f;
        s = AudioObjectSetPropertyData(dev, &va, 0, NULL, sizeof target, &target); usleep(150000);
        AudioObjectGetPropertyData(dev, &va, 0, NULL, &fs, &during);
        AudioObjectSetPropertyData(dev, &va, 0, NULL, sizeof before, &before); usleep(100000);
        AudioObjectGetPropertyData(dev, &va, 0, NULL, &fs, &after);
        printf("  Volume: read %.0f%%, moved to %.0f%%, back to %.0f%%\n", before * 100, during * 100, after * 100);
    } else printf("  Volume: this output has no volume control\n");
    logLine("{\"k\":\"volume\",\"dev\":%d,\"get\":%d,\"settable\":%d,\"set\":%d,\"mute\":%d,\"before\":%.3f,\"during\":%.3f,\"after\":%.3f}",
            (int)e, (int)g, settable, (int)s, hasMute, before, during, after);
}

static void checkNowPlaying(void) {
    void *h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    void (*info)(dispatch_queue_t, void (^)(CFDictionaryRef)) = h ? dlsym(h, "MRMediaRemoteGetNowPlayingInfo") : NULL;
    if (!info) { logLine("{\"k\":\"mediaremote\",\"ok\":0}"); return; }
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    __block long count = -1;
    info(dispatch_get_global_queue(0, 0), ^(CFDictionaryRef d) { count = d ? CFDictionaryGetCount(d) : 0; dispatch_semaphore_signal(sem); });
    long timedOut = dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 1500 * NSEC_PER_MSEC));
    logLine("{\"k\":\"mediaremote\",\"ok\":1,\"timedOut\":%ld,\"keys\":%ld}", timedOut, count);
}

static double cpuSeconds(void) {
    struct rusage r; getrusage(RUSAGE_SELF, &r);
    return r.ru_utime.tv_sec + r.ru_utime.tv_usec / 1e6 + r.ru_stime.tv_sec + r.ru_stime.tv_usec / 1e6;
}

// MARK: Main

int main(int argc, const char *argv[]) {
    if (argc > 1 && strcmp(argv[1], "--version-check") == 0) { puts("trackpad-probe 1"); return 0; }
    @autoreleasepool {
        const char *path = argc > 1 ? argv[1] : "probe-log.jsonl";
        logFile = fopen(path, "w");
        if (!logFile) { printf("Could not write %s\n", path); return 1; }
        setvbuf(logFile, NULL, _IOFBF, 1 << 16);
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        signal(SIGINT, onSignal); signal(SIGTERM, onSignal); signal(SIGHUP, onSignal);
        rawMode(true);

        printf("\033[2J\033[H\n  \033[1mTouchDeck trackpad test\033[0m\n");
        printf("  About a minute. Each step moves on by itself. Press s to skip one, Control-C to stop.\n");
        logEnvironment();

        if (!loadMultitouch()) { logLine("{\"k\":\"fatal\",\"why\":\"MultitouchSupport missing\"}"); fclose(logFile); rawMode(false); return 2; }
        CFMutableArrayRef list = MT.createList();
        CFIndex count = list ? CFArrayGetCount(list) : 0;
        MTDeviceRef chosen = NULL;
        for (CFIndex i = 0; i < count; i++) {
            MTDeviceRef d = (MTDeviceRef)CFArrayGetValueAtIndex(list, i);
            int w = 0, hh = 0, rows = 0, cols = 0, fam = 0; uint64_t did = 0;
            if (MT.surface) MT.surface(d, &w, &hh);
            if (MT.sensor) MT.sensor(d, &rows, &cols);
            if (MT.family) MT.family(d, &fam);
            if (MT.deviceID) MT.deviceID(d, &did);
            bool built = MT.builtIn ? MT.builtIn(d) : false;
            logLine("{\"k\":\"device\",\"i\":%ld,\"builtIn\":%d,\"family\":%d,\"surface\":[%d,%d],\"sensor\":[%d,%d],\"force\":%d,\"actuation\":%d}",
                    (long)i, built, fam, w, hh, rows, cols, MT.force ? MT.force(d) : -1, MT.actuation ? MT.actuation(d) : -1);
            printf("  Found a %s trackpad, %.0f x %.0f mm\n", built ? "built-in" : "separate", w / 100.0, hh / 100.0);
            if (!chosen || built) { chosen = d; mainDeviceID = did; }
        }
        if (!chosen) { printf("  No trackpad found.\n"); logLine("{\"k\":\"fatal\",\"why\":\"no device\"}"); fclose(logFile); rawMode(false); return 3; }
        MT.registerFrame(chosen, frameCallback);
        int started = MT.start(chosen, 0);
        logLine("{\"k\":\"start\",\"r\":%d}", started);

        printf("\n  \033[1mHands off the trackpad for 3 seconds.\033[0m\n");
        usleep(700000);
        beginStep(0, HoldNone, false);
        double cpu0 = cpuSeconds(), w0 = CFAbsoluteTimeGetCurrent();
        usleep(3000000);
        StepState idle = snapshot();
        logLine("{\"k\":\"idle\",\"callbacks\":%ld,\"cpuPercent\":%.3f}", idle.callbacks, 100 * (cpuSeconds() - cpu0) / (CFAbsoluteTimeGetCurrent() - w0));
        printf("  Frames while untouched: %ld\n", idle.callbacks);

        Done slid = ^bool(StepState s) { return s.touchTime > 2.2 && s.travelMM > 60; };
        StepState r[12];
        r[1] = guided(1, "1. Slide one finger up and down along the LEFT edge", HoldNone, 14, slid);
        r[2] = guided(2, "2. Now up and down along the RIGHT edge", HoldDetach, 14, slid);
        r[3] = guided(3, "3. LEFT edge once more", HoldWarp, 14, slid);
        r[4] = guided(4, "4. RIGHT edge once more", HoldBoth, 14, slid);
        r[5] = guided(5, "5. Slide left and right along the TOP edge", HoldBoth, 14, slid);
        r[6] = guided(6, "6. Slide left and right along the BOTTOM edge", HoldBoth, 14, slid);
        r[7] = guided(7, "7. Tap each corner once: top left, top right, bottom right, bottom left", HoldNone, 16,
                      ^bool(StepState s) { return s.cornerHits[0] && s.cornerHits[1] && s.cornerHits[2] && s.cornerHits[3]; });
        r[8] = guided(8, "8. Scroll up and down with TWO fingers in the middle", HoldNone, 12,
                      ^bool(StepState s) { return s.maxFingers >= 2 && s.touchTime > 1.6; });
        r[9] = guided(9, "9. Press the middle firmly until it clicks twice (a force click)", HoldNone, 12,
                      ^bool(StepState s) { return s.touchTime > 1.8 && s.maxPressure > 0; });

        printf("\n  \033[1m10. Rest one finger on the trackpad and keep it there.\033[0m\n");
        beginStep(10, HoldNone, false);
        double wait0 = CFAbsoluteTimeGetCurrent();
        while (snapshot().maxFingers < 1 && CFAbsoluteTimeGetCurrent() - wait0 < 10) usleep(50000);
        usleep(900000);
        CFTypeRef act = MT.actuatorCreate ? MT.actuatorCreate(mainDeviceID) : NULL;
        int opened = act && MT.actuatorOpen ? MT.actuatorOpen(act, 0) : -1;
        printf("  Three taps from the trackpad motor...\n");
        for (int i = 0; i < 3; i++) {
            int res = opened == 0 ? MT.actuate(act, (int32_t[]){4, 5, 6}[i], 0, 0, 0) : -1;
            logLine("{\"k\":\"actuate\",\"id\":%d,\"open\":%d,\"r\":%d}", (int[]){4, 5, 6}[i], opened, res);
            usleep(450000);
        }
        ask("Did you feel them?", "private-actuator");
        printf("  Keep the finger there. Three taps the public way...\n");
        usleep(900000);
        for (int i = 0; i < 3; i++) {
            [NSHapticFeedbackManager.defaultPerformer performFeedbackPattern:(NSHapticFeedbackPattern)i performanceTime:NSHapticFeedbackPerformanceTimeNow];
            [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.45]];
        }
        ask("Did you feel those?", "public-haptics");
        if (act && opened == 0) MT.actuatorClose(act);

        printf("\n  \033[1mLast part, nothing to do:\033[0m brightness, volume and keyboard light move briefly and return.\n");
        checkBrightness(); checkVolume(); checkKeyboardLight(); checkNowPlaying();

        MT.unregisterFrame(chosen, frameCallback);
        MT.stop(chosen);
        releasePointer();

        printf("\n  \033[1mResults\033[0m\n");
        const char *names[] = {"", "Left edge", "Right edge", "Left edge", "Right edge", "Top edge", "Bottom edge"};
        for (int i = 1; i <= 6; i++) {
            int total = 0; for (int z = 0; z < 5; z++) total += r[i].zoneHits[z];
            int want = (int[]){0, 0, 1, 0, 1, 2, 3}[i];
            printf("  %-12s %3.0f%% of samples in the right zone, pointer moved %4.0f px (hold: %s)\n",
                   names[i], total ? 100.0 * r[i].zoneHits[want] / total : 0, r[i].maxDrift, holdName(r[i].hold));
        }
        logLine("{\"k\":\"done\"}");
        fclose(logFile);
        rawMode(false);
        printf("\n  Done. The log is saved next to this test. You can close this window.\n\n");
    }
    return 0;
}
