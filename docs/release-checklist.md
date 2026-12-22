# 출시 전 체크리스트

코드에는 테스트용 값이 들어 있다. 출시 전에 아래를 실제 값으로 바꾼다.

## 콘텐츠
- [x] AI 이미지 95장 (DiffusionDB, CC0). 더 어려운 이미지로 바꾸려면 `docs/ai-image-guide.md`
- [x] `ai/hints.json` 에 이미지별 "왜 AI인지" 힌트 95개 (ko/en)
- [x] `python3 scripts/build_rounds.py` (플레이스홀더 옵션 없이) → 경고 없이 95라운드

## 식별자
| 항목 | 현재 값 | 위치 |
| --- | --- | --- |
| 번들 ID | `com.aipicturefind.game` | `project.yml` |
| AdMob 앱 ID | 실제 ID | `project.yml` `GADApplicationIdentifier` |
| 보상형·전면·배너 광고 단위 ID | 릴리스: 실제 ID, 디버그: Google 테스트 ID | `Sources/Services/AdsManager.swift` |
| 광고 제거 상품 ID | `com.aipicturefind.game.removeads` | `PurchaseManager.swift` |
| 리더보드 ID | `…game.highscore`, `…game.daily` | `GameCenter.swift` |

## App Store Connect
Actions > "Release (TestFlight)" 의 `store-setup`, `store-listing` 작업이 API로 입력한다.
- [x] 앱 등록, Game Center 리더보드 2개, 인앱 구매 `com.aipicturefind.game.removeads` (₩2,200)
- [x] 이름·부제·설명·키워드·홍보 문구 (ko, en-US): `fastlane/metadata`
- [x] 스크린샷 6.9인치 6장 (ko, en-US): `fastlane/screenshots`
- [x] 카테고리 게임(퀴즈, 퍼즐), 연령 등급 설문, 콘텐츠 권리, 저작권, 심사 메모, 빌드 연결
- [x] 가격 무료, 판매 지역 144곳 (EEA·영국·스위스 제외: 광고 동의 양식(UMP)이 아직 없음)
- [x] 개인정보 처리방침 URL: `docs/privacy-policy.md` (GitHub 공개 페이지)

API로 할 수 없어 App Store Connect 웹에서 직접 하는 것:
- [ ] 앱 개인정보(App Privacy) 설문
- [ ] 심사 연락처 (이름, 전화번호, 이메일)
- [ ] 버전 페이지 "앱 내 구입 및 구독" 에서 광고 제거 상품 선택
- [ ] "심사에 추가" > "심사 제출"

## AdMob
- [x] 실제 앱 ID(`project.yml`)와 광고 단위 ID 3개(보상형, 전면, 배너: `AdsManager.swift`).
      디버그 빌드는 Google 테스트 ID를 쓴다.
- [x] `SKAdNetworkItems` 를 Google 목록(50개)으로 갱신
- [ ] 유럽 배포 시 UMP 동의 양식 추가 (현재는 ATT 팝업만 구현)
- [ ] AdMob 콘솔에서 앱을 App Store 앱과 연결 (출시 후), 결제 정보 입력

## 스크린샷·미리보기
CI(`iOS build`)가 푸시마다 아티팩트로 만든다. 실제 AI 이미지로 라운드를 다시 만든 뒤의 것을 쓴다.
- [ ] `screenshots`: 6.9인치 크기(1320×2868) ko/en × 6화면 중 5장 선택
- [ ] `preview/app-preview.mp4`: UI 테스트가 한 판을 플레이한 녹화를 886×1920, 30초로 변환한 것

## 배포
- [ ] ios-certificates 저장소의 "Provision app secrets" 를 `ai_picture_find` 로 실행
- [ ] Actions > "Release (TestFlight)" 수동 실행 (`fastlane beta`)
      아직 한 번도 돌려 보지 못한 워크플로이므로 첫 실행은 로그를 확인할 것
- [ ] 스토어 문구는 `fastlane/metadata/{ko,en-US}` 에 있다
