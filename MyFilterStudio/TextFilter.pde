// 문장 → 허용된 색상 설정(JSON) → 검증 → 미리보기 → 적용.
// 오프라인 규칙 모드는 AI가 아니며, AI 연결 모드는 명시적으로 선택했을 때만 API를 호출한다.
boolean textFilterOpen=false,textFilterUseAI=false;
String textFilterPrompt="따뜻한 필름 느낌으로 조금 밝게";
String textFilterStatus="문장 입력 또는 예시 문장을 눌러 원하는 분위기를 알려주세요.";
String[] textFilterExamples={"따뜻한 필름 느낌으로 조금 밝게","차분한 흑백 사진으로","레트로 픽셀아트로, 픽셀 크기 2.5","만화풍으로 선명하게","세피아로, 밝기 12, 대비 1.1, 채도 0.8, 강도 70%"};
int textFilterExample=0;
PImage textFilterSource,textFilterBeforeImage,textFilterAfterImage;
Edit textFilterBefore,textFilterOriginalEdit;
Photo textFilterPhoto;
boolean textFilterWasLive;
FilterSuggestion textFilterSuggestion;
TextFilterTask textFilterTask;
volatile String textFilterInput;
volatile boolean textFilterInputDone=false;

void openTextFilter(){
  if(!editable() || countingDown || boothActive || cropping || captureReview || dialogOpen)return;
  if(live && rawFrame==null){message="웹캠 화면이 준비된 뒤 사용하세요.";return;}
  textFilterWasLive=live;textFilterPhoto=live?null:photos.get(selected);
  textFilterOriginalEdit=currentEdit();textFilterBefore=currentEdit().copy();
  textFilterSource=live?rawFrame.get():textFilterPhoto.original;
  textFilterBeforeImage=renderImage(textFilterSource,textFilterBefore,800,false);
  textFilterAfterImage=null;textFilterSuggestion=null;textFilterTask=null;
  textFilterStatus="문장을 입력하면 적용 전에 추천 결과를 확인할 수 있습니다.";
  activeSlider=null;textFilterOpen=true;
}
void closeTextFilter(){
  textFilterOpen=false;
  if(textFilterTask!=null && textFilterTask.worker!=null)textFilterTask.worker.interrupt();
  textFilterTask=null;textFilterSource=null;textFilterBeforeImage=null;textFilterAfterImage=null;textFilterSuggestion=null;
}
boolean textFilterTargetValid(){
  if(textFilterWasLive)return live && cameraEdit==textFilterOriginalEdit && sameFilterEdit(cameraEdit,textFilterBefore);
  return !live && selected>=0 && selected<photos.size() && photos.get(selected)==textFilterPhoto && textFilterPhoto.edit==textFilterOriginalEdit && sameFilterEdit(textFilterPhoto.edit,textFilterBefore);
}
boolean sameFilterEdit(Edit a,Edit b){
  return sameGeneratedRecipe(a.generatedRecipe,b.generatedRecipe) && a.sticker==b.sticker && a.stickerScale==b.stickerScale && a.exposureImage==b.exposureImage && a.exposureMode==b.exposureMode && a.exposureOpacity==b.exposureOpacity && a.exposureCover==b.exposureCover && a.seed==b.seed && a.dateStamp==b.dateStamp && a.filter==b.filter && a.brightness==b.brightness && a.contrast==b.contrast && a.saturation==b.saturation && a.strength==b.strength && a.pixel==b.pixel && a.turns==b.turns && a.flip==b.flip && a.cx==b.cx && a.cy==b.cy && a.cw==b.cw && a.ch==b.ch;
}
void textFilterAction(String id){
  if(id.equals("text_close")){closeTextFilter();return;}
  if(id.equals("text_apply")){
    if(textFilterSuggestion==null || textFilterAfterImage==null || textFilterTask!=null || !textFilterTargetValid()){textFilterStatus="적용 대상이 바뀌었거나 추천이 없습니다. 창을 닫고 다시 열어 주세요.";return;}
    pushUndoSnapshot(currentEdit());
    Edit settings=textFilterSuggestion.settings.copy();settings.faces=currentEdit().faces;
    if(textFilterWasLive)cameraEdit=settings;else textFilterPhoto.edit=settings;
    closeTextFilter();changed();message="문장으로 설정한 필터를 적용했습니다. 슬라이더로 계속 조절할 수 있습니다.";return;
  }
  if(textFilterTask!=null || dialogOpen)return;
  if(id.equals("text_mode")){
    textFilterUseAI=!textFilterUseAI;textFilterSuggestion=null;textFilterAfterImage=null;
    textFilterStatus=textFilterUseAI?"AI 연결: 입력 문장과 색상 설정만 전송합니다. AI 생성 탭에서 이번 실행의 키를 등록하세요.":"오프라인 규칙: 인터넷/API 없이 동작하며 AI 모델을 호출하지 않습니다.";
  }else if(id.equals("text_example")){
    textFilterPrompt=textFilterExamples[textFilterExample];textFilterExample=(textFilterExample+1)%textFilterExamples.length;requestTextFilter();
  }else if(id.equals("text_request"))requestTextFilter();
  else if(id.equals("text_input")){
    dialogOpen=true;
    javax.swing.SwingUtilities.invokeLater(new Runnable(){public void run(){
      try{Object answer=javax.swing.JOptionPane.showInputDialog(null,"원하는 분위기를 한국어로 입력하세요.\n예: 따뜻한 필름 느낌으로 조금 밝게","문장으로 필터 설정",javax.swing.JOptionPane.QUESTION_MESSAGE,null,null,textFilterPrompt);textFilterInput=answer==null?null:answer.toString();}
      catch(Exception ex){textFilterInput=null;}
      textFilterInputDone=true;
    }});
  }
}
void acceptTextFilterInput(String value){
  if(value==null){textFilterStatus="문장 입력을 취소했습니다.";return;}
  String prompt=value.trim();
  if(prompt.length()==0){textFilterStatus="원하는 분위기를 한 문장으로 입력해 주세요.";return;}
  if(prompt.length()>500){textFilterStatus="문장은 500자 이내로 입력해 주세요.";return;}
  textFilterPrompt=prompt;requestTextFilter();
}
void requestTextFilter(){
  if(textFilterTask!=null || !textFilterOpen)return;
  if(!textFilterTargetValid()){textFilterStatus="편집 대상이 바뀌었습니다. 창을 닫고 다시 열어 주세요.";return;}
  if(textFilterPrompt.trim().isEmpty() || textFilterPrompt.length()>500){textFilterStatus="문장은 1~500자로 입력해 주세요.";return;}
  textFilterSuggestion=null;textFilterAfterImage=null;
  textFilterTask=new TextFilterTask(textFilterPrompt,textFilterBefore.copy(),textFilterSource,textFilterUseAI);
  textFilterTask.worker=new Thread(textFilterTask,"Studio-text-filter");textFilterTask.worker.setDaemon(true);
  textFilterStatus=textFilterUseAI?"AI가 설정을 추천하고 있습니다…":"문장의 키워드를 해석하고 미리보기를 만드는 중입니다…";
  textFilterTask.worker.start();
}
void pollTextFilter(){
  if(textFilterInputDone){textFilterInputDone=false;dialogOpen=false;if(textFilterOpen)acceptTextFilterInput(textFilterInput);}
  if(!textFilterOpen || textFilterTask==null || !textFilterTask.done)return;
  TextFilterTask task=textFilterTask;textFilterTask=null;
  if(task.error!=null){textFilterStatus=task.error;return;}
  if(!textFilterTargetValid()){textFilterStatus="편집 대상이 바뀌어 추천을 폐기했습니다. 다시 열어 주세요.";return;}
  textFilterSuggestion=task.suggestion;textFilterAfterImage=task.image;
  textFilterStatus=(task.ai?"AI 추천: ":"오프라인 규칙 추천: ")+task.suggestion.explanation;
}
void drawTextFilter(){
  buttons.clear();sliders.clear();knobs.clear();noStroke();fill(0,190);rect(0,0,1200,900);
  fill(25,32,45);rect(140,90,920,730,14);
  fill(236);textSize(22);text("문장으로 필터 설정",168,130);
  fill(149,174,193);textSize(12);text("추천을 먼저 확인하고 적용하세요. 회전·반전·자르기는 유지됩니다.",168,151);
  fill(14,20,30);rect(168,168,864,56,7);fill(222);textSize(14);text(textFilterPrompt,182,180,836,40);
  boolean busy=textFilterTask!=null || dialogOpen;
  button("text_mode",textFilterUseAI?"AI 연결 모드":"오프라인 규칙 (AI 아님)",168,236,194,32,textFilterUseAI,!busy);
  button("text_input","문장 입력",372,236,118,32,false,!busy);
  button("text_example","예시 문장",500,236,118,32,false,!busy);
  button("text_request",busy?"추천 중…":"추천 받기",628,236,132,32,false,!busy);
  fill(143,166,184);textSize(11);text(textFilterUseAI?"텍스트만 전송 · 사진 전송 없음":"키워드/수치 해석 · 인터넷 불필요",774,257);
  fill(196);textSize(13);text("현재 설정",168,294);text("추천 결과",624,294);
  drawTextFilterImage(textFilterBeforeImage,168,306,408,298);
  drawTextFilterImage(textFilterAfterImage,624,306,408,298);
  fill(169,192,210);textSize(12);text(filterSettingLabel(textFilterBefore),168,620,408,45);
  if(textFilterSuggestion!=null)text(filterSettingLabel(textFilterSuggestion.settings),624,620,408,45);
  fill(193,216,223);textSize(13);text(textFilterStatus,168,674,864,46);
  button("text_close","취소 / 닫기",168,738,150,36,false,!dialogOpen);
  button("text_apply","이 설정 적용",856,738,176,36,false,!busy && textFilterSuggestion!=null && textFilterTargetValid());
  fill(136,157,175);textSize(11);text(textFilterWasLive?"웹캠은 창을 열 때의 프레임으로 비교합니다. 적용 후 실시간 화면에도 반영됩니다.":"원본은 보존됩니다. 취소하면 편집값을 변경하지 않습니다.",168,800);
}
void drawTextFilterImage(PImage img,float x,float y,float w,float h){
  fill(9,13,20);rect(x,y,w,h,8);
  if(img==null){fill(125,146,168);textAlign(CENTER,CENTER);textSize(14);text("문장을 입력하고 추천 받기를 누르세요",x+w/2,y+h/2);textAlign(LEFT,BASELINE);return;}
  float scale=min((w-16)/img.width,(h-16)/img.height);image(img,x+(w-img.width*scale)/2,y+(h-img.height*scale)/2,img.width*scale,img.height*scale);
}
String filterSettingLabel(Edit e){return filterNames[e.filter]+" · 밝기 "+round(e.brightness)+" · 대비 "+nf(e.contrast,1,2)+"\n채도 "+nf(e.saturation,1,2)+" · 강도 "+round(e.strength*100)+"% · 픽셀 "+nf(e.pixel,1,1);}

class FilterSuggestion{
  final Edit settings;final String explanation;
  FilterSuggestion(Edit e,String reason){settings=e;explanation=reason;}
}
class TextFilterTask implements Runnable{
  final String prompt;final Edit before;final PImage source;final boolean ai;
  volatile boolean done=false;volatile String error;FilterSuggestion suggestion;PImage image;Thread worker;
  TextFilterTask(String text,Edit e,PImage src,boolean useAI){prompt=text;before=e;source=src;ai=useAI;}
  public void run(){
    try{
      String json=ai?callFilterAI(prompt,before):localFilterJSON(prompt,before);
      suggestion=decodeFilterSuggestion(json,before);
      if(Thread.currentThread().isInterrupted())return;
      image=renderImage(source,suggestion.settings,800,false);
    }catch(Exception ex){error="추천 실패: "+ex.getMessage();}
    finally{done=true;}
  }
}
