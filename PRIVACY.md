# Privacy Notes

Zakho Prayer does not require an account, use analytics, or request your location for prayer times or weather. Prayer times are calculated using fixed Zakho coordinates (37.1445, 42.6856) through AlAdhan; weather is requested from Open-Meteo for fixed coordinates (37.14871, 42.68591). Those services receive the requested coordinates and the ordinary network metadata needed to answer the requests.

The live Qibla compass is optional. Only after you tap **Enable live compass** does the app ask iOS for While Using authorization to obtain a brief location fix for true-north calibration. This Qibla-only location is not stored or transmitted by the app. Prayer calculations and weather remain fixed to Zakho.

Current weather is a model-based estimate, not a direct station thermometer reading. The app stores its last successful weather snapshot on-device in the shared App Group so the app and its widget extension can display it offline; iOS may defer widget refreshes. Enable `group.com.waleedzaxoy.zakhoprayer` for both the app and extension profiles when signing. No signing certificate, provisioning profile, Apple account credential, or API secret is stored in the source repository.

Prayer reminder preferences are stored on-device in the app's local settings. When the user enables reminders, the app requests iOS notification authorization in that context and schedules local calendar notifications for Zakho prayer times. It uses no push-notification server and does not send reminder choices to AlAdhan or another service; the prayer-calendar request contains the same fixed Zakho coordinates, calculation method, and Asr school used by the prayer screen. iOS notification settings, Focus, Scheduled Summary, Silent mode and device volume can change delivery.

For provider details, see the [AlAdhan API](https://aladhan.com/prayer-times-api), [Open-Meteo Forecast API](https://open-meteo.com/en/docs), and [Weather source review](WEATHER-SOURCE-REVIEW.md).
