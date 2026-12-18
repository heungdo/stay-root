# AI 연결 구조

결과 화면에 "AI 추천 받기" 자리를 만들었습니다. **지금은 연결 안 함(`mode: 'off'`)** 이라서 버튼은 눌리지 않고, 규칙 점수 결과만 보입니다.

## 1. 파일과 역할

```
 ┌──────────────────────────── 사람이 고치는 파일 ────────────────────────────┐
 │                                                                            │
 │  config.js                 AI 연결 설정 (켜고 끄기·주소·제한 시간)  ← 설정은 여기 한 곳 │
 │  prompts/recommend-prompt.md  AI에게 매번 똑같이 보내는 고정 지시                 │
 │  data/oreums.json          오름 24곳 데이터 (AI가 고를 수 있는 범위의 전부)      │
 │  docs/추천규칙.md          규칙 추천의 점수표 (AI가 안 될 때 쓰는 대체 추천)      │
 │                                                                            │
 └───────────────┬─────────────────────────────────────────────┬──────────────┘
                 │ scripts/build_app.ps1 로 합쳐요               │ 그대로 둠
                 ▼                                             ▼
        index.html (앱 하나)                                config.js (index.html 옆에 둠)
         ├─ 오름 데이터   ← oreums.json
         ├─ 고정 지시     ← recommend-prompt.md ("---" 아래 글만)
         └─ 화면·규칙추천·AI 부르는 코드 ← scripts/app_template.html
```

- `config.js`는 합치지 않고 `index.html` 옆에 둡니다. 설정만 바꿀 때 앱을 다시 만들 필요가 없습니다.
- `recommend-prompt.md`를 고치면 `scripts/build_app.ps1`을 다시 실행해야 앱에 반영됩니다.

## 2. 요청과 답이 오가는 순서

```
 [사용자]            [앱 (브라우저)]                      [중계 서버]            [AI]
    │  취향 4문항 답     │                                    │                   │
    ├──────────────────▶│  규칙 추천 3곳을 먼저 보여 줌        │                   │
    │                   │                                    │                   │
    │  "AI 추천 받기"    │  ① 요청 만들기                      │                   │
    ├──────────────────▶│  ② config.js mode 확인              │                   │
    │                   │     off ─▶ 여기서 끝 (규칙 결과 유지)  │                   │
    │                   │     http ─ POST /endpoint ─────────▶│ 키 붙여서 전달 ───▶│
    │                   │                                    │◀──────── 답 ───────│
    │                   │◀────────── JSON 답 ─────────────────│                   │
    │                   │  ③ 답 검사 (3곳? 목록 안의 id? 이유?)  │                   │
    │                   │     통과 ─▶ AI 카드 3장 + 코스 설명     │                   │
    │                   │     실패 ─▶ 규칙 결과 그대로 + 안내 문구 │                   │
    │◀──────────────────│                                    │                   │
```

**AI가 실패하는 경우** (모두 같은 처리: 규칙 추천을 그대로 보여 주고 "AI가 지금은 답하지 못해요" 안내)
연결 안 함 · 주소 없음 · 서버 오류 · 제한 시간 초과 · JSON이 아님 · 3곳이 아님 · 목록에 없는 오름 · 같은 오름 중복 · 이유나 코스 설명이 비어 있음 · AI가 `error`로 답함

## 3. 요청 형식 (앱 → 중계 서버)

`POST {endpoint}` · `Content-Type: application/json`

```json
{
  "schemaVersion": 1,
  "model": "config.js의 model (비어 있으면 생략)",
  "systemPrompt": "prompts/recommend-prompt.md 의 고정 지시",
  "preferences": {
    "companion": "solo | couple | kids | parents | friends",
    "walk": "short | mid | long",
    "time": "short | half | full",
    "view": "reed | sky | sea | forest",
    "day": "첫째 날 | 둘째 날 | 셋째 날 | 넷째 날",
    "scene": "arrive | rain | sunset | east | last"
  },
  "visitedIds": ["이미 가 본 오름 id"],
  "oreums": [
    {
      "id": "saebyeol-oreum", "name": "새별오름", "region": "서", "difficulty": "쉬움",
      "summitMinutes": { "min": 20, "max": 30 },
      "companions": ["커플", "친구", "혼자"], "tags": ["억새", "노을"],
      "rainyOk": false, "oneLine": "한 줄 소개",
      "verify": ["field: 확인 필요 이유"]
    }
  ]
}
```

- `oreums`에는 **가 본 곳을 뺀 오름 데이터**가 모두 들어갑니다. AI는 이 안에서만 고릅니다.
- 이야기(`story`)와 메모(`notes`)는 보내지 않습니다. 길고, 사실이 아닌 이야기도 섞여 있기 때문입니다.

## 4. 답 형식 (중계 서버 → 앱)

```json
{
  "recommendations": [
    { "id": "오름 id", "title": "제목 한 줄", "reason": "이유 두 문장", "tip": "꿀팁 한 줄" },
    { "id": "오름 id", "title": "...", "reason": "...", "tip": "..." },
    { "id": "오름 id", "title": "...", "reason": "...", "tip": "..." }
  ],
  "course": "출발 → 오름 → 근처 들를 곳 순서의 코스 설명 (3문장 이내)"
}
```

- `reason`만 꼭 있어야 합니다. `title`과 `tip`은 없어도 되고, 있으면 카드에 제목 줄과 "꿀팁" 칸으로 보입니다.

- 정확히 3곳, `id`는 요청의 `oreums[].id` 값이어야 하고 겹치면 안 됩니다.
- 못 고를 때는 `{ "error": "이유" }` 만 보냅니다. 앱은 규칙 추천으로 돌아갑니다.

## 5. config.js 설정값

| 값 | 의미 | 지금 |
|---|---|---|
| `mode` | `off` 연결 안 함 · `http` 중계 서버로 보냄 · `mock` 화면 확인용 가짜 답("시험용" 표시) | `off` |
| `endpoint` | 중계 서버 주소 | 비어 있음 |
| `model` | 중계 서버에 알려 줄 모델 이름(선택) | 비어 있음 |
| `timeoutMs` | 이 시간 안에 답이 없으면 규칙 추천으로 | 15000 |

## 6. 연결할 때 지켜야 할 것

- **API 키는 `config.js`에 넣지 않습니다.** 이 파일은 웹에 그대로 공개됩니다. 키는 중계 서버에만 둡니다.
- 웹(GitHub Pages)에 올릴 때는 `config.js`도 `index.html`과 같은 폴더에 함께 올려야 합니다. 없으면 자동으로 "연결 안 함"이 됩니다.
- AI가 `oreums` 밖의 오름을 말해도 앱이 걸러 냅니다. 그래도 `recommend-prompt.md`에 "목록 안에서만"이라고 적어 둔 것은 지켜야 합니다.
- 오름 데이터의 `verify`(확인 필요) 항목은 AI에게도 보냅니다. AI가 단정하지 않도록 프롬프트에 적어 두었습니다.
- 점수 규칙(`docs/추천규칙.md`)은 AI를 켜도 계속 씁니다. 대체 추천이자 비교 기준입니다.
