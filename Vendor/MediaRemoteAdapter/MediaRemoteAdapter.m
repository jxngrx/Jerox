#import <CommonCrypto/CommonDigest.h>
#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <errno.h>
#import <fcntl.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>
#import <sys/event.h>
#import <sys/time.h>
#import <unistd.h>

typedef void (*MRGetNowPlayingInfoFn)(dispatch_queue_t, void (^)(CFDictionaryRef));
typedef void (*MRGetIsPlayingFn)(dispatch_queue_t, void (^)(BOOL));
typedef void (*MRGetClientFn)(dispatch_queue_t, void (^)(id));
typedef void (*MRGetPIDFn)(dispatch_queue_t, void (^)(pid_t));
typedef void (*MRGetSupportedCommandsFn)(dispatch_queue_t, void (^)(CFArrayRef));
typedef void (*MRRegisterFn)(dispatch_queue_t);
typedef void (*MRUnregisterFn)(void);
typedef Boolean (*MRSendCommandFn)(int, CFDictionaryRef);
typedef void (*MRSetElapsedTimeFn)(double);
typedef CFStringRef (*MRClientGetBundleIdFn)(id);
typedef CFStringRef (*MRClientGetDisplayNameFn)(id);
typedef CFStringRef (*MRClientGetParentBundleIdFn)(id);
typedef int (*MRClientGetPidFn)(id);
typedef int (*MRCommandInfoGetCommandFn)(id);
typedef Boolean (*MRCommandInfoGetEnabledFn)(id);

typedef struct {
    void *handle;
    MRGetNowPlayingInfoFn getInfo;
    MRGetIsPlayingFn getIsPlaying;
    MRGetClientFn getClient;
    MRGetPIDFn getPID;
    MRGetSupportedCommandsFn getSupportedCommands;
    MRRegisterFn registerNotifications;
    MRUnregisterFn unregisterNotifications;
    MRSendCommandFn sendCommand;
    MRSetElapsedTimeFn setElapsedTime;
    MRClientGetBundleIdFn clientGetBundleId;
    MRClientGetDisplayNameFn clientGetDisplayName;
    MRClientGetParentBundleIdFn clientGetParentBundleId;
    MRClientGetPidFn clientGetPid;
    MRCommandInfoGetCommandFn commandInfoGetCommand;
    MRCommandInfoGetEnabledFn commandInfoGetEnabled;
} MRAPI;

static MRAPI gAPI;
static dispatch_queue_t gMRQueue;
static dispatch_queue_t gEmitQueue;
static dispatch_block_t gPendingEmit;
static NSString *gLastArtworkKey;
static BOOL gStreamRegistered = NO;

