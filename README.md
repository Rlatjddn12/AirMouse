# AirMouse — 에어팟 케이스를 들고 쓰는 맥 에어마우스

에어팟을 케이스에 넣은 채(뚜껑 열고) 손에 들고 손목을 움직이면 맥 커서가 움직인다.
케이스를 톡 치면 클릭, 손목을 오른쪽으로 비틀었다 돌아오면 오른쪽 클릭.

- 메뉴바 앱, Swift Package (SwiftUI + CoreMotion `CMHeadphoneMotionManager`)
- 오픈소스 PodMouse(MIT)를 읽고 그 방식을 바탕으로 만듦. 가져온 부분과 우리가 만든 부분은 [NOTICE.md](NOTICE.md)
- 다음에 키울 방향은 [ROADMAP.md](ROADMAP.md)

> **상태 (2026-12-24)**: 아직 맥에서 한 번도 빌드해 보지 않은 코드야. 처음 `swift build`에서 오류가 몇 개 날 수 있어.
> 순수 로직(보정·커서·제스처)은 같은 로직을 파이썬으로 옮겨서 PodMouse의 실제 케이스 녹화로 숫자를 확인했고,
> Swift 테스트도 그 숫자에 맞춰 써 뒀어. 맥에서 `swift test`로 진짜 확인하는 게 첫 단계.

---

## 1. 준비물

- macOS 14 이상 맥
- Xcode (App Store에서 설치. 한 번 실행해서 추가 구성요소 설치까지)
- 에어팟 프로 2 (헤드 트래킹 되는 다른 에어팟도 될 수 있지만 안 해 봄)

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

- `make run`은 `scripts/build-app.sh`를 돌려서 실행 파일을 `.app`으로 감싸고 `Info.plist`(모션 권한 문구)를 넣은 뒤 서명해.
  `swift run`이나 Xcode의 Run 버튼으로 바로 돌리면 `.app`이 아니라서 모션 권한이 안 뜰 수 있어. 꼭 `make run`으로.
- 코드 편집은 `open Package.swift` 하면 Xcode로 열려.
- Claude Code로 할 거면 이 폴더에서 `claude` 실행하고:
  `"swift test 돌리고 make run까지 해 줘. 빌드 오류 나면 고쳐 줘"`

## 3. 처음 한 번 설정

1. **손쉬운 사용 권한**: 앱을 켜면 안내창이 떠. 시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용 → AirMouse 켜기.
   켠 뒤에도 커서가 안 움직이면 앱을 껐다 다시 실행.
2. **모션 권한**: 메뉴바에서 AirMouse를 켜면 묻는 창이 떠 → 허용.
3. **에어팟 준비**
   - 에어팟을 케이스에 넣고 **뚜껑을 열어 둔 채** 쓰기 (닫으면 연결이 끊겨)
   - **자동 귀 감지 끄기**: 시스템 설정 사이드바의 에어팟 이름(또는 블루투스 → 에어팟 ⓘ) → 자동 귀 감지 끔.
     켜져 있으면 귀에서 빠지는 순간 모션이 안 와 (PodMouse README 기준)
   - **소리 출력 = 에어팟**: 앱이 켜질 때 자동으로 바꾸고, 메뉴의 체크리스트에서도 바꿀 수 있어
   - 아이폰이 에어팟을 가져가면 안 되니까 테스트할 땐 아이폰 블루투스를 잠깐 끄는 게 편해
4. **보정하기**: 메뉴 → 보정하기 → 안내 창대로
   가만히 → 손목 좌우로 세 번(오른쪽부터) → 잠깐 멈춤 → 위아래로 세 번(위부터).
   케이스 안에서 에어팟이 어느 방향으로 누워 있든 이걸로 맞춰져.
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

메뉴에서 속도, 탭 세기, 정밀 모드, 반전을 바꿀 수 있어. 설정과 보정값은 저장돼.

**센서 보기** 창: 실측 Hz, 회전 속도, 탭 세기 막대, 녹화.
녹화 파일은 `~/Documents/AirMouse/`에 CSV로 남고, PodMouse 녹화와 같은 형식이라 `Tests/AirMouseCoreTests/Fixtures/`에 넣고 테스트에 바로 쓸 수 있어.

## 5. 안 될 때

| 증상 | 확인할 것 |
|---|---|
| 체크리스트에 "모션 안 들어옴" | 뚜껑 열림? 자동 귀 감지 꺼짐? 소리 출력이 에어팟? 아이폰이 에어팟을 가져가진 않았나? |
| 모션은 오는데 커서가 안 움직임 | 보정 했나? 손쉬운 사용 권한 켰나? 다시 빌드했으면 권한 목록에서 AirMouse 지웠다가 다시 추가 |
| 방향이 반대 | 다시 보정, 그래도면 좌우/상하 반전 |
| 톡 쳐도 클릭이 안 됨 / 너무 잘 됨 | 탭 세기 맞추기, 또는 탭 세기 슬라이더(센서 보기 창의 주황 선이 기준값) |
| 빌드할 때마다 권한이 풀림 | Xcode에 애플 계정 넣으면 "Apple Development" 인증서로 서명돼서 유지됨 |
| `codesign` 오류 (데스크톱·문서 폴더에서) | iCloud 동기화 폴더면 속성이 붙어서 그래. 다른 폴더(예: `~/Developer`)로 옮겨서 빌드 |
| "악성 코드가 포함되어 있어 열리지 않았습니다" | 폐기(revoke)된 개발 인증서로 서명된 경우. `make run`이 폐기된 인증서는 건너뛰고 서명해. 예전에 만든 `build/AirMouse.app`은 지우기 |

---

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

v0 뼈대(메인 채널 `new-project/AirMouse/`)와 달라진 점: 각도 대신 회전 속도 + 손별 축 보정,
무음 재생·출력 전환·연결 끊김 처리 추가, 클릭 방식을 고개(끄덕임·머무르기)에서 케이스(톡·비틀기)로.
