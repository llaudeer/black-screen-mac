# 검은화면 (Black Screen)

**모니터만 끄고, 컴퓨터는 계속 돌리는 맥 앱**
Turn the monitor off at night while your Mac keeps working.

<img src="docs/menu.png" width="380" alt="메인 메뉴: 화면 끄기, 검은 창으로 덮기, 깨워 둘 시간, 매일 자동으로 끄기">

맥미니를 밤새 돌려 놓고 같은 방에서 자는데, 모니터 불빛 때문에 매일 밤 전원을 뽑았다가 아침에 다시 꽂았습니다. 그게 귀찮아서 만들었습니다.

▶ [13초 소개 영상](docs/reel.mp4) · [만든 과정](PORTFOLIO.md)

## 할 수 있는 것

- **화면 끄기**: 누르면 5초 뒤 모니터를 끕니다. 맥은 정한 시간(기본 8시간) 동안 잠들지 않습니다.
- **저절로 켜지면 다시 끄기**: 자는 동안 화면이 혼자 켜지면 검은 덮개로 가리고 다시 끕니다.
- **검은 창으로 덮기**: 모니터가 안 꺼지는 환경이면 까맣게 덮습니다.
- **매일 자동으로 끄기**: 시각을 정해 두면 창이 뜨고, 1분 안에 취소하지 않으면 꺼집니다.
- **돌아오기**: 마우스를 움직이고 클릭. 화면만 돌아오고 하던 일은 계속됩니다. 맥이 잠겼다면 암호를 넣으세요. 잠금 화면에서 `Esc`를 누르면 맥이 화면을 다시 끕니다.

계정, 광고, 네트워크 통신이 없습니다.

## 설치

macOS 13 이상과 Xcode가 필요합니다. 정식 서명을 아직 하지 않아 직접 빌드해서 씁니다.

```bash
git clone https://github.com/llaudeer/black-screen-mac.git
cd black-screen-mac
bash scripts/build.sh --shortcut
```

바탕화면에 `화면 끄기`가 생깁니다. 열면 메뉴가 나오고, 버튼을 누르기 전에는 꺼지지 않습니다.

실제로 끄지 않고 어떤 명령을 쓰는지만 볼 수도 있습니다.

```bash
"검은화면.app/Contents/MacOS/BlackScreen" --dry-run
```

## 어떻게 동작하나

맥에 원래 있는 명령 두 개를 씁니다. `pmset displaysleepnow`로 화면을 끄고, `caffeinate`로 맥이 잠들지 않게 합니다. 예약은 `launchd`가 맡습니다. 밤사이 있었던 일은 `~/Library/Logs/검은화면.log`에만 남습니다.

## 아직 안 되는 것

- 하룻밤(약 8시간) 써 봤을 때 새벽에 맥의 보안 알림 때문에 한 번 켜졌다가 30초 뒤 다시 꺼졌습니다. 일반 알림은 시스템 설정의 알림에서 디스플레이가 잠자기 상태일 때를 끄면 되지만, 보안 알림은 그래도 화면을 켤 수 있습니다.
- 끈 직후 손이 마우스에 스쳐 화면이 켜지던 문제는 고쳤지만, 고친 버전으로 밤을 보내 보지는 않았습니다.
- 화면이 꺼진 뒤 잠기는 시간은 맥의 잠금 화면 설정을 따릅니다. 앱이 바꾸지 않습니다.
- 모니터와 맥의 전원 불빛은 끄지 못합니다.
- 화면을 보고 클릭하는 자동화가 꺼진 화면에서도 도는지는 확인하지 않았습니다.

써 보고 안 되는 게 있으면 [Issues](https://github.com/llaudeer/black-screen-mac/issues)에 모니터 모델과 함께 남겨 주세요. 쓸 만했다면 ⭐ 하나 부탁드립니다.

## English

I leave my Mac mini running overnight and sleep in the same room, and I got tired of unplugging the monitor every night.

- Turns the display off 5 seconds after you click, and keeps the Mac awake for the hours you choose (8 by default)
- If the display wakes up by itself, it covers the screen in black and turns it off again
- Falls back to a full-screen black cover when the display will not turn off
- Optional daily schedule with a one-minute cancel window
- Move the mouse and click to come back; your work keeps running. If your Mac is locked, type your password (on the lock screen, `Esc` turns the display off again)
- No account, no ads, no network access

Requires macOS 13+ and Xcode. Build it with `bash scripts/build.sh --shortcut`. The interface is in Korean for now.

Known issue: in one full-night test (about 8 hours) a macOS security notification turned the display on once, and the app turned it off again 30 seconds later.

## 개발

`swift test`로 테스트 50개를 돌립니다. 전체 옵션은 `--help`. 기획과 사용은 사람이, 구현은 Claude Code로 했습니다.
