#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <stdatomic.h>

static NSString *const kLucidInstaSeedKey = @"lucid_insta_seed_version";
static const NSInteger kLucidInstaSeedVersion = 4; // Lucid Instagram 3.0
static NSString *const kLucidInstaLastTmpCleanKey = @"lucid_insta_last_tmp_clean_ts";
static NSString *const kLucidInstaAllowHDRKey = @"lucid_insta_allow_hdr";

// Minimum interval between temp-directory sweeps (6 hours) and minimum file age before removal (12 hours),
// ensuring active Story/Reel camera drafts and in-flight downloads are never touched.
static const NSTimeInterval kTmpCleanCooldown = 6.0 * 3600.0;
static const NSTimeInterval kTmpStaleFileAge = 12.0 * 3600.0;
static const NSUInteger kTmpMaxDepth = 4;

// sTmpCleanupInFlight is mutated exclusively on the main queue; sTmpCleanupCancelled bridges
// main-queue background expiration to the utility-queue sweep without __block _Atomic capture.
static BOOL sTmpCleanupInFlight = NO;
static atomic_bool sTmpCleanupCancelled = false;

// Adaptive runtime power state (lock-free atomic reads on UI / animation hot paths):
// sMaxDisplayHz: 0 = uncapped (120Hz ProMotion), 60 = Low Power / Serious thermal, 30 = Critical thermal.
static atomic_int sMaxDisplayHz = 0;
static atomic_bool sBlockHDR = true;

