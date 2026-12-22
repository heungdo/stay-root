# CLAUDE.md

## 이 프로젝트는

제주 콘텐츠 AI 부트캠프 과제로 만든 가상 감성숙소 브랜드 **STAY ROOT**("노을이 머무는 집", 제주 한림 협재)이다.
사람들이 제주를 더 기억하고 다시 찾게 만드는 것이 기획 의도다. 사용자와는 한국어로, 쉬운 말로 이야기한다.

한 저장소에 두 가지가 있다. 말이 없으면 STAY ROOT 쪽 작업이다.

| 무엇 | 파일 |
|---|---|
| **STAY ROOT** 숙소 홈페이지 | `stay.html`, 컨시어지 노을지기 `concierge.html` |
| 여행 앱 '오늘, 제주' / 오름 메이트 | `index.html`, `landing.html`, `config.js` |

## 주소

- 홈페이지: https://stay-root.vercel.app (`/`는 `/stay.html`로 간다)
- 발표 슬라이드: https://stay-root.vercel.app/presentation/stay-root-slides.html
- GitHub Pages: https://heungdo.github.io/stay-root/stay.html
- 저장소(공개): https://github.com/heungdo/stay-root

## 참고할 파일

| 알고 싶은 것 | 볼 곳 |
|---|---|
| 지금까지 한 일 | `개발일지.md` |
| 새 대화에서 이어 갈 때 | `continue.md` |
| 가입·로그인·예약, 접근 규칙 | `docs/가입로그인.md`, `supabase/schema.sql`, `supabase/reservations.sql` |
| 노을지기 | `docs/컨시어지구조.md`, `prompts/concierge-prompt.md`, `data/stay-root.json` |
| 카카오맵, 날씨 | `docs/카카오맵연결.md`, `docs/날씨연결.md` |
| 발표 | `presentation/발표대본.md`, `presentation/stay-root-slides.html` |
| 안드로이드 앱 | `android/README.md` |
| 설문과 손님 그룹 | `report.html`, `docs/설문결과.xlsx` |
| 앱의 추천과 AI | `docs/추천규칙.md`, `docs/AI연결구조.md` |

`docs/여행맞춤정보.md`와 `docs/여행취향테스트.md`는 홈페이지에서 뺀 기능의 설명이다.

## 실행과 배포

- 빌드 도구 없이 HTML, CSS, JS만 쓴다. 이 컴퓨터에는 Node.js, Python, FFmpeg가 없다. 스크립트는 PowerShell이다.
- 내 컴퓨터에서 보기: `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/stay-test-server.ps1 -Port 8794` 를 켜고 http://127.0.0.1:8794/ 를 연다.
- `concierge.html`과 `index.html`은 만들어지는 파일이다. `scripts/concierge_template.html`, `scripts/app_template.html`을 고친 뒤 `scripts/build_concierge.ps1`, `scripts/build_app.ps1`을 돌린다. `stay.html`은 직접 고친다.
- Vercel은 `main`에 푸시하면 자동으로 배포된다.
- GitHub Pages는 `gh-pages` 브랜치라서 바뀐 파일을 따로 올려야 한다. 날씨와 관광 정보를 받아 이 브랜치에 넣는 GitHub Actions가 있지만, 아직 `weather.json`과 `tour.json`은 없다 (2026-12-22).
- 발표 문장을 바꾸면 `발표대본.md`, `video/narration.txt`, 음성(`video/make-voice.ps1`), 슬라이드의 `NARR` 목록을 함께 맞춘다.

## 지킬 규칙

- 화면 코드에는 공개용 키만 쓴다. 관리자용 키(`service_role`)는 어디에도 넣지 않는다.
- 다른 사람의 데이터를 읽거나 고칠 수 없게 접근 규칙(RLS)을 지킨다.
- 비밀번호와 인증 번호는 묻지 않는다. 사용자가 직접 입력한다.
- 가입은 아이디와 비밀번호만 받는다. 이름, 전화번호, 이메일은 받지 않는다. 비밀번호는 해시로만 저장한다.
- 서명 키 파일, 비밀번호, `private/`는 GitHub에 올리지 않는다.
- 새 프로그램은 이름, 공식 출처, 이유를 알리고 허락받은 뒤에 설치한다.
- 데이터베이스 표나 기록을 지우는 일은 먼저 확인받는다. 지금은 쓰지 않는 `stay_records`도 그렇다.
- 가짜 데이터에는 '가상'이나 '예시'라고 표시한다. AI로 만든 사진의 ✦ 표시는 지우지 않는다.
- 바깥 CDN 스크립트를 넣지 않는다. 카카오맵만 예외다.
- 앱 쪽 파일(`index.html`, `landing.html`, `config.js`, `scripts/app_template.html`, `supabase/oreum_schema.sql`)은 다른 대화에서 작업한 것이다. 사용자가 앱 작업을 시킬 때만 고친다.
- "제안만", "예시만"이라고 하면 실제 페이지에 적용하지 않고 보여 준 뒤 기다린다.

## 개발일지 규칙

파일을 바꾸거나 배포한 작업이 끝날 때마다, 마무리 답을 하기 전에 `개발일지.md`에 이어서 적는다.

- 오늘 날짜의 `## YYYY-MM-DD · 한 줄 제목` 칸이 있으면 그 안에 덧붙이고, 없으면 파일 **맨 아래에** 새로 만든다.
- 무엇을 바꿨는지, 사용자가 정한 이유, 관련 파일을 짧게 적는다. 배포했으면 어디에 했는지도 적는다.
- 확인하지 못한 것은 "아직 확인하지 못한 것"에 적는다. 확인하지 않은 것을 확인했다고 쓰지 않는다.
- 예전 날짜의 내용은 지우거나 고치지 않는다. 틀린 것을 찾으면 오늘 칸에 바로잡는 내용을 적는다.
- 비밀번호, 키, 이메일 같은 개인정보는 적지 않는다. 저장소가 공개되어 있다.
- 질문에 답만 한 때는 적지 않는다.
- 커밋할 때 `개발일지.md`도 같은 커밋에 넣는다. 커밋과 푸시는 사용자가 말할 때만 한다.
- 남은 일이나 현재 상태가 달라졌으면 `continue.md`도 고친다.
