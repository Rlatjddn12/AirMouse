# 가져온 코드와 라이선스

AirMouse는 오픈소스 **PodMouse**(같은 "케이스를 에어마우스로" 아이디어)를 읽고 배운 위에 만들었다.
어디까지가 가져온 것이고 어디부터가 우리 것인지 파일마다 맨 위 주석에 적어 뒀다.

## 가져온 것 (PodMouse, MIT)

https://github.com/0xCodez/PodMouse

| 우리 파일 | 가져온 내용 |
|---|---|
| `Sources/AirMouseCore/Vec3.swift` | Vec3, MotionFrame |
| `Sources/AirMouseCore/Calibration.swift` | AxisCalibration, SweepAxis, Calibrator (주석만 한국어로) |
| `Sources/AirMouseCore/Pointer.swift` | PointerSmoother, 매핑 공식과 손 모드 값 |
| `Sources/AirMouseCore/Gestures.swift` | 탭·비틀기 판정 방식 (케이스 모드만 남겨 다시 씀) |
| `Sources/AirMouse/AudioRoute.swift` | CoreAudio 출력 전환 (에어팟 프로 먼저 고르기는 우리가 추가) |
| `Sources/AirMouse/SilentAudio.swift` | 무음 재생으로 모션 받기 (원래 AirCursor의 아이디어) |
| `Tests/AirMouseCoreTests/Fixtures/podmouse-airpods4-case.csv` | 에어팟 4 케이스 녹화 파일 그대로 |
| `Tests/.../CalibrationTests.swift`, `RecordingTests.swift` 일부 | 테스트 도우미와 보정·녹화 테스트 일부 |

PodMouse는 다시 AirCursor(https://github.com/m-afham/AirCursor, MIT)의 매핑·보간과 무음 재생 아이디어를 썼다.

## 우리가 만든 것

- `AirMousePipeline` — 보정·탭 맞추기·커서·제스처를 UI 없이 묶은 상태 머신 (맥 없이 녹화로 테스트)
- 정밀 모드 (`PrecisionFilter`, One Euro 필터를 회전 속도에)
- 탭 확인 창 (탭 직후 빠르게 돌면 비틀기로 봄) + 제스처 시작 시각으로 클릭 위치 되돌리기
- 탭 세기 자동 맞추기 (`TapTuner`)
- 실측 Hz 측정 (`RateMeter`) + 센서 녹화(`Recorder`, `MotionCSV`, PodMouse 녹화와 같은 형식)
- 맥 앱 전체 구조(AppModel, 연결 감시·재시작, 메뉴/보정/센서 창, 단축키), 한국어 UI

---

## PodMouse 라이선스 원문

```
MIT License

Copyright (c) 2026 PodMouse contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

AirCursor: Copyright (c) 2026 m-afham and AirCursor contributors, MIT License.