static NSDictionary<NSString *, id> *lucidInstaDefaultMap(void) {
    static NSDictionary<NSString *, id> *defaults = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        defaults = @{
            // === 1. TRUE OLED PURE BLACK & iOS 26 LIQUID GLASS APPEARANCE ===
            @"theme_mode": @"oled",                    // Pure #000000 OLED surfaces (0 mA on black pixels)
            @"theme_force": @YES,                      // Enforce OLED theme even when iOS is in Light Mode
            @"theme_force_dark": @YES,                 // Cross-version dark OLED enforcement
            @"theme_full_oled": @YES,                  // Extend pure black across secondary & settings surfaces
            @"theme_oled_chat": @YES,                  // Pure black DM thread background
            @"theme_keyboard": @"oled",                // Matching dark/OLED keyboard
            @"liquid_glass_force_off": @NO,            // Ensure Liquid Glass stays enabled
            @"liquid_glass_surfaces": @YES,            // Native iOS 26 Liquid Glass surfaces & floating nav
            @"liquid_glass_native_tabbar": @YES,       // Native iOS 26 system Liquid Glass tab bar
            @"liquid_glass_buttons": @YES,             // Liquid Glass action & navigation buttons
            @"liquid_glass_progressive_blur": @YES,    // iOS 26 progressive scroll-edge blur

            // === 2. BATTERY, OLED HDR CAP, NETWORK & BACKGROUND GUARD ===
            kLucidInstaAllowHDRKey: @NO,               // Cap 1600-2000 nit HDR/EDR boost on OLED displays
            @"disable_bg_refresh": @YES,               // Prevent background feed refresh wakeups
            @"disable_feed_autoplay": @YES,            // Prevent constant video decoding while scrolling feed
            @"disable_reels_tab_refresh": @YES,        // Stop background Reels tab refresh
            @"disable_home_refresh": @YES,             // Prevent accidental Home tap full network reload
            @"disable_auto_unmuting_reels": @YES,      // Keep reels muted on volume/ringer key presses
            @"cache_autoclear": @YES,                  // Built-in safe cache manager
            @"cache_auto_clear_mode": @"weekly",       // Balanced weekly cadence (avoids radio thrashing)
            @"cache_auto_check_size": @NO,             // Skip redundant directory scans when opening Settings
            @"cache_preserve_messages_db": @YES,       // Never wipe local DM database during cache clear
            @"api_safe_mode": @YES,                    // Request pacing & rate-limit protection
            @"api_background_budget": @"30",           // Lowest background API budget (30/hr) for battery
            @"api_cache_ttl": @"60",                   // Reuse API responses for 60s (fewer radio wakeups)
            @"api_cache_follow_requests": @YES,        // Cache follow requests list
            @"api_cache_profile_analyzer": @YES,       // Cache profile analyzer lookups
            @"api_cache_story_viewers": @YES,          // Cache story viewer lists
            @"profile_tracker_watch_enabled": @NO,     // Disable background profile-watchlist polling
            @"media_watch_enabled": @NO,               // Disable 6-hour background media-watchlist polling
            @"disable_haptics": @NO,                   // Keep crisp native iOS haptics
            @"bg_keepalive": @NO,                      // Strictly forbid silent audio background keepalive
            @"deleted_messages_keepalive": @NO,        // Strictly forbid background audio loop for DMs
            @"dm_keepalive": @NO,                      // Strictly forbid persistent DM socket keepalive
            @"adv_encoding_enabled": @NO,              // Direct CDN stream download (no FFmpeg CPU drain)
            @"ryg_fix_duplicate_notifications": @YES,  // Prevent duplicate foreground notification banners

            // === 3. SILENCE THIRD-PARTY UPDATER, CHANGELOG & DONATE POPUPS ===
            @"update_check_enabled": @NO,              // Stop GitHub API polling on launch
            @"whats_new_enabled": @NO,                 // Suppress external release-notes modal
            @"ryg_donate_prompt_silenced": @YES,       // Suppress third-party coffee/donation prompts

            // === 4. AD BLOCKING, META AI, AI SLOP, LIVE & SUGGESTED BLOAT REMOVAL ===
            @"hide_ads": @YES,
            @"hide_ads_feed": @YES,
            @"hide_ads_stories": @YES,
            @"hide_ads_reels": @YES,
            @"hide_ads_explore": @YES,
            @"hide_ads_shopping": @YES,
            @"hide_ads_comments": @YES,                // Hide sponsored posts inserted between comments
            @"hide_meta_ai": @YES,
            @"hide_meta_ai_feed": @YES,
            @"hide_meta_ai_creation": @YES,
            @"hide_meta_ai_messages": @YES,
            @"hide_meta_ai_comments": @YES,
            @"hide_meta_ai_post_menu": @YES,
            @"hide_meta_ai_search": @YES,
            @"hide_ai_content": @YES,                  // RyukGram v1.6: hide AI-labeled slop across surfaces
            @"hide_ai_content_feed": @YES,
            @"hide_ai_content_reels": @YES,
            @"hide_ai_content_stories": @YES,
            @"hide_ai_content_explore": @YES,
            @"hide_comment_emoji_bar": @YES,           // Clean comment composer without emoji bar clutter
            @"hide_plus_upsells": @YES,                // Hide Meta Verified / Plus upsell banners
            @"hide_made_with_edits": @YES,             // Hide "Made with Edits" promotional badge
            @"hide_testflight_nag": @YES,              // Hide beta/update nags
            @"suppress_surveys": @YES,                 // Block Instagram in-app surveys & feedback prompts
            @"hide_live_feed": @YES,                   // Hide live bubbles from stories tray
            @"hide_live_reels": @YES,                  // Skip heavy live streams in Reels feed
            @"no_facebook_cards": @YES,                // Hide Facebook cross-promotion cards
            @"no_suggested_threads": @YES,
            @"hide_profile_threads_button": @YES,
            @"hide_friends_map": @YES,
            @"hide_stories_midcards": @YES,
            @"hide_suggested_stories": @YES,
            @"no_suggested_post": @YES,                // Hide algorithmic suggested posts in Home feed
            @"no_suggested_account": @YES,             // Hide "Suggested for you" accounts in feed
            @"no_suggested_reels": @YES,               // Hide suggested Reels carousels in feed
            @"no_suggested_users": @YES,               // Hide "Suggested for you" user carousels
            @"no_profile_suggested_users": @YES,       // Hide suggested accounts on profile pages
            @"no_suggested_chats": @YES,               // Hide suggested channels/chats in DMs
            @"hide_trending_searches": @YES,           // Hide trending search clutter under Explore bar
            @"no_search_suggestions": @YES,            // Hide suggested accounts/queries in Search
            @"no_dm_search_suggestions": @YES,         // Hide suggested channels/accounts in DM search

            // === 5. PRIVACY, GHOST MODE, DISAPPEARING & DELETED MESSAGES ===
            @"no_seen_receipt": @YES,                  // Do not send Story/DM read receipts automatically
            @"keep_seen_visual_local": @YES,           // Mark viewed stories grey locally without sending seen
            @"show_dm_seen_button": @YES,              // Manual button to mark DM as seen
            @"show_story_seen_button": @YES,           // Manual button to mark Story as seen
            @"disable_typing_status": @YES,            // Hide "typing..." indicator in DMs
            @"disable_view_once_limitations": @YES,    // Unlimited replay of view-once media
            @"keep_deleted_message": @YES,             // Preserve unsent messages locally on device
            @"keep_disappearing_messages": @YES,       // RyukGram v1.6: preserve disappearing DM media/text
            @"deleted_messages_log_disappearing": @YES,// Log disappeared messages alongside deleted ones
            @"remove_screenshot_alert": @YES,          // Suppress "took a screenshot" alerts in DMs/Stories
            @"hide_ui_on_capture": @YES,               // Redact Lucid Insta buttons in screenshots/recordings
            @"instants_allow_screenshot": @YES,        // Bypass screenshot block on Instants
            @"strip_tracking_params": @YES,            // Strip ?igsh=... tracking params from shared URLs
            @"strip_tracking_mode": @"known",          // Remove known trackers without breaking functional params
            @"strip_browser_tracking": @YES,           // Strip l.instagram.com & UTM/fbclid in in-app browser
            @"adv_strip_metadata": @YES,               // Strip EXIF/device metadata from saved media

            // === 6. ACCIDENTAL TAP PROTECTION & PLAYBACK UX ===
            @"story_like_confirm": @YES,               // Confirm before liking a Story
            @"note_like_confirm": @YES,                // Confirm before liking a Note
            @"voice_call_confirm": @YES,               // Confirm before placing a voice call
            @"video_call_confirm": @YES,               // Confirm before placing a video call
            @"voice_message_confirm": @YES,            // Confirm before sending a voice message
            @"repost_confirm": @YES,                   // Confirm before accidental repost
            @"confirm_send_to_group": @YES,            // Confirm before sharing to group chats
            @"disable_disappearing_mode_swipe": @YES,  // Prevent accidental Vanish Mode swipe-up in DMs
            @"reels_show_scrubber": @YES,              // Always show progress scrubber on Reels
            @"reels_playback_speed": @YES,             // Enable playback speed control on Reels
            @"reels_playback_speed_memory": @"session",// Remember chosen Reels speed within session
            @"reels_playback_pip": @YES,               // Native Picture-in-Picture on Reels
            @"story_playback_seek": @YES,              // Enable scrubbing on Stories
            @"story_playback_speed": @YES,             // Enable playback speed control on Stories
            @"story_playback_speed_memory": @"session",// Remember chosen Story speed within session
            @"story_audio_toggle": @YES,               // Dedicated speaker mute/unmute button on Stories
            @"stories_show_poll_votes_count": @YES,    // Show poll vote counts on Stories
            @"reels_show_poll_votes_count": @YES,      // Show poll vote counts on Reels
            @"media_zoom_start_muted": @YES,           // Keep zoomed media muted unless unmuted

            // === 7. HIGH-QUALITY DIRECT CDN DOWNLOADS (NO FFMPEG CPU RE-ENCODE) ===
            @"download_photos": @YES,
            @"download_gallery": @YES,
            @"download_share": @YES,
            @"download_audio_message": @YES,
            @"download_gif_comment": @YES,
            @"download_highlight_cover": @YES,
            @"enhance_download_quality": @NO,          // Requires stripped FFmpegKit; keep direct CDN HD
            @"default_photo_quality": @"original",     // Full original resolution photos (0 CPU overhead)
            @"default_video_quality": @"high",         // Highest native MP4 CDN stream (0 CPU overhead)
            @"compact_save_sheet": @YES
        };
    });
    return defaults;
}

