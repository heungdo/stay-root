// AI 연결 설정 — AI에 관한 설정은 이 파일 한 곳에만 둡니다.
// 지금은 '연결 안 함'(mode: 'off')이라서, 결과 화면은 규칙 점수(docs/추천규칙.md)로만 추천합니다.
//
// mode
//   'off'  : 연결 안 함 (기본). AI를 부르지 않고 규칙 추천만 보여 줍니다.
//   'http' : endpoint 주소로 요청을 보냅니다. 형식은 docs/AI연결구조.md 를 보세요.
//   'mock' : 화면 확인용 가짜 답 (시험용). 실제 AI가 아니며, 화면에도 "시험용"이라고 표시합니다.
//
// 주의: 이 파일은 웹에 그대로 공개됩니다. API 키·비밀번호는 절대 여기에 쓰지 마세요.
//       키는 endpoint 뒤쪽 서버(중계 서버)에만 두세요.
window.OLLE_AI = {
  mode: 'off',
  endpoint: '',        // 예: 'https://내-중계-서버.example.com/recommend'
  model: '',           // 중계 서버가 어떤 모델을 쓸지 알려 줄 때만 씁니다 (비워도 됩니다)
  timeoutMs: 15000     // 이 시간 안에 답이 없으면 규칙 추천으로 돌아갑니다
};

// 오름 도우미(챗봇) 연결 설정 — 'off'이면 "오름 도우미" 버튼이 안 보입니다.
//   'http' : endpoint 로 { question, history } 를 보내고 { answer } 를 받습니다. (규칙: prompts/system-prompt.md)
// 이 파일도 웹에 공개되니 키는 쓰지 마세요.
// 가입·로그인 연결 설정 — 'off'이면 가입·로그인 없이 바로 시작합니다. (가입자 정보와 기록은 서버에만 저장돼요)
//   'supabase' : Supabase(jeju-oreum-mate 프로젝트)에 가입·로그인·내 추천 기록을 저장합니다. 표와 접근 규칙: supabase/oreum_schema.sql
//   'http'     : endpoint 뒤쪽 시험용 서버의 JSON 파일을 씁니다. (scripts/chat-test-server.ps1)
// supabaseKey 는 '공개용(publishable)' 키라서 이 파일에 있어도 괜찮아요. 접근 규칙(RLS)이 허락한 것만 할 수 있어요.
// 관리자용 키(service_role, sb_secret_...)는 절대 여기에 쓰지 마세요.
window.OLLE_AUTH = {
  mode: 'off',         // 'supabase'로 바꾸면 켜져요
  endpoint: '',        // 'http' 모드일 때만. 예: '/api'
  supabaseUrl: 'https://qfhtphazdxjfcnppogfd.supabase.co',
  supabaseKey: 'sb_publishable_8lX4zpoYGDykzk1nE1-vgw_JoN_3hKY'
};

window.OLLE_CHAT = {
  mode: 'off',
  endpoint: '',        // 예: '/chat' 또는 'https://내-중계-서버.example.com/chat'
  timeoutMs: 120000    // 이 시간 안에 답이 없으면 "답을 가져오지 못했어요"를 보여 줍니다
};
