# Notification sound sources

All bundled WAV notification assets are mono, signed 16-bit PCM at 22.05 kHz. Apple requires custom iOS notification sounds to be shorter than 30 seconds; longer sounds fall back to the system default. See [Apple's notification-sound documentation](https://developer.apple.com/documentation/usernotifications/unnotificationsound).

The full Adhan recording is bundled as `AdhanFull.m4a` for playback from the app's notification settings. It is an AAC format conversion of “The Adhan - Muslim Call to Prayer - Aaqib Azeez” by Atcovi, an original-work recording published on Wikimedia Commons under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/deed.en). The source page lists a duration of 1 minute 27 seconds: [source recording and license details](https://commons.wikimedia.org/wiki/File:The_Adhan_-_Muslim_Call_to_Prayer_-_Aaqib_Azeez.mp3).

`Adhan30Sec.wav` is a 29-second edited excerpt beginning at 16.7 seconds in that recording. `AdhanShort.wav` is an 11-second edited excerpt beginning at 26.1 seconds. Both edits remain under CC BY-SA 4.0 and are identified as modified excerpts of the source. The 29-second excerpt is the long iOS notification option; the 11-second excerpt is the short option. The full recording is not assigned to a notification because iOS falls back to its default sound for files longer than 30 seconds. No generated voice was used; both notification clips are edits of the cited recording.

`SoftChime.wav` is a six-second excerpt of “Soothing jingling little bells ambience.ogg,” recorded by stephan and released into the public domain: [source](https://commons.wikimedia.org/wiki/File:Soothing_jingling_little_bells_ambience.ogg).

`GentleBell.wav` is a 5.25-second excerpt of “Bristol Chimes.ogg,” a recording by BristolStories on Freesound, licensed CC BY 3.0: [source and license details](https://commons.wikimedia.org/wiki/File:Bristol_Chimes.ogg). Attribution: “Bristol Chimes” by BristolStories (Freesound), licensed under [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/).

`DoubleTone.wav` is a 3.7-second electric doorbell recording by Amada44, released under CC0 1.0: [source](https://commons.wikimedia.org/wiki/File:Sound_Effect_-_Door_Bell.ogg).

`RisingChime.wav` is a 9.81-second sleigh-bells performance recording by The Midnite Wolf, released under CC0 1.0: [source](https://commons.wikimedia.org/wiki/File:Sleigh_bells.wav).

`DawnChime.wav` is a 4.60-second old school-bell recording by ezwa, released into the public domain: [source](https://commons.wikimedia.org/wiki/File:Old_school_bell_4.ogg).
