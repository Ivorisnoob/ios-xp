# AltAmino iOS eXPerience tweak

iOS tweak that redirects to AltAmino servers, contains QOL improvements and fixes.

Reqs iOS 13.0 or higher (iOS 14.0 or higher recommended).

Written on ObjC so it's thin and works everywhere.

## Voice chats (LiveKit)

AltAmino's Android app runs voice chats on LiveKit (`wss://rtc.kioraa.xyz`) instead of Agora: it sends
`X-Kioraa-RTC: livekit/1` on the websocket and the server answers with LiveKit tokens. iOS used to get Agora
tokens for a room no Android user is in, so voice chats showed spinners and nobody could hear anybody.

`src/features/LiveKitVoice.x` asks for LiveKit tokens and runs the call through a small LiveKit bridge,
feeding the app's existing Agora delegate (joins, leaves, mutes, speaking indicators). It needs three
frameworks next to `aa-xp.dylib` in `Payload/<App>.app/Frameworks/`:

```sh
./scripts/build-livekit.sh   # Xcode 16.3+ (LiveKit 2.19.0 pinned for Swift tools 6.1), builds into packages/livekit/
# AALiveKit.framework, LiveKitWebRTC.framework, RustLiveKitFFI.framework (~25 MB)
```

Without them the tweak leaves voice chats on Agora.