static BOOL load_mr_api(void) {
    if (gAPI.handle != NULL) return YES;
    gAPI.handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    if (!gAPI.handle) return NO;

    gAPI.getInfo = dlsym(gAPI.handle, "MRMediaRemoteGetNowPlayingInfo");
    gAPI.getIsPlaying = dlsym(gAPI.handle, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    gAPI.getClient = dlsym(gAPI.handle, "MRMediaRemoteGetNowPlayingClient");
    gAPI.getPID = dlsym(gAPI.handle, "MRMediaRemoteGetNowPlayingApplicationPID");
    gAPI.getSupportedCommands = dlsym(gAPI.handle, "MRMediaRemoteGetSupportedCommands");
    gAPI.registerNotifications = dlsym(gAPI.handle, "MRMediaRemoteRegisterForNowPlayingNotifications");
    gAPI.unregisterNotifications = dlsym(gAPI.handle, "MRMediaRemoteUnregisterForNowPlayingNotifications");
    gAPI.sendCommand = dlsym(gAPI.handle, "MRMediaRemoteSendCommand");
    gAPI.setElapsedTime = dlsym(gAPI.handle, "MRMediaRemoteSetElapsedTime");
    gAPI.clientGetBundleId = dlsym(gAPI.handle, "MRNowPlayingClientGetBundleIdentifier");
    gAPI.clientGetDisplayName = dlsym(gAPI.handle, "MRNowPlayingClientGetDisplayName");
    gAPI.clientGetParentBundleId = dlsym(gAPI.handle, "MRNowPlayingClientGetParentAppBundleIdentifier");
    gAPI.clientGetPid = dlsym(gAPI.handle, "MRNowPlayingClientGetProcessIdentifier");
    gAPI.commandInfoGetCommand = dlsym(gAPI.handle, "MRMediaRemoteCommandInfoGetCommand");
    gAPI.commandInfoGetEnabled = dlsym(gAPI.handle, "MRMediaRemoteCommandInfoGetEnabled");

    return (gAPI.getInfo != NULL && gAPI.getIsPlaying != NULL && gAPI.getClient != NULL);
}

static NSString *resolve_notification_name(NSString *symbolName) {
    CFStringRef *ref = dlsym(gAPI.handle, [symbolName UTF8String]);
    if (ref && *ref) {
        return (__bridge NSString *)(*ref);
    }
    return symbolName;
}

static NSString *sha256_hex(NSData *data) {
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return hex;
}

static NSString *string_value(NSDictionary *dict, NSString *key) {
    id val = dict[key];
    return [val isKindOfClass:[NSString class]] ? val : nil;
}

static NSNumber *number_value(NSDictionary *dict, NSString *key) {
    id val = dict[key];
    return [val isKindOfClass:[NSNumber class]] ? val : nil;
}

static void write_json_line(NSDictionary *payload) {
    NSError *err = nil;
    NSData *json = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&err];
    if (!json || err) return;
    fwrite(json.bytes, 1, json.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

static void cleanup_and_exit(int code) {
    if (gStreamRegistered && gAPI.unregisterNotifications) {
        gStreamRegistered = NO;
        gAPI.unregisterNotifications();
    }
    fflush(stdout);
    fflush(stderr);
    _exit(code);
}

static NSDictionary *fetch_snapshot(BOOL deduplicateArtwork, BOOL *outCallbacksOK) {
    dispatch_group_t group = dispatch_group_create();

    __block NSDictionary *infoDict = nil;
    __block BOOL isPlaying = NO;
    __block BOOL infoDone = NO;
    __block BOOL playingDone = NO;
    __block BOOL clientDone = NO;
    __block NSString *bundleId = nil;
    __block NSString *parentBundleId = nil;
    __block NSString *displayName = nil;
    __block int clientPID = 0;
    __block NSMutableArray<NSNumber *> *supportedCommands = [NSMutableArray array];

    dispatch_group_enter(group);
    gAPI.getInfo(gMRQueue, ^(CFDictionaryRef info) {
        if (info) {
            infoDict = [(__bridge NSDictionary *)info copy];
        }
        infoDone = YES;
        dispatch_group_leave(group);
    });

    dispatch_group_enter(group);
    gAPI.getIsPlaying(gMRQueue, ^(BOOL playing) {
        isPlaying = playing;
        playingDone = YES;
        dispatch_group_leave(group);
    });

    dispatch_group_enter(group);
    gAPI.getClient(gMRQueue, ^(id client) {
        if (client) {
            if (gAPI.clientGetBundleId) {
                CFStringRef bid = gAPI.clientGetBundleId(client);
                if (bid) bundleId = [(__bridge NSString *)bid copy];
            }
            if (gAPI.clientGetParentBundleId) {
                CFStringRef pbid = gAPI.clientGetParentBundleId(client);
                if (pbid) parentBundleId = [(__bridge NSString *)pbid copy];
            }
            if (gAPI.clientGetDisplayName) {
                CFStringRef name = gAPI.clientGetDisplayName(client);
                if (name) displayName = [(__bridge NSString *)name copy];
            }
            if (gAPI.clientGetPid) {
                clientPID = gAPI.clientGetPid(client);
            }
        }
        clientDone = YES;
        dispatch_group_leave(group);
    });

    if (gAPI.getPID) {
        dispatch_group_enter(group);
        gAPI.getPID(gMRQueue, ^(pid_t pid) {
            if (clientPID <= 0 && pid > 0) {
                clientPID = (int)pid;
            }
            dispatch_group_leave(group);
        });
    }

    if (gAPI.getSupportedCommands && gAPI.commandInfoGetCommand && gAPI.commandInfoGetEnabled) {
        dispatch_group_enter(group);
        gAPI.getSupportedCommands(gMRQueue, ^(CFArrayRef cmds) {
            if (cmds) {
                NSArray *arr = (__bridge NSArray *)cmds;
                for (id item in arr) {
                    if (gAPI.commandInfoGetEnabled(item)) {
                        [supportedCommands addObject:@(gAPI.commandInfoGetCommand(item))];
                    }
                }
            }
            dispatch_group_leave(group);
        });
    }

    long waitResult = dispatch_group_wait(group, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC));
    if (outCallbacksOK) {
        *outCallbacksOK = (waitResult == 0 && infoDone && playingDone && clientDone);
    }

    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    out[@"playing"] = @(isPlaying);
    out[@"processIdentifier"] = @(clientPID);
    out[@"bundleIdentifier"] = bundleId ?: [NSNull null];
    out[@"parentApplicationBundleIdentifier"] = parentBundleId ?: [NSNull null];
    out[@"applicationName"] = displayName ?: [NSNull null];
    out[@"supportedCommands"] = supportedCommands;

    if (infoDict) {
        NSString *title = string_value(infoDict, @"kMRMediaRemoteNowPlayingInfoTitle");
        NSString *artist = string_value(infoDict, @"kMRMediaRemoteNowPlayingInfoArtist");
        NSString *album = string_value(infoDict, @"kMRMediaRemoteNowPlayingInfoAlbum");
        NSNumber *duration = number_value(infoDict, @"kMRMediaRemoteNowPlayingInfoDuration");
        NSNumber *elapsed = number_value(infoDict, @"kMRMediaRemoteNowPlayingInfoElapsedTime");
        NSNumber *rate = number_value(infoDict, @"kMRMediaRemoteNowPlayingInfoPlaybackRate");
        NSDate *timestamp = [infoDict[@"kMRMediaRemoteNowPlayingInfoTimestamp"] isKindOfClass:[NSDate class]]
            ? infoDict[@"kMRMediaRemoteNowPlayingInfoTimestamp"]
            : nil;
        NSString *contentId = string_value(infoDict, @"kMRMediaRemoteNowPlayingInfoContentItemIdentifier");

        out[@"title"] = title ?: [NSNull null];
        out[@"artist"] = artist ?: [NSNull null];
        out[@"album"] = album ?: [NSNull null];
        out[@"duration"] = duration ?: [NSNull null];
        out[@"elapsedTime"] = elapsed ?: [NSNull null];
        out[@"playbackRate"] = rate ?: [NSNull null];
        out[@"contentItemIdentifier"] = contentId ?: [NSNull null];
        if (timestamp) {
            out[@"timestamp"] = @([timestamp timeIntervalSince1970]);
        } else {
            out[@"timestamp"] = [NSNull null];
        }

        NSData *artworkData = [infoDict[@"kMRMediaRemoteNowPlayingInfoArtworkData"] isKindOfClass:[NSData class]]
            ? infoDict[@"kMRMediaRemoteNowPlayingInfoArtworkData"]
            : nil;
        NSString *artworkMime = string_value(infoDict, @"kMRMediaRemoteNowPlayingInfoArtworkMIMEType");
        NSString *artworkId = string_value(infoDict, @"kMRMediaRemoteNowPlayingInfoArtworkIdentifier");

        if (artworkData && artworkData.length > 0) {
            NSString *effectiveKey = artworkId.length > 0 ? artworkId : sha256_hex(artworkData);
            out[@"artworkIdentifier"] = effectiveKey;
            out[@"artworkMIMEType"] = artworkMime ?: [NSNull null];
            if (deduplicateArtwork && gLastArtworkKey && [gLastArtworkKey isEqualToString:effectiveKey]) {
                out[@"artworkUnchanged"] = @YES;
            } else {
                gLastArtworkKey = effectiveKey;
                out[@"artworkData"] = [artworkData base64EncodedStringWithOptions:0];
                out[@"artworkUnchanged"] = @NO;
            }
            out[@"artworkCleared"] = @NO;
        } else {
            BOOL hadArt = (gLastArtworkKey != nil);
            gLastArtworkKey = nil;
            out[@"artworkUnchanged"] = @NO;
            out[@"artworkCleared"] = @(hadArt);
        }
    } else {
        BOOL hadArt = (gLastArtworkKey != nil);
        gLastArtworkKey = nil;
        out[@"artworkUnchanged"] = @NO;
        out[@"artworkCleared"] = @(hadArt);
    }

    return out;
}

static void emit_snapshot(BOOL deduplicateArtwork) {
    @autoreleasepool {
        NSDictionary *snap = fetch_snapshot(deduplicateArtwork, NULL);
        write_json_line(snap);
    }
}

static void schedule_debounced_emit(void) {
    dispatch_async(gEmitQueue, ^{
        if (gPendingEmit) {
            dispatch_block_cancel(gPendingEmit);
        }
        gPendingEmit = dispatch_block_create(0, ^{
            emit_snapshot(YES);
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_MSEC), gEmitQueue, gPendingEmit);
    });
}

static void handle_stdin_command(NSString *line) {
    NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;

    if ([trimmed isEqualToString:@"refresh"]) {
        dispatch_async(gEmitQueue, ^{ emit_snapshot(YES); });
    } else if ([trimmed isEqualToString:@"refresh_full"]) {
        dispatch_async(gEmitQueue, ^{ emit_snapshot(NO); });
    } else if ([trimmed hasPrefix:@"send "]) {
        int cmd = [[trimmed substringFromIndex:5] intValue];
        if (gAPI.sendCommand) {
            gAPI.sendCommand(cmd, NULL);
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 120 * NSEC_PER_MSEC), gEmitQueue, ^{
            emit_snapshot(YES);
        });
    } else if ([trimmed hasPrefix:@"seek "]) {
        double secs = [[trimmed substringFromIndex:5] doubleValue];
        if (secs < 0) secs = 0;
        if (gAPI.setElapsedTime) {
            gAPI.setElapsedTime(secs);
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 120 * NSEC_PER_MSEC), gEmitQueue, ^{
            emit_snapshot(YES);
        });
    } else if ([trimmed isEqualToString:@"quit"]) {
        cleanup_and_exit(0);
    }
}

