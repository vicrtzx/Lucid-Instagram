#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <stdatomic.h>

static NSString *const kLucidInstaSeedKey = @"lucid_insta_seed_version";
static const NSInteger kLucidInstaSeedVersion = 3; // Lucid Instagram 2.0
static NSString *const kLucidInstaLastTmpCleanKey = @"lucid_insta_last_tmp_clean_ts";

// Minimum interval between temp-directory sweeps (6 hours) and minimum file age before removal (12 hours),
// ensuring active Story/Reel camera drafts and in-flight downloads are never touched.
static const NSTimeInterval kTmpCleanCooldown = 6.0 * 3600.0;
static const NSTimeInterval kTmpStaleFileAge = 12.0 * 3600.0;

// sTmpCleanupInFlight is mutated exclusively on the main queue; sTmpCleanupCancelled bridges
// main-queue background expiration to the utility-queue sweep without __block _Atomic capture.
static BOOL sTmpCleanupInFlight = NO;
static atomic_bool sTmpCleanupCancelled = false;

static NSDictionary<NSString *, id> *lucidInstaDefaultMap(void) {
    static NSDictionary<NSString *, id> *defaults = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        defaults = @{
            // === 1. TRUE OLED PURE BLACK & iOS 26 LIQUID GLASS APPEARANCE ===
            @"theme_mode": @"oled",                    // Pure #000000 OLED surfaces (0 mA on black pixels)
            @"theme_force": @YES,                      // Enforce OLED theme even when iOS is in Light Mode
            @"theme_full_oled": @YES,                  // Extend pure black across secondary surfaces
            @"theme_oled_chat": @YES,                  // Pure black DM thread background
            @"theme_keyboard": @"oled",                // Matching dark/OLED keyboard
            @"liquid_glass_force_off": @NO,            // Ensure Liquid Glass stays enabled
            @"liquid_glass_surfaces": @YES,            // Native iOS 26 Liquid Glass surfaces & floating nav
            @"liquid_glass_native_tabbar": @YES,       // Native iOS 26 system Liquid Glass tab bar
            @"liquid_glass_buttons": @YES,             // Liquid Glass action & navigation buttons
            @"liquid_glass_progressive_blur": @YES,    // iOS 26 progressive scroll-edge blur

            // === 2. BATTERY, NETWORK & BACKGROUND GUARD ===
            @"disable_bg_refresh": @YES,               // Prevent background feed refresh wakeups
            @"disable_feed_autoplay": @YES,            // Prevent constant video decoding while scrolling feed
            @"disable_reels_tab_refresh": @YES,        // Stop background Reels tab refresh
            @"disable_auto_unmuting_reels": @YES,      // Keep reels muted on volume/ringer key presses
            @"cache_autoclear": @YES,                  // Built-in safe cache manager
            @"cache_auto_clear_mode": @"weekly",       // Balanced weekly cadence (avoids radio thrashing)
            @"cache_auto_check_size": @NO,             // Skip redundant directory scans when opening Settings
            @"cache_preserve_messages_db": @YES,       // Never wipe local DM database during cache clear
            @"api_safe_mode": @YES,                    // Request pacing & rate-limit protection
            @"api_throttle": @YES,                     // Batch/pace background GraphQL/API calls
            @"api_background_budget": @"30",           // Lowest background API budget (30/hr) for battery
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

            // === 4. AD BLOCKING, META AI, LIVE & SUGGESTED BLOAT REMOVAL ===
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

            // === 5. PRIVACY, GHOST MODE & DELETED MESSAGES ===
            @"no_seen_receipt": @YES,                  // Do not send Story/DM read receipts automatically
            @"keep_seen_visual_local": @YES,           // Mark viewed stories grey locally without sending seen
            @"show_dm_seen_button": @YES,              // Manual button to mark DM as seen
            @"show_story_seen_button": @YES,           // Manual button to mark Story as seen
            @"disable_typing_status": @YES,            // Hide "typing..." indicator in DMs
            @"disable_view_once_limitations": @YES,    // Unlimited replay of view-once media
            @"keep_deleted_message": @YES,             // Preserve unsent messages locally on device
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
            @"story_playback_seek": @YES,              // Enable scrubbing on Stories
            @"story_playback_speed": @YES,             // Enable playback speed control on Stories
            @"story_playback_speed_memory": @"session",// Remember chosen Story speed within session
            @"story_audio_toggle": @YES,               // Dedicated speaker mute/unmute button on Stories
            @"media_zoom_start_muted": @YES,           // Keep zoomed media muted unless unmuted

            // === 7. HIGH-QUALITY MEDIA DOWNLOADS ===
            @"download_photos": @YES,
            @"download_gallery": @YES,
            @"download_share": @YES,
            @"download_audio_message": @YES,
            @"download_gif_comment": @YES,
            @"download_highlight_cover": @YES,
            @"enhance_download_quality": @YES,
            @"compact_save_sheet": @YES
        };
    });
    return defaults;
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
        [store setInteger:kLucidInstaSeedVersion forKey:kLucidInstaSeedKey];
    }

    // Also register in NSRegistrationDomain as baseline fallback for any reset keys.
    [store registerDefaults:defaults];
}

