# AltAmino iOS eXPerience tweak

iOS tweak that redirects to AltAmino servers, contains QOL improvements and fixes.

Reqs iOS 13.0 or higher (iOS 14.0 or higher recommended).

Written on ObjC so it's thin and works everywhere.

## Voice chats (LiveKit)

We moved to LiveKit for Agora, so to make it work on iOS you need to compile some frameworks and inject them into application as well as our dylib. You need to have Xcode 16.3+ and Swift tools 6.1+

To compile them you can run script:

```sh
./scripts/build-livekit.sh 
```

In `packages/livekit` folder there will be `AALiveKit.framework`, `LiveKitWebRTC.framework`, `RustLiveKitFFI.framework`. You need them to join voice chats and talk with Android guys out there.
