# Alarm+ engineering rules
- Native iOS 26 SwiftUI / AlarmKit, tiếng Việt trên UI, tên code tiếng Anh rõ nghĩa.
- Do not invent OS APIs. Consult Apple docs, compile against the SDK.
- Never replace Smart Skip with a timer/background refresh assumption. Explicitly disclose finite reserve.
- Separate domain, scheduler, storage, audio. Single writer, persisted transaction journal, OSLog, recover on error. Do not claim successful schedule before daemon accepts it.
- Keep sensitive data local. No credentials in commits, no unsigned IPA presented as installable.
- Run Swift domain tests, CI iPhone build and physical-device test plan before release.
- Do not copy proprietary interface pixel-for-pixel; maintain distinct Alarm+ visual design.
