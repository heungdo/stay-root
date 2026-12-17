// STAY ROOT AI 컨시어지 연결 설정 — 컨시어지(concierge.html)의 AI 설정은 이 파일 한 곳에만 둡니다.
// 지금은 '연결 안 함'(mode: 'off')이라서, 컨시어지는 data/stay-root.json의 기본 안내(자주 묻는 질문·규칙 추천)로만 답합니다.
//
// mode
//   'off'  : 연결 안 함 (기본). AI를 부르지 않습니다.
//   'http' : endpoint 주소로 요청을 보냅니다. 형식은 docs/컨시어지구조.md 를 보세요.
//
// 주의: 이 파일은 웹에 그대로 공개됩니다. API 키·비밀번호는 절대 여기에 쓰지 마세요.
//       키는 endpoint 뒤쪽 서버(중계 서버)에만 두세요.
window.STAY_ROOT_AI = {
  mode: 'off',
  endpoint: '',        // 예: 'https://내-중계-서버.example.com/concierge'
  model: '',           // 중계 서버에 알려 줄 모델 이름 (비워도 됩니다)
  timeoutMs: 20000     // 이 시간 안에 답이 없으면 기본 안내로 돌아갑니다
};
