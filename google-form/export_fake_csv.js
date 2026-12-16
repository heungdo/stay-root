// fake_responses.gs 와 같은 시드·알고리즘으로 가상 응답 50건을 CSV로 저장 (Windows JScript)
// 실행: cscript //nologo google-form\export_fake_csv.js google-form\fake_responses_50.csv
function imul(a, b) {
  var ah = (a >>> 16) & 0xffff, al = a & 0xffff, bh = (b >>> 16) & 0xffff, bl = b & 0xffff;
  return ((al * bl) + (((ah * bl + al * bh) << 16) >>> 0) | 0);
}
function seededRandom(seed) {
  var t = seed >>> 0;
  return function () {
    t = (t + 0x6D2B79F5) >>> 0;
    var x = imul(t ^ (t >>> 15), 1 | t);
    x ^= x + imul(x ^ (x >>> 7), 61 | x);
    return ((x ^ (x >>> 14)) >>> 0) / 4294967296;
  };
}
var rand = seededRandom(20261215);
function sum(w) { var s = 0; for (var i = 0; i < w.length; i++) s += w[i]; return s; }
function idxOf(a, v) { for (var i = 0; i < a.length; i++) if (a[i] === v) return i; return -1; }
function pick(o, w) {
  var r = rand() * sum(w);
  for (var i = 0; i < o.length; i++) { r -= w[i]; if (r < 0) return o[i]; }
  return o[o.length - 1];
}
function pickSome(o, w, max) {
  var c = [], n = 1 + Math.floor(rand() * max), p = o.slice(0), ww = w.slice(0);
  while (c.length < n && p.length) {
    var x = pick(p, ww), i = idxOf(p, x);
    p.splice(i, 1); ww.splice(i, 1); c.push(x);
  }
  return c;
}
function score(m) {
  var v = Math.round(m + (rand() + rand() + rand() - 1.5) * 1.4);
  return String(Math.max(1, Math.min(5, v)));
}
function maybe(pool, p) { return rand() < p ? pool[Math.floor(rand() * pool.length)] : null; }

var T = {
  q7: ['노을, 쉼, 온기', '조용함, 바다, 흙냄새', '따뜻함, 느림, 제주', '감성, 힐링, 노을', '뿌리, 머묾, 저녁', '고요, 돌담, 석양', '편안함, 자연, 여유'],
  q11: ['침실 조명이 조금 더 따뜻했으면 좋겠어요.', '현무암 소재를 더 많이 보여주면 제주 느낌이 강해질 것 같아요.', '전체적으로 색감이 비슷해서 공간마다 차이가 더 있으면 좋겠어요.', '욕실 이미지가 바다와 연결되는 느낌이 약해요.', '밤 장면이 없어서 저녁 분위기가 궁금해요.', '마당 이미지에 사람이 있으면 쓰임새가 더 잘 보일 것 같아요.'],
  q15: ['가격이 너무 비쌀까 봐 걱정돼요.', '공항에서 거리가 멀면 망설일 것 같아요.', '흐린 날에는 노을을 못 볼 수 있다는 점.', '아이와 함께 가기 좋은지 정보가 없어요.', '후기가 없는 신규 숙소라 망설여져요.', '주변에 식당이나 편의시설이 있는지 궁금해요.'],
  q18: ['숙소를 지은 사람들의 이야기', '노을이 예쁜 시간과 계절 정보', '근처 동네 산책 코스', '제주 재료로 만든 조식 레시피', '팽나무에 얽힌 마을 이야기', '머물다 간 손님들의 하루 기록'],
  q20: ['공간마다 흙·줄기·심연·샘으로 이름을 붙인 점이 신선했어요.', '노을이라는 하나의 장면으로 브랜드를 묶은 점이 좋았어요.', '이미지가 고급스럽고 분위기가 잘 느껴져요.', '페르소나와 하루 타임라인이 구체적이에요.', '숏폼까지 생각한 실행 계획이 좋아요.'],
  q21: ['컨셉 설명이 조금 어려워서 한 문장으로 정리했으면 해요.', '가격대와 수익 구조가 빠져 있어요.', '노을 장면 이미지가 아직 없어요.', '다른 제주 숙소와 무엇이 다른지 비교가 있으면 좋겠어요.', '위치 정보가 구체적이지 않아요.', '상징 나무를 하나로 정했으면 해요.']
};

