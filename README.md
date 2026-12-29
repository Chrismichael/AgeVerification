# Age Verification

The App Store age check in one line of Swift. Free, open source, MIT.

```swift
import SwiftUI
import AgeVerification

@main
struct MyApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .ageCheck()
        }
    }
}
```

AgeVerification asks Apple's Declared Age Range API for the person's age range when Apple says the law requires it. You get a bracket, never a birthdate. Most ages are declared by the person or a parent, so treat it as a signal, not proof.

## Setup

1. In Xcode, choose **File > Add Package Dependencies** and paste:

   ```text
   https://github.com/Chrismichael/AgeVerification
   ```

2. On your app target, open **Signing & Capabilities** and add **Declared Age Range**.
3. Add `.ageCheck()` to your root view.

You need Xcode 26.5 or later. Your app can still support iOS 15 and macOS 12. Live checks run on iOS 26.4, macOS 26.4 and later.

## Use the answer

```swift
ContentView()
    .ageCheck { result in
        chatEnabled = result.isKnownAdult
    }
```

| Result | Meaning |
| --- | --- |
| `.signal(signal)` | Apple shared a range. `signal.bracket` is `.under13`, `.from13to15`, `.from16to17`, `.adult`, or `nil` if the range crosses brackets |
| `.notRequired` | Apple says this person does not need an age check |
| `.declined` | The person chose not to share |
| `.unavailable(issue)` | No answer, with the reason |

Only a real signal makes `isKnownAdult` or `isKnownMinor` true. Everything else means you do not know the age. AgeVerification never guesses and never blocks your app.

Under the California law, receiving a signal means you are treated as knowing the person's age range. If your app does anything different for kids, use the answer.

## UIKit and AppKit

```swift
let result = await AgeCheck.check(in: viewController)
```

On the Mac, pass an `NSWindow`. Call it once the screen is visible. In UIKit apps use this instead of the SwiftUI modifier.

## Mac apps

Apple documents its older eligibility flag as always false on macOS. If Apple does not report a requirement on a Mac, AgeVerification returns `.unavailable(.requirementUnknown)` instead of claiming you are clear. To ask anyway:

```swift
ContentView()
    .ageCheck(policy: .always)
```

`.always` also asks people in places with no age law, who will see Apple's prompt. California's law limits requests to those a law requires, so choose it on purpose.

## Test it

Preview any answer in debug builds:

```swift
ContentView()
    .ageCheck(simulating: .signal(AgeSignal(lowerBound: 13, upperBound: 15)!)) { result in
        print(result)
    }
```

Simulation is compiled out of release builds. The iOS simulator without a signed-in account gives you `.unavailable`, not an age. For the real thing, use a [Sandbox Apple Account](https://developer.apple.com/documentation/storekit/testing-age-assurance-in-sandbox) on a device.

If you get `.unavailable(.timedOut)` every time, check step 2 of the setup. In our simulator tests, Apple's lookup never answered when the capability was missing.

## What it handles for you

- One request per launch, shared by every window
- Gives up on Apple's requirement lookup after 15 seconds instead of leaving your app waiting forever
- Retries on return to the app after a temporary failure, three attempts at most
- Never asks again in the same launch after someone declines
- Skips the `isEligibleForAgeFeatures` call that developers have [reported crashing on iOS 26.2](https://developer.apple.com/forums/tags/declared-age-range?page=2)
- Rejects empty or contradictory ranges instead of treating them as adults
- Stops the build on an old Xcode instead of silently doing nothing
- No analytics, no tracking, no server, nothing written to disk

`AgeCheck.latest` holds the last answer. `AgeCheck.reset()` clears it.

## What it does not do

- Parental consent for significant app changes, which Texas requires. Use Apple's [PermissionKit](https://developer.apple.com/documentation/permissionkit).
- Android.
- Legal advice. Using this package does not by itself make your app compliant. You are responsible for your app, so ask a lawyer if you are unsure.

## Sources

- [Apple: age assurance requirements by region](https://developer.apple.com/support/age-assurance/)
- [Apple: Declared Age Range](https://developer.apple.com/documentation/declaredagerange)
- [California AB 1856](https://calmatters.digitaldemocracy.org/bills/ca_202520260ab1856), which amends AB 1043

## Status

Builds with no errors in Xcode 27.2 for iOS, macOS and Mac Catalyst. The logic is covered by 19 tests. The live Apple call has been run in the iOS 27.2 simulator but not yet confirmed with a real shared age on a device, so test in your own app before you ship, and [open an issue](https://github.com/Chrismichael/AgeVerification/issues) with what you find.

## License

MIT. Made by Chris Davidson.