static BOOL bundleHasFFmpegKit(void) {
    NSString *bundlePath = [[NSBundle mainBundle] bundlePath];
    if (bundlePath.length == 0) return NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *fw1 = [bundlePath stringByAppendingPathComponent:@"Frameworks/ffmpegkit.framework"];
    NSString *fw2 = [bundlePath stringByAppendingPathComponent:@"RyukGram.bundle/ffmpegkit.framework"];
    return [fm fileExistsAtPath:fw1] || [fm fileExistsAtPath:fw2];
}

static void applyLucidInstaDefaults(void) {
    NSUserDefaults *store = [NSUserDefaults standardUserDefaults];
    NSDictionary<NSString *, id> *defaults = lucidInstaDefaultMap();

    // Read ONLY the app's persistent domain (ignoring NSRegistrationDomain) so neither our own
    // registerDefaults: nor RyukGram's earlier registerDefaults: can mask unseeded keys, while
    // strictly preserving any setting the user explicitly customized in Settings.
    NSInteger currentSeed = [store integerForKey:kLucidInstaSeedKey];
    if (currentSeed < kLucidInstaSeedVersion) {
        NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier];
        NSDictionary<NSString *, id> *persisted = bundleID.length > 0
            ? [store persistentDomainForName:bundleID]
            : nil;

        for (NSString *key in defaults) {
            BOOL alreadyPersisted = NO;
            if (persisted != nil) {
                alreadyPersisted = (persisted[key] != nil);
            } else {
                CFPropertyListRef existing = CFPreferencesCopyAppValue(
                    (__bridge CFStringRef)key,
                    kCFPreferencesCurrentApplication
                );
                if (existing != NULL) {
                    alreadyPersisted = YES;
                    CFRelease(existing);
                }
            }
            if (!alreadyPersisted) {
                [store setObject:defaults[key] forKey:key];
            }
        }

        // Clean v2.0 -> v3.0 migration: v2.0 seeded enhance_download_quality=@YES even though
        // ffmpegkit.framework was stripped, breaking DASH downloads. Disable it when FFmpegKit is absent.
        if (currentSeed == 3 && !bundleHasFFmpegKit()) {
            [store setBool:NO forKey:@"enhance_download_quality"];
        }
        [store setInteger:kLucidInstaSeedVersion forKey:kLucidInstaSeedKey];
    }

    // Also register in NSRegistrationDomain as baseline fallback for any reset keys.
    [store registerDefaults:defaults];

    BOOL allowHDR = [store boolForKey:kLucidInstaAllowHDRKey];
    atomic_store_explicit(&sBlockHDR, !allowHDR, memory_order_relaxed);
}