static void start_stdin_listener(void) {
    int flags = fcntl(STDIN_FILENO, F_GETFL, 0);
    if (flags >= 0) {
        fcntl(STDIN_FILENO, F_SETFL, flags | O_NONBLOCK);
    }
    static NSMutableData *buffer;
    buffer = [NSMutableData data];
    dispatch_source_t src = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, STDIN_FILENO, 0, gEmitQueue);
    dispatch_source_set_event_handler(src, ^{
        char chunk[1024];
        while (1) {
            ssize_t n = read(STDIN_FILENO, chunk, sizeof(chunk));
            if (n > 0) {
                [buffer appendBytes:chunk length:(NSUInteger)n];
                while (1) {
                    const char *bytes = (const char *)buffer.bytes;
                    const char *nl = memchr(bytes, '\n', buffer.length);
                    if (!nl) break;
                    NSUInteger len = (NSUInteger)(nl - bytes);
                    NSString *line = [[NSString alloc] initWithBytes:bytes length:len encoding:NSUTF8StringEncoding];
                    [buffer replaceBytesInRange:NSMakeRange(0, len + 1) withBytes:NULL length:0];
                    if (line) handle_stdin_command(line);
                }
            } else if (n == 0) {
                // Parent closed pipe.
                cleanup_and_exit(0);
            } else {
                if (errno == EAGAIN || errno == EWOULDBLOCK) break;
                cleanup_and_exit(0);
            }
        }
    });
    dispatch_resume(src);
    // Keep source alive for process lifetime.
    CFRetain((__bridge CFTypeRef)src);
}

