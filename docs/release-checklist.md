# 출시 전 체크리스트

코드에는 테스트용 값이 들어 있다. 출시 전에 아래를 실제 값으로 바꾼다.

## 콘텐츠
- [x] AI 이미지 95장 (DiffusionDB, CC0). 더 어려운 이미지로 바꾸려면 `docs/ai-image-guide.md`
- [ ] `ai/hints.json` 에 이미지별 "왜 AI인지" 힌트 작성 (없으면 카테고리 기본 힌트)
- [ ] `python3 scripts/build_rounds.py` (플레이스홀더 옵션 없이) → 경고 없이 95라운드

## 식별자
| 항목 | 현재 값 | 위치 |
| --- | --- | --- |
| 번들 ID | `com.aipicturefind.game` | `project.yml` |
| AdMob 앱 ID | Google 샘플 ID | `project.yml` `GADApplicationIdentifier` |
| 보상형·전면 광고 단위 ID | Google 테스트 ID | `Sources/Services/AdsManager.swift` |
| 광고 제거 상품 ID | `com.aipicturefind.game.removeads` | `PurchaseManager.swift` |
| 리더보드 ID | `…game.highscore`, `…game.daily` | `GameCenter.swift` |

## App Store Connect
- [ ] 앱 등록 (기본 언어 한국어, 영어 현지화 이름 "Spot the AI")
- [ ] Game Center 사용 설정, 리더보드 2개 생성
  - `com.aipicturefind.game.highscore`: 일반(Classic), 높은 점수 순
  - `com.aipicturefind.game.daily`: 반복(Recurring), 매일 초기화
- [ ] 인앱 구매: 비소모성 `com.aipicturefind.game.removeads`
- [ ] 개인정보 처리방침 URL: `docs/privacy-policy.md`
- [ ] 앱 개인정보 설문: AdMob 수집 항목(기기 ID, 광고 데이터, 진단) 신고, 추적 사용 "예"
- [ ] 연령 등급 설문 (고전 회화만 사용, 누드·폭력 주제는 수집 단계에서 제외)

## AdMob
- [ ] AdMob 콘솔에서 앱과 광고 단위(보상형, 전면) 생성 후 ID 교체
- [ ] `SKAdNetworkItems` 를 Google 최신 목록으로 갱신
- [ ] 유럽 배포 시 UMP 동의 양식 추가 (현재는 ATT 팝업만 구현)

## 스크린샷·미리보기
CI(`iOS build`)가 푸시마다 아티팩트로 만든다. 실제 AI 이미지로 라운드를 다시 만든 뒤의 것을 쓴다.
- [ ] `screenshots`: 6.9인치 크기(1320×2868) ko/en × 6화면 중 5장 선택
- [ ] `preview/app-preview.mp4`: UI 테스트가 한 판을 플레이한 녹화를 886×1920, 30초로 변환한 것

## 배포
- [ ] ios-certificates 저장소의 "Provision app secrets" 를 `ai_picture_find` 로 실행
- [ ] Actions > "Release (TestFlight)" 수동 실행 (`fastlane beta`)
      아직 한 번도 돌려 보지 못한 워크플로이므로 첫 실행은 로그를 확인할 것
- [ ] 스토어 문구는 `fastlane/metadata/{ko,en-US}` 에 있다