static void applyPowerAndCacheBudget(void) {
    NSProcessInfo *proc = [NSProcessInfo processInfo];
    NSProcessInfoThermalState thermal = proc.thermalState;
    BOOL constrain = proc.lowPowerModeEnabled || thermal >= NSProcessInfoThermalStateSerious;

    NSURLCache *urlCache = [NSURLCache sharedURLCache];
    if (!urlCache) return;

    // Tighten RAM/disk ceilings under Low Power Mode or thermal pressure without wiping the entire
    // disk cache (wiping cached avatars/assets on LPM toggle triggers expensive cellular re-fetches).
    NSUInteger targetMem = constrain ? (4 * 1024 * 1024) : (16 * 1024 * 1024);
    NSUInteger targetDisk = constrain ? (48 * 1024 * 1024) : (128 * 1024 * 1024);
    if (urlCache.memoryCapacity != targetMem) {
        urlCache.memoryCapacity = targetMem;
    }
    if (urlCache.diskCapacity > targetDisk) {
        urlCache.diskCapacity = targetDisk;
    }

    // Only purge cached responses under critical thermal emergency (normal memory pressure is handled
    // by UIApplicationDidReceiveMemoryWarningNotification).
    if (thermal >= NSProcessInfoThermalStateCritical) {
        [urlCache removeAllCachedResponses];
    }
}

static void performSafeTempCleanupIfNeeded(BOOL enteringBackground) {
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
    [store setDouble:now forKey:kLucidInstaLastTmpCleanKey];
    sTmpCleanupInFlight = YES;
    atomic_store_explicit(&sTmpCleanupCancelled, false, memory_order_release);

    UIApplication *app = [UIApplication sharedApplication];
    __block UIBackgroundTaskIdentifier bgTask = UIBackgroundTaskInvalid;

    // Both the expiration handler and completion handoff execute on the main queue,
    // guaranteeing race-free single-shot endBackgroundTask: and sTmpCleanupInFlight reset.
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
            sTmpCleanupInFlight = NO;
        }
    };

    if (enteringBackground && app != nil) {
        bgTask = [app beginBackgroundTaskWithName:@"LucidInstaSafeTmpClean" expirationHandler:^{
            endTaskOnMain(YES);
        }];
    }

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        @autoreleasepool {
            NSFileManager *fm = [NSFileManager defaultManager];
            NSString *tmpDir = NSTemporaryDirectory();
            if (tmpDir.length > 0 && !atomic_load_explicit(&sTmpCleanupCancelled, memory_order_acquire)) {
                NSURL *tmpURL = [NSURL fileURLWithPath:tmpDir isDirectory:YES];
                NSArray<NSURLResourceKey> *keys = @[NSURLIsRegularFileKey, NSURLContentModificationDateKey];
                NSArray<NSURL *> *urls = [fm contentsOfDirectoryAtURL:tmpURL
                                           includingPropertiesForKeys:keys
                                                              options:NSDirectoryEnumerationSkipsHiddenFiles
                                                                error:nil];
                NSDate *cutoff = [NSDate dateWithTimeIntervalSinceNow:-kTmpStaleFileAge];
                NSSet<NSString *> *exts = [NSSet setWithObjects:@"mp4", @"mov", @"m4a", @"tmp", @"dat", @"part", nil];

                for (NSURL *fileURL in urls) {
                    if (atomic_load_explicit(&sTmpCleanupCancelled, memory_order_acquire)) {
                        break;
                    }

                    NSString *name = fileURL.lastPathComponent.lowercaseString;
                    if ([name containsString:@"draft"] || [name containsString:@"ryuk"] || [name containsString:@"lucid"]) {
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
            performSafeTempCleanupIfNeeded(YES);
        }];

        [nc addObserverForName:UIApplicationDidReceiveMemoryWarningNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(__unused NSNotification *note) {
            [[NSURLCache sharedURLCache] removeAllCachedResponses];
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