// ============================================================================
// PURE objc/runtime.h BATTERY & OLED RUNTIME GUARD (<0.1ms ctor, 0 Substrate)
// ============================================================================

// 1. OLED HDR/EDR Cap: prevents Instagram Reels/Photos from driving OLED panels to 1600-2000 nits.
static void (*orig_CALayer_setWantsEDR)(id, SEL, BOOL) = NULL;
static void lucid_CALayer_setWantsEDR(id self, SEL _cmd, BOOL wantsEDR) {
    if (wantsEDR && atomic_load_explicit(&sBlockHDR, memory_order_relaxed)) {
        wantsEDR = NO;
    }
    if (orig_CALayer_setWantsEDR) {
        orig_CALayer_setWantsEDR(self, _cmd, wantsEDR);
    }
}

static void (*orig_CAMetalLayer_setEDRMetadata)(id, SEL, id) = NULL;
static void lucid_CAMetalLayer_setEDRMetadata(id self, SEL _cmd, id metadata) {
    if (metadata != nil && atomic_load_explicit(&sBlockHDR, memory_order_relaxed)) {
        metadata = nil;
    }
    if (orig_CAMetalLayer_setEDRMetadata) {
        orig_CAMetalLayer_setEDRMetadata(self, _cmd, metadata);
    }
}

static void (*orig_UIImageView_setPreferredDynamicRange)(id, SEL, NSInteger) = NULL;
static void lucid_UIImageView_setPreferredDynamicRange(id self, SEL _cmd, NSInteger range) {
    // UIImageDynamicRangeStandard == 0 (iOS 17+)
    if (range != 0 && atomic_load_explicit(&sBlockHDR, memory_order_relaxed)) {
        range = 0;
    }
    if (orig_UIImageView_setPreferredDynamicRange) {
        orig_UIImageView_setPreferredDynamicRange(self, _cmd, range);
    }
}

// 2. Adaptive ProMotion 120Hz Governor: 120Hz unrestricted normally; 60Hz in LPM/Serious; 30Hz in Critical.
static void (*orig_CADisplayLink_setPreferredFrameRateRange)(id, SEL, CAFrameRateRange) = NULL;
static void lucid_CADisplayLink_setPreferredFrameRateRange(id self, SEL _cmd, CAFrameRateRange range) {
    int cap = atomic_load_explicit(&sMaxDisplayHz, memory_order_relaxed);
    if (cap > 0) {
        float fcap = (float)cap;
        if (range.maximum > fcap || range.maximum == 0.0f) range.maximum = fcap;
        if (range.preferred > fcap) range.preferred = fcap;
        if (range.minimum > fcap) range.minimum = fcap;
    }
    if (orig_CADisplayLink_setPreferredFrameRateRange) {
        orig_CADisplayLink_setPreferredFrameRateRange(self, _cmd, range);
    }
}

