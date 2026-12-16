# ACIO

ACIO is an iPhone app that counts **squats** and **push-ups** with the phone camera and **rejects fake reps**. It needs no account and no server: everything runs on the phone.

## The idea

Google ML Kit detects the body as 33 keypoints in every frame. It tells you **where** the body is, but not **whether a rep was real**. A simple angle threshold is easy to fool. It also counts:
- sitting on a chair and waving the arms;
- lifting one knee in place;
- lying down and bending the arms in the air.

My contribution is the layer on top of the keypoints. It decides whether each rep is **valid** or **rejected**, and every rejection comes with a reason.

## How it works

```
Camera → ML Kit pose detection → filtering → normalized features → camera-view detection
       → personal calibration → state machine → 7-check validator
```

1. **Filtering.** Keypoints below 0.5 confidence are dropped, and the rest are smoothed over time with an EMA filter.
2. **Normalized features.** Everything is measured relative to body size, so the distance to the phone doesn't matter.
   - Squats: hip height above the ankles.
   - Push-ups: shoulder height above the wrists.
3. **Camera view.** The app detects whether it sees the person from the side, diagonally or from the front, and adapts the thresholds.
4. **Calibration.** The user holds the start pose briefly, and the app learns their proportions. An anti-chair test refuses to start when the person is seated.
5. **State machine.** States go Calibrating → Up → In rep, with hysteresis, so noise and half reps are not counted.
6. **Validation.** A rep counts only if it passes every check:

| Check | Squat | Push-up |
|---|---|---|
| Body visible | ≥ 60% of frames | ≥ 60% of frames |
| Support stays fixed | feet | palms |
| Realistic duration | 0.5–10 s | 0.4–10 s |
| Depth | hips drop ≥ 20% | shoulders drop ≥ 35% |
| Joint bends | knee ≤ 140° | elbow ≤ 115° |
| Whole body moves | shoulders drop too | hips drop too |
| Posture | back not over-tilted | body straight |

The core logic is in `lib/services/detection/` and `lib/services/exercise_counter.dart`.

## Evaluation

- **Baseline comparison.** An angle-only counter (`baseline_counter.dart`) runs in parallel on the same frames. It counts the fakes; ACIO rejects them.
- **23 automated tests** (`flutter test`): 18 simulated scenarios, 4 real sessions recorded on the phone and replayed frame by frame, and 1 app start test.
- **Developer metrics** in the app: live comparison with the baseline, the last rejection reason, and precision/recall from manual labeling.
- **CSV logs** for every session; `scripts/trage_loguri.sh` copies them to a Mac.

## Demo videos

Screen recordings from the iPhone are in [`VIDEO_DEMO/`](VIDEO_DEMO):
- [`squats_demo.mp4`](VIDEO_DEMO/squats_demo.mp4): real squats counted, then fakes rejected.
- [`pushups_demo.mp4`](VIDEO_DEMO/pushups_demo.mp4): push-ups, with rejected half reps.

## Run

```bash
flutter pub get
flutter run --release
```

To install on a device, open `ios/Runner.xcworkspace` in Xcode and select your signing team.

---

Iosif-Alexandru Nagy · Cybersecurity, 1st year · West University of Timișoara, Faculty of Computer Science