var header = ['id', 'q1_age', 'q2_jeju_stays', 'q3_priorities', 'q4_name_memorable', 'q4_tagline_mood', 'q4_evokes_jeju',
  'q5_concept_clarity', 'q6_symbol_tree', 'q7_three_words', 'q8_yard', 'q8_living', 'q8_bedroom', 'q8_bath',
  'q9_favorite_space', 'q10_more_scenes', 'q11_visual_feedback', 'q12_companion', 'q13_experiences', 'q14_price',
  'q15_hesitation', 'q16_brand_kit', 'q16_space_images', 'q16_shortform', 'q16_magazine', 'q17_platform',
  'q18_magazine_topic', 'q19_clear_concept', 'q19_differentiated', 'q19_feasible', 'q19_deck_clarity',
  'q20_best', 'q21_fix_first', 'q22_recommend'];
var lines = [header.join(',')];
function cell(v) {
  if (v === null || v === undefined) return '';
  if (v instanceof Array) v = v.join(' | ');
  v = String(v);
  return (/[",\n]/.test(v)) ? '"' + v.replace(/"/g, '""') + '"' : v;
}
for (var n = 0; n < 50; n++) {
  var a = {};
  a[1] = pick(['20대', '30대', '40대', '50대 이상'], [28, 42, 20, 10]);
  a[2] = pick(['없다', '1~2번', '3번 이상', '제주에 살고 있다'], [8, 40, 44, 8]);
  a[3] = pickSome(['풍경·전망', '인테리어·분위기', '가격', '위치·교통', '욕조·스파 같은 부대시설', '후기·평점'], [30, 30, 22, 10, 12, 14], 2);
  a[4] = [score(3.6), score(4.3), score(3.1)];
  a[5] = pick(['바로 이해된다', '설명을 들으면 이해된다', '조금 어렵다', '잘 모르겠다'], [22, 48, 22, 8]);
  a[6] = pick(['팽나무 (제주 마을 어귀의 큰 나무, 현재 기획안)', '소나무 (무드보드 이미지에 나온 나무)', '둘 다 괜찮다'], [46, 26, 28]);
  a[7] = maybe(T.q7, 0.7);
  a[8] = [score(4.0), score(3.8), score(3.7), score(4.4)];
  a[9] = pick(['외관·마당', '거실·주방', '침실', '욕실·스파'], [26, 14, 20, 40]);
  a[10] = pickSome(['노을이 지는 테라스', '바다를 향한 욕조의 노을', '밤의 조명과 별', '아침 식사와 소품 디테일', '숙소 주변 동네와 길'], [36, 30, 18, 14, 12], 3);
  a[11] = maybe(T.q11, 0.45);
  a[12] = pick(['혼자', '연인·배우자', '친구', '가족 (아이 동반)', '부모님과 함께'], [14, 48, 18, 12, 8]);
  a[13] = pickSome(['노을 시간에 맞춘 체크인', '마당에서 보내는 저녁', '바다를 보며 하는 반신욕', '깊은 잠을 위한 조용한 침실', '아침 산책과 조식'], [30, 18, 30, 12, 12], 2);
  a[14] = pick(['15만 원 미만', '15~25만 원', '25~35만 원', '35만 원 이상'], [16, 46, 28, 10]);
  a[15] = maybe(T.q15, 0.55);
  a[16] = [score(3.0), score(4.3), score(4.0), score(3.2)];
  a[17] = pick(['인스타그램 릴스', '유튜브 쇼츠', '틱톡', '거의 보지 않는다'], [52, 28, 8, 12]);
  a[18] = maybe(T.q18, 0.4);
  a[19] = [score(3.5), score(3.6), score(3.4), score(3.8)];
  a[20] = maybe(T.q20, 0.6);
  a[21] = maybe(T.q21, 0.6);
  a[22] = pick(['꼭 추천한다', '추천하는 편이다', '잘 모르겠다', '추천하지 않는다'], [24, 46, 24, 6]);
  var row = [n + 1, a[1], a[2], a[3]].concat(a[4], [a[5], a[6], a[7]], a[8], [a[9], a[10], a[11], a[12], a[13], a[14], a[15]],
    a[16], [a[17], a[18]], a[19], [a[20], a[21], a[22]]);
  var out = [];
  for (var k = 0; k < row.length; k++) out.push(cell(row[k]));
  lines.push(out.join(','));
}
var s = new ActiveXObject('ADODB.Stream');
s.Type = 2; s.Charset = 'utf-8'; s.Open();
s.WriteText(lines.join('\n') + '\n');
s.SaveToFile(WScript.Arguments(0), 2);
s.Close();
WScript.Echo('rows: ' + (lines.length - 1));