// 3. Background Task Blocker: drops Meta Papaya on-device ML training & background refresh tasks.
@protocol LucidBGTaskRequestPrivate <NSObject>
@optional
@property (readonly, copy) NSString *identifier;
@end

static BOOL (*orig_BGTaskScheduler_submit)(id, SEL, id, NSError **) = NULL;
static BOOL lucid_BGTaskScheduler_submit(id self, SEL _cmd, id request, NSError **error) {
    if (request != nil && [request respondsToSelector:@selector(identifier)]) {
        NSString *ident = [(id<LucidBGTaskRequestPrivate>)request identifier];
        if ([ident isKindOfClass:[NSString class]]) {
            if ([ident hasPrefix:@"com.facebook.papaya."] ||
                [ident hasPrefix:@"com.instagram.apprefresh"] ||
                [ident hasPrefix:@"com.instagram.appprocessing"] ||
                [ident isEqualToString:@"com.burbn.instagram.continued.processing"]) {
                if (error) *error = nil;
                return YES;
            }
        }
    }
    return orig_BGTaskScheduler_submit ? orig_BGTaskScheduler_submit(self, _cmd, request, error) : YES;
}

static void swizzleMethodIfPresent(Class cls, SEL sel, IMP replacement, IMP *outOrig) {
    if (!cls || !sel || !replacement || !outOrig) return;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    *outOrig = method_setImplementation(m, replacement);
}

static void installLucidRuntimeGuards(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        swizzleMethodIfPresent(
            [CALayer class],
            NSSelectorFromString(@"setWantsExtendedDynamicRangeContent:"),
            (IMP)lucid_CALayer_setWantsEDR,
            (IMP *)&orig_CALayer_setWantsEDR
        );
        swizzleMethodIfPresent(
            [CAMetalLayer class],
            NSSelectorFromString(@"setEDRMetadata:"),
            (IMP)lucid_CAMetalLayer_setEDRMetadata,
            (IMP *)&orig_CAMetalLayer_setEDRMetadata
        );
        if (@available(iOS 17.0, *)) {
            swizzleMethodIfPresent(
                [UIImageView class],
                NSSelectorFromString(@"setPreferredImageDynamicRange:"),
                (IMP)lucid_UIImageView_setPreferredDynamicRange,
                (IMP *)&orig_UIImageView_setPreferredDynamicRange
            );
        }
        if (@available(iOS 15.0, *)) {
            swizzleMethodIfPresent(
                [CADisplayLink class],
                @selector(setPreferredFrameRateRange:),
                (IMP)lucid_CADisplayLink_setPreferredFrameRateRange,
                (IMP *)&orig_CADisplayLink_setPreferredFrameRateRange
            );
        }
        Class bgScheduler = NSClassFromString(@"BGTaskScheduler");
        if (bgScheduler) {
            swizzleMethodIfPresent(
                bgScheduler,
                NSSelectorFromString(@"submitTaskRequest:error:"),
                (IMP)lucid_BGTaskScheduler_submit,
                (IMP *)&orig_BGTaskScheduler_submit
            );
        }
    });
}

// ============================================================================
// ADAPTIVE POWER, MEMORY-ONLY CACHE PURGE & SAFE RECURSIVE TEMP CLEANUP
// ============================================================================

static void purgeURLCacheMemoryOnly(NSURLCache *urlCache, NSUInteger restoreMemCapacity) {
    if (!urlCache) return;
    // Drop ONLY the in-memory response cache without wiping Cache.db on disk
    // (removeAllCachedResponses destroys disk cache synchronously on main thread and causes cellular re-fetches).
    urlCache.memoryCapacity = 0;
    urlCache.memoryCapacity = restoreMemCapacity;
}

