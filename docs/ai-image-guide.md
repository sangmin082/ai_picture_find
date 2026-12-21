# AI 이미지 제작 가이드

> 현재 `ai/` 에는 공개 데이터셋 DiffusionDB(CC0)에서 고른 95장이 들어 있다.
> 512px의 2022년 Stable Diffusion 결과물이라 비교적 찾기 쉽다. 더 어려운 문제를 만들려면
> 아래 방법으로 직접 생성한 이미지로 바꿔 넣는다.

게임에 필요한 AI 이미지는 카테고리당 10장(동물 7장, 꽃 8장), 모두 95장이다.
사람 그림 3장마다 AI 1장이 필요한데, 검수 뒤 동물은 22장·꽃은 26장만 남았다.
`ai/<카테고리>/` 에 넣고 `python3 scripts/build_rounds.py` 를 돌리면 라운드가 만들어진다.

## 공통 규칙

- **정사각형에 가깝게**, 긴 변 1024px 이상 (앱은 가운데를 정사각형으로 잘라 보여 준다)
- 액자, 벽, 서명, 워터마크, 글자가 들어가면 안 된다. 그림 면만 꽉 차게.
- 같은 카테고리의 사람 그림과 **시대와 재료가 비슷해야** 문제가 된다.
  수집한 그림은 대부분 15~19세기 유럽 유화다. 사진 같거나 디지털 일러스트 같은 결과는 버린다.
- 너무 완벽한 것보다 **찾을 단서가 하나쯤 있는 것**이 좋다. 그 단서를 힌트로 적는다.
- 파일 이름은 자유. jpg, png, webp, heic 을 읽는다.

## 카테고리별 프롬프트 예시

스타일 꼬리말은 공통으로 붙인다:
`oil on canvas, old master painting, visible brushwork, craquelure, museum photograph of the painting surface only, no frame, no text, no signature`

| 폴더 | 프롬프트 앞부분 예시 |
| --- | --- |
| `portrait` | 17th century Dutch half-length portrait of a merchant in a black coat and white ruff, dark background |
| `landscape` | 17th century Dutch landscape with a large oak, a pond and low clouds, tiny figures on a path |
| `still_life` | Dutch still life with a pewter plate, peeled lemon, oysters and a roemer glass on a draped table |
| `animals` | 18th century English painting of a pointer dog standing in a field / 19th century cattle resting by a river |
| `cats` | 18th century oil painting of a tabby cat sitting on a kitchen floor beside a chair, dim interior (고양이는 `animals` 가 아니라 여기에) |
| `flowers` | 17th century Flemish flower piece, tulips, roses and irises in a glass vase on a stone ledge, dark background |
| `seascape` | 17th century Dutch marine, fishing boats in a fresh breeze under a tall grey sky |
| `cityscape` | 18th century Venetian veduta of a canal with palaces and gondolas / 19th century Paris boulevard in winter |
| `interior` | 17th century Dutch domestic interior, a woman reading a letter by a window, tiled floor |
| `horses` | 18th century equestrian portrait of an officer on a bay horse / 19th century cavalry riders on a dusty road |
| `mythology` | 15th century Italian tempera panel of the Madonna and Child with two angels, gold ground |

한 카테고리 안에서도 시대와 화풍을 섞는다(바로크, 로코코, 인상주의 등).
사람 그림 목록은 `content/human/catalog.json` 에서 볼 수 있으니 비슷한 작가·연대를 골라 프롬프트에 쓴다.

## 힌트 쓰기

`ai/hints.json` 에 이미지별로 "왜 AI인지" 한 줄을 적는다. 없으면 카테고리 기본 힌트가 나온다.

```json
{
  "portrait/merchant-01.png": {
    "ko": "왼손 손가락이 여섯 개이고, 옷깃 레이스 무늬가 중간에 녹아 있어요.",
    "en": "Six fingers on the left hand, and the lace pattern melts halfway along the collar."
  },
  "seascape/boats-03.png": "돛대의 밧줄이 허공에서 끊겨 있어요."
}
```

문자열 하나만 쓰면 두 언어에 같은 문장이 쓰인다. 힌트는 화면에서 두 줄을 넘지 않게 40자 안팎으로.

## 확인

```sh
python3 scripts/build_rounds.py        # 경고 없이 "95 rounds" 가 나와야 한다
```

AI 이미지가 10장보다 적은 카테고리는 있는 만큼만 라운드가 만들어진다.
푸시하면 CI가 새 이미지로 스크린샷과 미리보기 영상을 다시 만든다.
