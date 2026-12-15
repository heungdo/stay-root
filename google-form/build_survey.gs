/**
 * STAY ROOT 기획서 보완 설문지 (22문항) 를 구글폼에 만드는 스크립트
 * 사용법: script.new 에서 이 코드 붙여넣기 → buildSurvey 실행
 * 주의: 실행하면 폼에 있던 기존 문항을 모두 지우고 새로 만듭니다.
 */
var FORM_ID = '11417yvH8Y1kililkEsTjSIOm580k4q4bkWWHRW4ADhw';

function buildSurvey() {
  var form = FormApp.openById(FORM_ID);

  // 기존 문항 삭제
  form.getItems().forEach(function (item) { form.deleteItem(item); });

  form.setTitle('STAY ROOT 기획서 보완 설문지')
    .setDescription(
      '제주 감성숙소 브랜드 STAY ROOT (노을이 머무는 집) 기획서를 더 좋게 다듬기 위한 설문입니다.\n' +
      '문항은 22개이고, 응답에는 5~7분 정도 걸립니다.\n' +
      '점수 문항은 1(전혀 아니다) ~ 5(매우 그렇다)로 골라 주세요. 응답은 기획서 수정에만 사용합니다.')
    .setCollectEmail(false)
    .setProgressBar(true)
    .setConfirmationMessage('응답해 주셔서 감사합니다.');

  var SCORE = ['1', '2', '3', '4', '5'];

  function choice(title, options, required) {
    form.addMultipleChoiceItem().setTitle(title).setChoiceValues(options).setRequired(required !== false);
  }
  function checks(title, options, max, other) {
    var item = form.addCheckboxItem().setTitle(title).setChoiceValues(options).setRequired(true);
    if (other) item.showOtherOption(true);
    if (max) {
      item.setValidation(FormApp.createCheckboxValidation()
        .setHelpText('최대 ' + max + '개까지 고를 수 있어요.')
        .requireSelectAtMost(max).build());
    }
  }
  function grid(title, rows) {
    form.addGridItem().setTitle(title).setHelpText('1 = 전혀 아니다, 5 = 매우 그렇다')
      .setRows(rows).setColumns(SCORE).setRequired(true);
  }
  function text(title, help) {
    var item = form.addParagraphTextItem().setTitle(title).setRequired(false);
    if (help) item.setHelpText(help);
  }
  function section(title, desc) {
    form.addPageBreakItem().setTitle(title).setHelpText(desc);
  }

  // A. 응답자 정보
  form.addSectionHeaderItem().setTitle('A. 응답자 정보')
    .setHelpText('응답자가 STAY ROOT의 타깃과 얼마나 가까운지 보기 위한 문항입니다.');
  choice('Q1. 연령대를 골라 주세요.', ['20대', '30대', '40대', '50대 이상']);
  choice('Q2. 제주에서 숙박한 경험이 있나요?', ['없다', '1~2번', '3번 이상', '제주에 살고 있다']);
  checks('Q3. 숙소를 고를 때 가장 중요하게 보는 것은 무엇인가요? (최대 2개)',
    ['풍경·전망', '인테리어·분위기', '가격', '위치·교통', '욕조·스파 같은 부대시설', '후기·평점'], 2);

  // B. 브랜드·컨셉
  section('B. 브랜드·컨셉',
    "STAY ROOT는 '뿌리'를 주제로 마당(흙), 거실(줄기), 침실(심연), 욕실(샘)을 잇고, 하루의 정점을 노을에 둡니다.");
  grid('Q4. 이름과 메시지에 대한 인상을 점수로 매겨 주세요.', [
    "'STAY ROOT'라는 이름이 기억에 남는다",
    "'노을이 머무는 집'이 숙소의 분위기를 잘 전한다",
    '이름만 듣고 제주 숙소라는 것이 떠오른다']);
  choice('Q5. 흙·줄기·심연·샘으로 공간을 나눈 컨셉이 이해되나요?',
    ['바로 이해된다', '설명을 들으면 이해된다', '조금 어렵다', '잘 모르겠다']);
  form.addMultipleChoiceItem().setTitle('Q6. 숙소의 상징 나무로 어떤 것이 더 어울리나요?')
    .setChoiceValues(['팽나무 (제주 마을 어귀의 큰 나무, 현재 기획안)',
      '소나무 (무드보드 이미지에 나온 나무)', '둘 다 괜찮다'])
    .showOtherOption(true).setRequired(true);
  form.addTextItem().setTitle('Q7. STAY ROOT를 세 단어로 표현한다면?').setRequired(false);

  // C. 공간 이미지·무드보드
  section('C. 공간 이미지·무드보드',
    '기획서 7장의 AI 생성 이미지 4컷(마당, 거실, 침실, 욕실)을 보고 답해 주세요.');
  grid("Q8. 공간별 이미지가 '머물고 싶다'는 느낌을 주나요?", [
    '외관·마당 (흙)', '거실·주방 (줄기)', '침실 (심연)', '욕실·스파 (샘)']);
  choice('Q9. 가장 머물고 싶은 공간은 어디인가요?', ['외관·마당', '거실·주방', '침실', '욕실·스파']);
  checks('Q10. 이미지로 더 보고 싶은 장면을 골라 주세요. (여러 개 선택)',
    ['노을이 지는 테라스', '바다를 향한 욕조의 노을', '밤의 조명과 별', '아침 식사와 소품 디테일', '숙소 주변 동네와 길'], 0, true);
  text('Q11. 색감, 소재, 조명 가운데 바꾸면 좋을 점이 있다면 적어 주세요.');

  // D. 타깃·페르소나와 숙박 경험
  section('D. 타깃·페르소나와 숙박 경험',
    '기획서의 페르소나와 하루 타임라인이 실제 손님의 기대와 맞는지 확인하는 문항입니다.');
  choice('Q12. STAY ROOT에 간다면 누구와 함께 가고 싶나요?',
    ['혼자', '연인·배우자', '친구', '가족 (아이 동반)', '부모님과 함께']);
  checks('Q13. 가장 기대되는 경험을 골라 주세요. (최대 2개)',
    ['노을 시간에 맞춘 체크인', '마당에서 보내는 저녁', '바다를 보며 하는 반신욕', '깊은 잠을 위한 조용한 침실', '아침 산책과 조식'], 2);
  choice('Q14. 이런 숙소라면 1박에 어느 정도까지 낼 수 있나요? (2인 기준)',
    ['15만 원 미만', '15~25만 원', '25~35만 원', '35만 원 이상']);
  text('Q15. 예약을 망설이게 만들 만한 점이 있다면 무엇인가요?');

  // E. 결과물
  section('E. 결과물',
    '기획서가 약속하는 결과물은 브랜드 키트, 공간 이미지, 노을 숏폼 영상(15초), 감성 매거진 1호 네 가지입니다.');
  grid('Q16. 결과물마다 예약 결정에 얼마나 도움이 될지 점수를 매겨 주세요.', [
    '브랜드 키트 (로고·컬러·서체)', '공간 이미지', '노을 숏폼 영상 (15초)', '감성 매거진 1호']);
  choice('Q17. 숏폼 영상을 주로 어디서 보나요?', ['인스타그램 릴스', '유튜브 쇼츠', '틱톡', '거의 보지 않는다']);
  text('Q18. 감성 매거진 1호에서 읽고 싶은 이야기가 있다면 적어 주세요.');

  // F. 종합 평가와 자유 의견
  section('F. 종합 평가와 자유 의견', '기획서 전체를 두고 답해 주세요. 점수가 낮은 항목부터 먼저 고칩니다.');
  grid('Q19. 기획서를 항목별로 평가해 주세요.', [
    '컨셉이 명확하다', '다른 제주 숙소와 차별화된다', '실제로 만들 수 있을 것 같다', '발표 자료만 보고도 이해된다']);
  text('Q20. 기획서에서 가장 좋았던 점은 무엇인가요?');
  text('Q21. 가장 먼저 고쳤으면 하는 점은 무엇인가요?');
  choice('Q22. STAY ROOT가 실제로 문을 연다면 지인에게 추천하겠습니까?',
    ['꼭 추천한다', '추천하는 편이다', '잘 모르겠다', '추천하지 않는다']);

  Logger.log('완료: 문항 ' + form.getItems().length + '개');
  Logger.log('응답 링크: ' + form.getPublishedUrl());
}