static void start_parent_watchdog(pid_t parentPID) {
    if (parentPID <= 1) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        int kq = kqueue();
        if (kq < 0) return;
        struct kevent kev;
        EV_SET(&kev, parentPID, EVFILT_PROC, EV_ADD | EV_ENABLE | EV_ONESHOT, NOTE_EXIT, 0, NULL);
        if (kevent(kq, &kev, 1, NULL, 0, NULL) == 0) {
            struct kevent event;
            int n = kevent(kq, NULL, 0, &event, 1, NULL);
            if (n > 0) {
                // Exit immediately without racing MR queues; mediaremoted cleans up XPC on disconnect.
                _exit(0);
            }
        }
        close(kq);
    });
}

static int run_stream_mode(const char *parentPidEnv) {
    if (!gAPI.registerNotifications) {
        write_json_line(@{@"error": @"MRMediaRemoteRegisterForNowPlayingNotifications unavailable"});
        return 2;
    }

    pid_t parentPID = parentPidEnv ? (pid_t)atoi(parentPidEnv) : getppid();
    start_parent_watchdog(parentPID);
    start_stdin_listener();

    gAPI.registerNotifications(gMRQueue);
    gStreamRegistered = YES;

    NSArray<NSString *> *symbols = @[
        @"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationClientStateDidChange",
    ];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    for (NSString *sym in symbols) {
        NSString *name = resolve_notification_name(sym);
        [nc addObserverForName:name object:nil queue:nil usingBlock:^(__unused NSNotification *note) {
            schedule_debounced_emit();
        }];
    }

    // Emit initial snapshot immediately.
    dispatch_async(gEmitQueue, ^{
        emit_snapshot(NO);
    });

    CFRunLoopRun();
    return 0;
}

