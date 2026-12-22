# AI 그림 찾기: 가짜를 골라라 (Spot the AI)

그림 4장 중 AI가 만든 1장을 제한 시간 안에 고르는 iOS 게임.
SwiftUI · iOS 17+ · 세로 고정 · 백엔드 없음.

## 폴더 구조

| 경로 | 내용 |
| --- | --- |
| `scripts/fetch_human.py` | Met Museum Open Access API에서 퍼블릭 도메인 회화 수집 |
| `scripts/build_rounds.py` | 사람 그림 3장 + AI 1장을 묶어 `rounds.json` 생성 |
| `scripts/fetch_cats.py` | 고양이 카테고리 전용: 직접 고른 작품을 고양이 중심으로 잘라 수집 |
| `scripts/draw_map_art.py`, `scripts/render_map_art.js` | 스테이지 지도 일러스트(액자, 관람객, 계단, 입구, 지붕, 소품)를 그려 에셋으로 내보냄 |
| `scripts/categories.py` | 11개 카테고리 정의, 기본 힌트 |
| `scripts/exclude_ids.txt` | 검수에서 제외한 작품 ID (카테고리 불일치, 액자·여백 노출 등) |
| `content/human/catalog.json` | 수집한 작품의 제목·작가·연도·출처 URL (이미지 원본은 git 제외) |
| `ai/<카테고리>/` | AI 이미지 (현재 95장, 출처는 `ai/SOURCES.json`) |
| `SpotTheAI/` | 앱 소스, 리소스, 단위 테스트, UI 테스트 |
| `fastlane/` | 스토어 문구(ko, en-US), TestFlight 업로드 레인 |
| `docs/` | AI 이미지 제작 가이드, 출시 체크리스트, 개인정보 처리방침 |
| `project.yml` | XcodeGen 프로젝트 정의 |

## 콘텐츠 파이프라인

```sh
pip install requests pillow

# 1) 사람 그림 수집 (카테고리당 30장 = 300장, 이어받기 가능)
python3 scripts/fetch_human.py --per-category 30
python3 scripts/fetch_cats.py   # 고양이 그림 15장 (AI가 고양이면 나머지도 고양이여야 한다)

# 2) AI 이미지를 ai/<카테고리>/ 에 넣는다
#    카테고리: portrait landscape still_life animals flowers
#              seascape cityscape interior horses mythology cats
#    고양이가 주인공인 AI 이미지는 animals 가 아니라 cats 에 넣는다
#    힌트(선택): ai/hints.json
#    { "portrait/001.png": { "ko": "왼손 손가락이 여섯 개", "en": "Six fingers on the left hand" } }

# 3) 라운드 생성 → SpotTheAI/Resources/Content/
python3 scripts/build_rounds.py
```

AI 이미지가 아직 없으면 `--placeholder-ai` 로 표시가 들어간 더미 이미지를 채워
앱을 실행해 볼 수 있다. 더미가 들어간 빌드는 출시하면 안 된다
(DEBUG 빌드 홈 화면에 경고가 보인다).

Met API는 요청이 몰리면 HTTP 403으로 잠시 차단한다. 스크립트는 요청 간격을 두고
차단되면 기다렸다가 재시도하며, 계속 막히면 중단한다. 다시 실행하면 이어서 받는다.

## 앱 빌드

```sh
brew install xcodegen
xcodegen generate
open SpotTheAI.xcodeproj
```

`.xcodeproj` 와 `Info.plist` 는 `project.yml` 에서 생성되므로 커밋하지 않는다.
푸시하면 GitHub Actions(`.github/workflows/ios.yml`)가 시뮬레이터에서 빌드, 단위 테스트,
한 판을 실제로 플레이하는 UI 테스트를 돌리고 스크린샷(`screenshots`)과
앱 미리보기 영상(`preview`)을 아티팩트로 남긴다.

## 이미지 라이선스

사람 그림은 모두 The Metropolitan Museum of Art Open Access (CC0 1.0) 작품이며
`isPublicDomain=true` 인 것만 수집한다. 작품별 출처는 `content/human/catalog.json`
과 앱의 설정 > 이미지 출처 화면에 있다.

AI 그림은 공개 데이터셋 [DiffusionDB](https://huggingface.co/datasets/poloclub/diffusiondb)(CC0 1.0)의
Stable Diffusion 생성 이미지에서 골랐다. 이미지별 원본 위치와 프롬프트는 `ai/SOURCES.json` 에 있다.
