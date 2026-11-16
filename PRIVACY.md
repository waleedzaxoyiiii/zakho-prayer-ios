# Privacy Notes

Zakho Prayer does not request device location, collect account information, or include analytics. It uses fixed public coordinates for Zakho (37.1445, 42.6856) to request prayer times from AlAdhan and current weather from Open-Meteo. Those services receive the coordinates and normal network request metadata needed to answer the API requests.

The app keeps its countdown and display state on the device for the current session. No signing certificate, provisioning profile, or Apple account credential belongs in the source repository.

For details about either data provider, see the [AlAdhan API](https://aladhan.com/prayer-times-api) and [Open-Meteo documentation](https://open-meteo.com/en/docs).
