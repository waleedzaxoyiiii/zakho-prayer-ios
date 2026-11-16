# Prayer Notification Platform Notes

## Authorization and current iOS settings

The app requests alert and sound authorization only after the user enables prayer reminders in Settings. It does not request permission at first launch. Before scheduling and whenever the user returns from iPhone Settings, it reads `UNNotificationSettings` again because the person can change authorization, alert, and sound settings at any time. A denied permission is surfaced with a link to the app's iOS Settings page. Provisional authorization is described as quiet delivery; it is not represented as audible permission.

Apple documentation: [Asking permission to use notifications](https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications).

## Calendar scheduling and sounds

Prayer reminders are local `UNCalendarNotificationTrigger` requests at explicit Zakho-local date/time components. Updating calculation method, offsets, or per-prayer choices rebuilds the app's own pending requests; failed calendar downloads leave the previous queue in place. A notification-center delegate opts into banner/list presentation while the app is open. Background delivery is handled by iOS.

The per-prayer sound choice uses either the default iPhone notification sound or no sound. The app does not use critical-alert sounds, claim to bypass Silent mode or Focus, or control system volume. System notification settings and Scheduled Summary may still change how an alert appears. Apple documents local time triggers and request cancellation in [Scheduling a notification locally from your app](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app), and default/custom sound rules in [UNNotificationSound](https://developer.apple.com/documentation/usernotifications/unnotificationsound). Custom alert files, if added in a future version, must be bundled/supported and shorter than 30 seconds; critical sounds require separate authorization.

An Apple Staff Engineer confirmed a limit of **64 simultaneous pending local notification requests per app** and that there is no way around it: [Apple Developer Forums thread 811171](https://developer.apple.com/forums/thread/811171). The implementation schedules a rolling maximum of 12 days × 5 prayers = 60 requests, reserves headroom, considers other pending requests in this app, and refreshes the rolling queue when settings are applied or the app returns to the foreground. Since iOS does not guarantee background app refresh, the user should open the app online at least every 12 days to extend the queue.

## AlAdhan monthly calendar validation

The notification scheduler fetches one AlAdhan monthly calendar per month touched by its 12-day rolling window, using the same fixed Zakho coordinates, method, school, and timezone as the prayer screen. The live endpoint shape tested for the current month is:

`https://api.aladhan.com/v1/calendar/{year}/{month}?latitude=37.1445&longitude=42.6856&method=3&school=0`

The independent check script is [`Scripts/verify_prayer_calendar_api.py`](Scripts/verify_prayer_calendar_api.py). It verifies today's returned date, `Asia/Baghdad`, method 3, and parseable Fajr/Dhuhr/Asr/Maghrib/Isha times. The fetched 16 November 2026 entry returned Fajr 05:19, Dhuhr 11:54, Asr 14:39, Maghrib 16:59, and Isha 18:24 local; this matches the daily service's values for that date. See the [official AlAdhan Prayer Times API](https://aladhan.com/prayer-times-api).

## Verification limits

GitHub Actions checks the live calendar and weather APIs, builds the iOS app, and inspects reminder controls in the iPhone 13 Pro Max simulator. This does not prove audible delivery on a physical iPhone; the user must allow notification permission and can still have delivery altered by iPhone settings, Focus, Silent mode, or volume.
