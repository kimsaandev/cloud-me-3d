# Cloud Me 3D

[English](README.md)

**벽 앞에 가만히 서면 내 실루엣이 얼굴 달린 구름으로 부풀어 하늘로 올라갑니다.** Godot 4와 웹캠으로 만든 인터랙티브 프로젝션 작품입니다. 서 있던 포즈가 그대로 말랑한 3D 구름이 됩니다.

![가상 방문자가 걸어와 두 팔을 들고 멈추면 카운트다운 뒤 웃는 구름이 되어 떠오릅니다.](docs/cloud-me-demo.gif)

*실제 프로그램 화면입니다. 방문자는 `sender.py --fake`로 만든 가상 입력이며 카메라는 쓰지 않았습니다.*

## 카메라 없이 보기

[Godot 4.7 이상](https://godotengine.org/download/)을 설치하고 실행합니다.

```sh
git clone https://github.com/kimsaandev/cloud-me-3d.git
cd cloud-me-3d
godot --path .
```

Windows에서는 `Start.cmd`를 더블클릭해도 됩니다. 웹캠 신호가 없으면 데모 손님이 7초마다 구름이 됩니다. Space를 누르면 바로 한 명 추가됩니다.

## 웹캠 연결

Python 3.12를 권장합니다. 더 새 버전에는 MediaPipe가 설치되지 않을 수 있습니다. Windows에서는 가상환경을 짧은 경로에 만드세요.

```sh
py -3.12 -m venv C:\venvs\cloudme
C:\venvs\cloudme\Scripts\pip install -r requirements.txt
C:\venvs\cloudme\Scripts\python sender.py --preview
```

1. Godot 프로젝트를 먼저 켜고 `sender.py`를 실행합니다.
2. 카메라에 벽과 그 앞 바닥이 함께 보이게 둡니다. 발이 화면 안에 있어야 합니다.
3. 손님이 설 자리에 한 사람을 세우고 P를 누릅니다.
4. 포즈를 잡고 2.5초 멈춥니다.

책상 앞에서 시험할 때는 발이 보이지 않으니 Z를 눌러 발 위치 확인을 끄세요.

## 조작

| 키 | 동작 |
| --- | --- |
| P | 지금 서 있는 사람에 맞춰 서는 위치 설정 |
| Z | 발 위치 확인 켜기/끄기 |
| M | 좌우 반전 |
| C | 지금 서 있는 사람으로 바로 구름 만들기 |
| Space | 데모 손님 추가 |
| D | 받은 마스크와 움직임 값 보기 |
| F | 전체화면 |
| Esc | 종료 |

동작 원리와 조절값은 [영문 README](README.md#how-it-works)에 있습니다.

## 남은 작업

- 실루엣과 벽에 비친 화면의 위치를 정확히 맞추는 보정이 아직 없습니다.
- 전체 흐름은 Windows 11에서 가상 방문자로 확인했습니다. 실제 벽과 프로젝터, 여러 사람이 있는 환경은 더 시험해야 합니다.

[서드파티 고지](THIRD_PARTY_NOTICES.md) · [MIT 라이선스](LICENSE)