static void applyPowerAndCacheBudget(void) {
    NSProcessInfo *proc = [NSProcessInfo processInfo];
    NSProcessInfoThermalState thermal = proc.thermalState;
    BOOL lpm = proc.lowPowerModeEnabled;
    BOOL constrain = lpm || thermal >= NSProcessInfoThermalStateSerious;

    int capHz = 0;
    if (thermal >= NSProcessInfoThermalStateCritical) {
        capHz = 30;
    } else if (constrain) {
        capHz = 60;
    }
    atomic_store_explicit(&sMaxDisplayHz, capHz, memory_order_relaxed);

    BOOL allowHDR = [[NSUserDefaults standardUserDefaults] boolForKey:kLucidInstaAllowHDRKey];
    atomic_store_explicit(&sBlockHDR, (!allowHDR || constrain), memory_order_relaxed);

    NSURLCache *urlCache = [NSURLCache sharedURLCache];
    if (!urlCache) return;

    NSUInteger targetMem = constrain ? (4 * 1024 * 1024) : (16 * 1024 * 1024);
    NSUInteger targetDisk = constrain ? (48 * 1024 * 1024) : (128 * 1024 * 1024);
    if (urlCache.memoryCapacity != targetMem) {
        urlCache.memoryCapacity = targetMem;
    }
    // Restore diskCapacity cleanly when exiting Low Power Mode / cooling down (no one-way ratchet).
    if (urlCache.diskCapacity != targetDisk) {
        urlCache.diskCapacity = targetDisk;
    }

    if (thermal >= NSProcessInfoThermalStateCritical) {
        purgeURLCacheMemoryOnly(urlCache, targetMem);
    }
}

