# AirMouse

**English** · [한국어](#한국어)

Turn your AirPods case into an air mouse for your Mac.
Keep the AirPods in their case with the lid open, hold it in your hand and move your wrist: the cursor follows.
Tap the case to click; twist your wrist right and back to right-click.

- Menu bar app, Swift Package (SwiftUI + CoreMotion `CMHeadphoneMotionManager`)
- Built on the ideas of the open-source [PodMouse](https://github.com/0xCodez/PodMouse) (MIT). What was taken and what is new is listed in [NOTICE.md](NOTICE.md)
- Where it could go next: [ROADMAP.md](ROADMAP.md)

> **Status (2026-12-24)**: builds and runs on macOS 27 (Apple Silicon); all 48 logic tests pass.
> Tested with AirPods Pro.

## 1. Requirements

- A Mac running macOS 14 or later
- Xcode (from the App Store; open it once so it installs its extra components)
- AirPods Pro (other AirPods with head tracking may work, untested)

Check in Terminal:
```bash
swift --version   # 5.9 or later
```

## 2. Build and run

```bash
cd AirMouse            # this folder
swift test             # ① logic tests (no AirPods needed)
make run               # ② builds ~/Applications/AirMouse.app and opens it
```

- `make run` runs `scripts/build-app.sh`, which wraps the binary in an `.app` with an `Info.plist` (the motion permission text) and signs it.
  Running with `swift run` or Xcode's Run button gives you a bare binary, and the motion permission prompt may never appear. Use `make run`.
- The app is built in `~/Applications`, not in this folder: inside an iCloud-synced folder (Desktop, Documents) Finder metadata gets attached and breaks the signature.
- It signs with your first non-revoked "Apple Development" certificate, so permissions survive rebuilds. With none, it falls back to ad hoc signing.
- To edit the code in Xcode: `open Package.swift`.

## 3. First-time setup

Menu names below are from macOS 27; older versions may differ slightly.

1. **Control permission** (moving the cursor and clicking):
   System Settings → Privacy & Security → the list of apps allowed to control your Mac
   (*Accessibility* on older macOS) → **+** → `~/Applications/AirMouse.app` → turn it on.
   If the cursor still doesn't move, quit and reopen the app.
2. **Motion permission**: turn AirMouse on from the menu bar and allow the prompt.
   If you denied it: Privacy & Security → Motion & Fitness → AirMouse.
3. **Prepare the AirPods**
   - Keep the AirPods in the case **with the lid open** (closing it disconnects them)
   - **Turn off automatic ear detection**: System Settings → Bluetooth → AirPods ⓘ → AirPods settings → Audio & Routing.
     With it on, motion stops the moment the AirPods leave your ears.
   - **Sound output = AirPods**: the app switches to them on launch; you can also switch from the checklist in the menu
   - Turn off Bluetooth on your iPhone while testing so it doesn't take the AirPods
4. **Calibrate**: menu → Calibrate, then follow the window:
   hold still → wrist left-right three times (right first) → pause → up-down three times (up first).
   This works whichever way the AirPods lie in the case.
5. (Optional) **Tune tap strength**: hold still and tap the case three times; the threshold is set for you.

## 4. Usage

| Move | Result |
|---|---|
| Wrist left-right / up-down | Move the cursor |
| Tap the case with a finger | Click (at where the cursor was just before the tap) |
| Twist your wrist right and back | Right-click |
| Twist left and back | Start / end a drag (turn on in settings) |
| ⌃⌥Space | Pause / resume |
| ⌃⌥C | Center the cursor |

The menu has speed, tap strength, precision mode and axis inversion. Settings and calibration are saved.

**Sensor view** window: measured Hz, rotation speed, tap strength bar, recording.
Recordings are saved as CSV in `~/Documents/AirMouse/`, in the same format as PodMouse's, so you can drop them into `Tests/AirMouseCoreTests/Fixtures/` and use them in tests.

## 5. Troubleshooting

| Symptom | Check |
|---|---|
| Checklist says "no motion" | Lid open? Ear detection off? Sound output on AirPods? Did your iPhone take the AirPods? |
| Motion arrives but the cursor doesn't move | Calibrated? Control permission on? After a rebuild, remove AirMouse from the permission list and add it again |
| Direction is reversed | Recalibrate; if still wrong, invert the axis |
| Taps don't click / click too easily | Tune tap strength, or use the slider (the orange line in the sensor view is the threshold) |
| Permissions reset on every build | Add your Apple account in Xcode so you get an "Apple Development" certificate |
| `codesign` errors | Happens inside iCloud-synced folders; `make run` builds into `~/Applications` to avoid it |
| "AirMouse contains malware and was not opened" | It was signed with a revoked development certificate. `make run` now skips revoked ones; delete any old `build/AirMouse.app` |

## Structure

```
Sources/
  AirMouseCore/            pure logic (Foundation only, tests also run on Linux)
    Vec3.swift               sensor value types
    Calibration.swift        learns this hand's rotation axes from left-right and up-down sweeps
    Pointer.swift            rotation speed → cursor speed, 120 Hz interpolation
    PrecisionFilter.swift    precision mode (One Euro filter)
    Gestures.swift           taps, twists, automatic tap-strength tuning
    RateMeter.swift          measured Hz
    MotionCSV.swift          recording files
    AirMousePipeline.swift   state machine tying all of the above together
  AirMouse/                Mac app
    AirMouseApp.swift        menu bar + windows
    AppModel.swift           sensor → pipeline → cursor, connection watching
    MotionService.swift      CMHeadphoneMotionManager
    SilentAudio.swift        silent playback (so the AirPods send motion to the Mac)
    AudioRoute.swift         sound output switching
    PointerOutput.swift      cursor and click events
    HotkeyMonitor.swift      shortcuts
    Recorder.swift           sensor recording
    Views.swift              menu, calibration guide, sensor view
Tests/AirMouseCoreTests/   tests + Fixtures (real case recording)
```

Flow:
```
AirPods sensor (~50 Hz) → yaw / pitch / twist speeds along calibrated axes
   ├─ gesture detection → click / right-click / drag
   └─ precision mode → dead zone + acceleration → 120 Hz interpolation → cursor
```

## License

MIT, see [LICENSE](LICENSE). Parts come from PodMouse and AirCursor (both MIT); see [NOTICE.md](NOTICE.md).

---

# 한국어

[English](#airmouse) · **한국어**

에어팟 케이스를 맥 에어마우스로 써요.
에어팟을 케이스에 넣은 채(뚜껑 열고) 손에 들고 손목을 움직이면 맥 커서가 따라 움직여요.
케이스를 톡 치면 클릭, 손목을 오른쪽으로 비틀었다 돌아오면 오른쪽 클릭이에요.

- 메뉴바 앱, Swift Package (SwiftUI + CoreMotion `CMHeadphoneMotionManager`)
- 오픈소스 [PodMouse](https://github.com/0xCodez/PodMouse)(MIT)의 방식을 바탕으로 만들었어요. 가져온 부분과 새로 만든 부분은 [NOTICE.md](NOTICE.md)
- 다음에 키울 방향은 [ROADMAP.md](ROADMAP.md)

> **상태 (2026-12-24)**: macOS 27(Apple Silicon)에서 빌드·실행 확인, 로직 테스트 48개 모두 통과.
> 에어팟 프로로 테스트했어요.

## 1. 준비물

- macOS 14 이상 맥
- Xcode (App Store에서 설치하고, 한 번 실행해서 추가 구성요소까지 설치)
- 에어팟 프로 (헤드 트래킹 되는 다른 에어팟도 될 수 있지만 안 해 봄)

터미널에서 확인:
```bash
swift --version   # 5.9 이상이면 됨
```

## 2. 빌드하고 실행하기

```bash
cd AirMouse            # 이 폴더
swift test             # ① 로직 테스트 (에어팟 없어도 됨)
make run               # ② ~/Applications/AirMouse.app 만들고 실행
```

- `make run`은 `scripts/build-app.sh`를 돌려서 실행 파일을 `.app`으로 감싸고 `Info.plist`(모션 권한 문구)를 넣은 뒤 서명해요.
  `swift run`이나 Xcode의 Run 버튼으로 돌리면 `.app`이 아니라서 모션 권한 창이 안 뜰 수 있어요. 꼭 `make run`으로.
- 앱은 이 폴더가 아니라 `~/Applications`에 만들어져요. iCloud 동기화 폴더(데스크탑·문서) 안에서는 Finder 속성이 붙어 서명이 깨지기 때문이에요.
- 폐기되지 않은 첫 "Apple Development" 인증서로 서명해서, 다시 빌드해도 권한이 유지돼요. 인증서가 없으면 임시(ad hoc) 서명.
- 코드 편집은 `open Package.swift` 하면 Xcode로 열려요.

## 3. 처음 한 번 설정

메뉴 이름은 macOS 27 기준이에요. 옛 버전은 조금 다를 수 있어요.

1. **기기 제어 권한** (커서 이동·클릭):
   시스템 설정 → 개인정보 보호 및 보안 → **기기 제어 및 데이터 접근**(옛 버전은 "손쉬운 사용")
   → **+** → `~/Applications/AirMouse.app` → 켜기.
   켠 뒤에도 커서가 안 움직이면 앱을 껐다 다시 실행.
2. **모션 권한**: 메뉴바에서 AirMouse를 켜면 묻는 창이 떠요 → 허용.
   거부했다면: 개인정보 보호 및 보안 → **동작 및 피트니스** → AirMouse.
3. **에어팟 준비**
   - 에어팟을 케이스에 넣고 **뚜껑을 열어 둔 채** 쓰기 (닫으면 연결이 끊겨요)
   - **자동으로 착용 감지 끄기**: 시스템 설정 → Bluetooth → 에어팟 ⓘ → AirPods 설정 → 오디오 및 라우팅.
     켜져 있으면 귀에서 빠지는 순간 모션이 안 와요
   - **소리 출력 = 에어팟**: 앱이 켜질 때 자동으로 바꾸고, 메뉴의 체크리스트에서도 바꿀 수 있어요
   - 테스트할 땐 아이폰이 에어팟을 가져가지 않게 아이폰 블루투스를 잠깐 꺼 두면 편해요
4. **보정하기**: 메뉴 → 보정하기 → 안내 창대로
   가만히 → 손목 좌우로 세 번(오른쪽부터) → 잠깐 멈춤 → 위아래로 세 번(위부터).
   케이스 안에서 에어팟이 어느 방향으로 누워 있든 이걸로 맞춰져요.
5. (선택) **탭 세기 맞추기**: 가만히 든 채 케이스를 3번 톡톡 → 기준값 자동 설정

## 4. 쓰는 법

| 동작 | 결과 |
|---|---|
| 손목 좌우 / 위아래 | 커서 이동 |
| 케이스를 손가락으로 톡 | 클릭 (톡 치기 직전 위치에) |
| 손목을 오른쪽으로 비틀었다 돌아오기 | 오른쪽 클릭 |
| 왼쪽으로 비틀었다 돌아오기 | 드래그 시작/끝 (설정에서 켜야 함) |
| ⌃⌥Space | 일시정지 / 재개 |
| ⌃⌥C | 커서를 화면 가운데로 |

메뉴에서 속도, 탭 세기, 정밀 모드, 반전을 바꿀 수 있어요. 설정과 보정값은 저장돼요.

**센서 보기** 창: 실측 Hz, 회전 속도, 탭 세기 막대, 녹화.
녹화 파일은 `~/Documents/AirMouse/`에 CSV로 남고, PodMouse 녹화와 같은 형식이라 `Tests/AirMouseCoreTests/Fixtures/`에 넣고 테스트에 바로 쓸 수 있어요.

## 5. 안 될 때

| 증상 | 확인할 것 |
|---|---|
| 체크리스트에 "모션 안 들어옴" | 뚜껑 열림? 착용 감지 꺼짐? 소리 출력이 에어팟? 아이폰이 에어팟을 가져가진 않았나? |
| 모션은 오는데 커서가 안 움직임 | 보정 했나? 기기 제어 권한 켰나? 다시 빌드했으면 권한 목록에서 AirMouse 지웠다가 다시 추가 |
| 방향이 반대 | 다시 보정, 그래도 반대면 좌우/상하 반전 |
| 톡 쳐도 클릭이 안 됨 / 너무 잘 됨 | 탭 세기 맞추기, 또는 탭 세기 슬라이더(센서 보기 창의 주황 선이 기준값) |
| 빌드할 때마다 권한이 풀림 | Xcode에 애플 계정을 넣으면 "Apple Development" 인증서가 생겨서 유지돼요 |
| `codesign` 오류 | iCloud 동기화 폴더라서 생기는 문제. `make run`은 `~/Applications`에 만들어서 피해요 |
| "악성 코드가 포함되어 있어 열리지 않았습니다" | 폐기(revoke)된 개발 인증서로 서명된 경우. `make run`은 폐기된 인증서를 건너뛰어요. 예전에 만든 `build/AirMouse.app`은 지우기 |

## 구조

```
Sources/
  AirMouseCore/            순수 로직 (Foundation만, 리눅스에서도 테스트)
    Vec3.swift               센서 값 타입
    Calibration.swift        좌우·상하 흔들기로 이 손의 회전축 배우기
    Pointer.swift            회전 속도 → 커서 속도, 120Hz 보간
    PrecisionFilter.swift    정밀 모드 (One Euro 필터)
    Gestures.swift           톡 치기, 비틀기, 탭 세기 자동 맞추기
    RateMeter.swift          실측 Hz
    MotionCSV.swift          녹화 파일
    AirMousePipeline.swift   위를 다 묶은 상태 머신
  AirMouse/                맥 앱
    AirMouseApp.swift        메뉴바 + 창
    AppModel.swift           센서 → 파이프라인 → 커서, 연결 감시
    MotionService.swift      CMHeadphoneMotionManager
    SilentAudio.swift        무음 재생 (에어팟이 맥에 모션을 보내게)
    AudioRoute.swift         소리 출력 전환
    PointerOutput.swift      커서·클릭 이벤트
    HotkeyMonitor.swift      단축키
    Recorder.swift           센서 녹화
    Views.swift              메뉴, 보정 안내, 센서 보기
Tests/AirMouseCoreTests/   테스트 + Fixtures(실제 케이스 녹화)
```

흐름:
```
에어팟 센서 (약 50Hz) → 보정된 축으로 좌우/상하/비틀기 속도
   ├─ 제스처 판정 → 클릭 / 오른쪽 클릭 / 드래그
   └─ 정밀 모드 → 데드존+가속 → 120Hz 보간 → 커서 이동
```

## 라이선스

MIT, [LICENSE](LICENSE) 참고. 일부는 PodMouse와 AirCursor(둘 다 MIT)에서 가져왔어요. [NOTICE.md](NOTICE.md) 참고.