static int run_command(void) {
    @autoreleasepool {
        gMRQueue = dispatch_queue_create("com.jxngrx.jerox.mediaremote", DISPATCH_QUEUE_SERIAL);
        gEmitQueue = dispatch_queue_create("com.jxngrx.jerox.mediaremote.emit", DISPATCH_QUEUE_SERIAL);

        if (!load_mr_api()) {
            write_json_line(@{@"ok": @NO, @"error": @"Failed to load MediaRemote framework symbols"});
            return 1;
        }

        const char *cmdEnv = getenv("MR_ADAPTER_CMD");
        const char *argEnv = getenv("MR_ADAPTER_ARG");
        const char *parentEnv = getenv("MR_ADAPTER_PARENT_PID");
        NSString *cmd = cmdEnv ? [NSString stringWithUTF8String:cmdEnv] : @"get";

        if ([cmd isEqualToString:@"get"]) {
            BOOL ok = NO;
            NSDictionary *snap = fetch_snapshot(NO, &ok);
            write_json_line(snap);
            return ok ? 0 : 2;
        } else if ([cmd isEqualToString:@"stream"]) {
            return run_stream_mode(parentEnv);
        } else if ([cmd isEqualToString:@"send"]) {
            if (!argEnv || !gAPI.sendCommand) {
                write_json_line(@{@"ok": @NO, @"error": @"Missing command ID or MRMediaRemoteSendCommand unavailable"});
                return 2;
            }
            int mrCmd = atoi(argEnv);
            Boolean ok = gAPI.sendCommand(mrCmd, NULL);
            write_json_line(@{@"ok": @(ok != 0), @"command": @(mrCmd)});
            return ok ? 0 : 3;
        } else if ([cmd isEqualToString:@"seek"]) {
            if (!argEnv || !gAPI.setElapsedTime) {
                write_json_line(@{@"ok": @NO, @"error": @"Missing position or MRMediaRemoteSetElapsedTime unavailable"});
                return 2;
            }
            double secs = atof(argEnv);
            if (secs < 0) secs = 0;
            gAPI.setElapsedTime(secs);
            write_json_line(@{@"ok": @YES, @"position": @(secs)});
            return 0;
        } else if ([cmd isEqualToString:@"test"]) {
            BOOL callbacksOK = NO;
            NSDictionary *snap = fetch_snapshot(NO, &callbacksOK);
            BOOL hasClient = [snap[@"bundleIdentifier"] isKindOfClass:[NSString class]];
            BOOL hasRegister = (gAPI.registerNotifications != NULL);
            BOOL hasSend = (gAPI.sendCommand != NULL);
            BOOL hasSeek = (gAPI.setElapsedTime != NULL);
            write_json_line(@{
                @"ok": @(callbacksOK),
                @"callbacksOK": @(callbacksOK),
                @"hasClient": @(hasClient),
                @"hasRegister": @(hasRegister),
                @"hasSend": @(hasSend),
                @"hasSeek": @(hasSeek),
            });
            return callbacksOK ? 0 : 2;
        }

        write_json_line(@{@"ok": @NO, @"error": [NSString stringWithFormat:@"Unknown command: %@", cmd]});
        return 64;
    }
}

// Perl DynaLoader XSUB entry point. Terminates via _exit() so Perl's XS stack is never mutated.
__attribute__((visibility("default")))
void xs_mr_adapter_run(void *my_perl, void *cv) {
    (void)my_perl;
    (void)cv;
    int code = run_command();
    cleanup_and_exit(code);
}