static void performSafeTempCleanupIfNeeded(void) {
    // Must be called on the main queue (called from main-queue notification observer).
    if (sTmpCleanupInFlight) {
        return;
    }

    NSUserDefaults *store = [NSUserDefaults standardUserDefaults];
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    NSTimeInterval last = [store doubleForKey:kLucidInstaLastTmpCleanKey];
    if (last > 0 && (now - last) < kTmpCleanCooldown) {
        return;
    }
    sTmpCleanupInFlight = YES;
    atomic_store_explicit(&sTmpCleanupCancelled, false, memory_order_release);

    UIApplication *app = [UIApplication sharedApplication];
    __block UIBackgroundTaskIdentifier bgTask = UIBackgroundTaskInvalid;

    // Both the expiration handler and completion handoff execute on the main queue,
    // guaranteeing race-free single-shot endBackgroundTask:, cooldown stamping, and sTmpCleanupInFlight reset.
    void (^endTaskOnMain)(BOOL) = ^(BOOL markCancelled) {
        if (markCancelled) {
            atomic_store_explicit(&sTmpCleanupCancelled, true, memory_order_release);
        }
        if (bgTask != UIBackgroundTaskInvalid && app != nil) {
            UIBackgroundTaskIdentifier taskToEnd = bgTask;
            bgTask = UIBackgroundTaskInvalid;
            [app endBackgroundTask:taskToEnd];
        }
        if (!markCancelled) {
            if (!atomic_load_explicit(&sTmpCleanupCancelled, memory_order_acquire)) {
                [[NSUserDefaults standardUserDefaults] setDouble:[[NSDate date] timeIntervalSince1970]
                                                          forKey:kLucidInstaLastTmpCleanKey];
            }
            sTmpCleanupInFlight = NO;
        }
    };

    if (app != nil) {
        bgTask = [app beginBackgroundTaskWithName:@"LucidInstaSafeTmpClean" expirationHandler:^{
            endTaskOnMain(YES);
        }];
    }

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        @autoreleasepool {
            // Dedicated NSFileManager instance per Apple concurrency guidance.
            NSFileManager *fm = [[NSFileManager alloc] init];
            NSString *tmpDir = NSTemporaryDirectory();
            if (tmpDir.length > 0 && !atomic_load_explicit(&sTmpCleanupCancelled, memory_order_acquire)) {
                NSURL *tmpURL = [[NSURL fileURLWithPath:tmpDir isDirectory:YES] URLByStandardizingPath];
                NSUInteger baseDepth = tmpURL.pathComponents.count;
                NSArray<NSURLResourceKey> *keys = @[
                    NSURLIsRegularFileKey,
                    NSURLIsDirectoryKey,
                    NSURLContentModificationDateKey
                ];
                NSDirectoryEnumerator<NSURL *> *enumerator = [fm enumeratorAtURL:tmpURL
                                                      includingPropertiesForKeys:keys
                                                                         options:NSDirectoryEnumerationSkipsHiddenFiles
                                                                    errorHandler:^BOOL(NSURL *u, NSError *e) {
                    return YES;
                }];
                NSDate *cutoff = [NSDate dateWithTimeIntervalSinceNow:-kTmpStaleFileAge];
                NSSet<NSString *> *exts = [NSSet setWithObjects:@"mp4", @"mov", @"m4a", @"tmp", @"dat", @"part", @"m4s", nil];
                NSMutableArray<NSURL *> *candidateDirs = [NSMutableArray array];

                for (NSURL *fileURL in enumerator) {
                    if (atomic_load_explicit(&sTmpCleanupCancelled, memory_order_acquire)) {
                        break;
                    }

                    NSString *name = fileURL.lastPathComponent.lowercaseString;
                    BOOL isProtected = [name containsString:@"draft"] ||
                                       [name containsString:@"ryuk"] ||
                                       [name containsString:@"lucid"];

                    NSNumber *isDir = nil;
                    [fileURL getResourceValue:&isDir forKey:NSURLIsDirectoryKey error:nil];
                    if (isDir.boolValue) {
                        NSUInteger relDepth = fileURL.pathComponents.count > baseDepth
                            ? (fileURL.pathComponents.count - baseDepth)
                            : 0;
                        if (isProtected || relDepth >= kTmpMaxDepth) {
                            [enumerator skipDescendants];
                        } else {
                            [candidateDirs addObject:fileURL];
                        }
                        continue;
                    }

                    if (isProtected) {
                        continue;
                    }

                    NSString *ext = fileURL.pathExtension.lowercaseString;
                    if (![exts containsObject:ext]) {
                        continue;
                    }

                    NSNumber *isFile = nil;
                    [fileURL getResourceValue:&isFile forKey:NSURLIsRegularFileKey error:nil];
                    if (!isFile.boolValue) {
                        continue;
                    }

                    NSDate *modDate = nil;
                    [fileURL getResourceValue:&modDate forKey:NSURLContentModificationDateKey error:nil];
                    if (modDate && [modDate compare:cutoff] == NSOrderedAscending) {
                        [fm removeItemAtURL:fileURL error:nil];
                    }
                }

                // Prune now-empty stale subdirectories deepest-first.
                for (NSURL *dirURL in [candidateDirs reverseObjectEnumerator]) {
                    if (atomic_load_explicit(&sTmpCleanupCancelled, memory_order_acquire)) {
                        break;
                    }
                    NSArray *children = [fm contentsOfDirectoryAtURL:dirURL
                                          includingPropertiesForKeys:nil
                                                             options:0
                                                               error:nil];
                    if (children != nil && children.count == 0) {
                        NSDate *modDate = nil;
                        [dirURL getResourceValue:&modDate forKey:NSURLContentModificationDateKey error:nil];
                        if (modDate && [modDate compare:cutoff] == NSOrderedAscending) {
                            [fm removeItemAtURL:dirURL error:nil];
                        }
                    }
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            endTaskOnMain(NO);
        });
    });
}

%ctor {
    @autoreleasepool {
        applyLucidInstaDefaults();
        installLucidRuntimeGuards();

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];

        [nc addObserverForName:UIApplicationDidFinishLaunchingNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(__unused NSNotification *note) {
            applyLucidInstaDefaults();
            applyPowerAndCacheBudget();
        }];

        [nc addObserverForName:UIApplicationDidEnterBackgroundNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(__unused NSNotification *note) {
            performSafeTempCleanupIfNeeded();
        }];

        [nc addObserverForName:UIApplicationDidReceiveMemoryWarningNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(__unused NSNotification *note) {
            NSURLCache *cache = [NSURLCache sharedURLCache];
            NSUInteger cap = cache ? cache.memoryCapacity : (8 * 1024 * 1024);
            purgeURLCacheMemoryOnly(cache, cap);
        }];

        [nc addObserverForName:NSProcessInfoPowerStateDidChangeNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(__unused NSNotification *note) {
            applyPowerAndCacheBudget();
        }];

        [nc addObserverForName:NSProcessInfoThermalStateDidChangeNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(__unused NSNotification *note) {
            applyPowerAndCacheBudget();
        }];
    }
}
