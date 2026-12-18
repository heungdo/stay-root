# STAY ROOT 안드로이드 앱

배포된 홈페이지 **https://stay-root.vercel.app/stay.html** 를 그대로 앱 화면(WebView)으로 보여 주는 앱이에요.
가입·로그인·내 추천 기록은 홈페이지와 **같은 Supabase 서버·DB**를 쓰기 때문에, 앱에서 남긴 기록이 홈페이지에서도 보여요.
홈페이지를 고쳐 다시 배포하면 앱은 다시 만들지 않아도 바로 바뀐 화면을 보여 줘요.

| 항목 | 값 |
|---|---|
| 앱 이름 | STAY ROOT |
| 아이콘 | 로고의 나무 그림 (`scripts/make_android_icons.ps1`로 다시 만들 수 있어요) |
| 패키지 이름 | `io.github.heungdo.stayroot` |
| 지원 | 안드로이드 7.0 이상 |
| 앱 안에서 여는 주소 | `stay-root.vercel.app` 만. 카카오맵 등 다른 주소는 휴대폰 브라우저·지도 앱으로 열어요 |
| 뒤로 가기 | 노을지기 창이 열려 있으면 닫기 → 이전 화면 → 앱 닫기 |
| 인터넷이 끊기면 | "인터넷에 연결되지 않았어요" 안내와 [다시 시도] 버튼 |

## 내려받기

![STAY ROOT 앱 받기 QR코드](../docs/stay-root-app-qr.png)

- 주소: https://github.com/heungdo/stay-root/releases/latest/download/stay-root.apk (늘 가장 최근 버전, 로그인 없이 받아요)
- 버전별 목록: https://github.com/heungdo/stay-root/releases
- QR코드 다시 만들기: `powershell -NoProfile -ExecutionPolicy Bypass -File scripts\make_app_qr.ps1` (바깥 라이브러리 없이 `scripts/QrMini.cs`로 그려요)
- 새 버전을 올릴 때도 파일 이름을 `stay-root.apk`로 하면 QR코드는 그대로 써요.

## APK 만들기 (GitHub가 자동으로)

내 컴퓨터에는 Java·안드로이드 SDK가 없어도 돼요. GitHub Actions가 만들어 줘요.

1. `android/` 폴더를 고쳐 main에 올리면 저절로 시작해요. 또는 GitHub 저장소 → **Actions** → **안드로이드 앱(APK) 만들기** → **Run workflow**.
2. 3~5분 뒤 실행 화면 맨 아래 **Artifacts** 의 `stay-root-apk` 를 내려받아 압축을 풀면 `.apk` 가 있어요.
3. 휴대폰으로 옮겨 열고, "출처를 알 수 없는 앱 설치"를 허용하면 설치돼요.

## 서명 키 (정식 서명)

Secrets에 서명 키가 없으면 **연습용(디버그) 서명**으로 만들어요. 설치·사용은 똑같이 되지만, 정식으로 나눠 줄 때는 내 서명 키로 만드는 게 좋아요.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File android\make-signing-key.ps1 -Upload
```

- 비밀번호는 실행한 사람이 직접 입력해요 (화면에 안 보여요).
- 키 파일은 저장소 **밖** `%USERPROFILE%\stay-root-signing\stay-root-release.p12` 에 만들어요.
- `-Upload` 를 붙이면 키 파일과 비밀번호를 GitHub 저장소의 **Secrets**(암호화된 비밀 칸)에 넣어요. 코드·커밋에는 들어가지 않고, 다른 사람이 Secrets 값을 볼 수도 없어요. Actions가 서명할 때만 잠깐 꺼냈다가 지워요.
- `.gitignore` 에 `*.p12 *.jks *.keystore *.pfx keystore.properties *.apk` 를 넣어 실수로도 올라가지 않게 했어요.
- **키 파일과 비밀번호를 잃어버리면 이미 설치한 앱을 업데이트할 수 없어요.** 따로 안전하게 보관하세요.
