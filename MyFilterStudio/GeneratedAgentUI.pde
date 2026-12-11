PImage agentPreviewBefore,agentPreviewAfter;
AgentObservation agentViewObservation;
volatile boolean agentHelpDone=false;

boolean generatedAgentAction(String id){
  if(!id.startsWith("agent_"))return false;
  if(id.equals("agent_start")){if(agentEnabled)stopGeneratedAgent("사용자가 자동 생성을 중지했습니다.");else startGeneratedAgent(false);}
  else if(id.equals("agent_once"))startGeneratedAgent(true);
  else if(id.equals("agent_mode")){stopGeneratedAgent("생성 모드를 변경했습니다. 다시 시작하세요.");agentUseAI=!agentUseAI;}
  else if(id.equals("agent_provider"))openStudioProviderDialog();
  else if(id.equals("agent_key"))openStudioKeyDialog();
  else if(id.equals("agent_key_clear")){stopGeneratedAgent("API 키를 삭제했습니다.");clearStudioApiKey();agentNotice="메모리의 키를 삭제했습니다. 다시 등록하기 전에는 API를 호출하지 않습니다.";}
  else if(id.equals("agent_goal")){
    stopGeneratedAgent("목표 입력 중");dialogOpen=true;
    java.awt.EventQueue.invokeLater(new Runnable(){public void run(){try{agentGoalChoice=javax.swing.JOptionPane.showInputDialog(null,"원하는 색감과 분위기를 적어 주세요.\n예: 차분한 청록 그림자와 따뜻한 하이라이트",agentGoal);}finally{agentGoalDone=true;}}});
  }else if(id.equals("agent_help")){
    stopGeneratedAgent("설정 안내를 확인한 뒤 다시 시작하세요.");dialogOpen=true;
    java.awt.EventQueue.invokeLater(new Runnable(){public void run(){try{javax.swing.JOptionPane.showMessageDialog(null,"GPT · Claude · Gemini 선택\n서비스 버튼에서 선택한 뒤 그 서비스의 API 키를 등록하세요.\n서비스를 바꾸면 이전 키가 삭제됩니다.\n키는 이번 실행의 메모리에만 보관하고 종료하면 삭제합니다.\n소스·파일·환경변수에는 키를 저장하지 않습니다.\n모델: GPT gpt-6.1-terra / Claude claude-haiku-5-5\nGemini gemini-3.8-flash (모델 변경 방법은 README 참고)\n\n반복은 응답 후 8초 간격, 최대 20회이며 API 사용량이 발생합니다.\n사진 파일은 보내지 않고 목표와 색상 통계, 현재 레시피만 보냅니다.\n규칙 데모는 실제 AI가 아닙니다.","AI 생성 연결 안내",javax.swing.JOptionPane.INFORMATION_MESSAGE);}finally{agentHelpDone=true;}}});
  }else if(id.equals("agent_restore") && agentBefore!=null && generatedTargetValid()){
    Edit before=agentBefore.copy();before.faces=currentEdit().faces;stopGeneratedAgent("시작 전 편집값으로 되돌렸습니다.");pushUndoSnapshot(currentEdit());
    if(live)cameraEdit=before;else photos.get(selected).edit=before;filterPage=before.filter/9;changed();
  }
  return true;
}
void drawGeneratedAgentInspector(boolean compact){
  Edit edit=currentEdit();boolean ready=generatedCanStart();
  panel(1064,198,340,62,0xff161e2b);fill(219,227,238);textSize(12);text(fitText(agentGoal,320),1074,211,320,43);
  button("agent_goal","분위기 입력",1064,272,108,32,false,!dialogOpen);
  button("agent_provider",providerShort(studioProvider)+" 선택",1180,272,108,32,true,!dialogOpen);
  button("agent_mode",agentUseAI?"AI 모드":"규칙 데모",1296,272,108,32,!agentUseAI,!dialogOpen);
  button("agent_start",agentEnabled?"반복 생성 중지":"반복 생성 시작",1064,316,164,36,agentEnabled,agentEnabled || ready);
  button("agent_once","한 번 생성",1240,316,164,36,false,!agentEnabled && ready);
  uiText(providerShort(studioProvider)+" · "+agentPhase+" · "+agentSteps+" / "+AGENT_MAX_STEPS,1064,379,14,uiAccent());
  fill(178,195,214);textSize(11);text(agentNotice,1064,390,340,43);
  fill(219,226,237);textSize(12);text(agentThought.isEmpty()?"관찰 → 판단 → 새 필터 적용 → 결과 재관찰":agentThought,1064,439,340,52);
  button("agent_key",studioKeyReady()?"키 변경":"키 등록",1064,500,79,30,studioKeyReady(),!dialogOpen);
  button("agent_key_clear","키 삭제",1151,500,79,30,false,studioKeyReady() && !dialogOpen);
  button("agent_restore","복원",1238,500,79,30,false,agentBefore!=null && generatedTargetValid());
  button("agent_help","안내",1325,500,79,30,false,!dialogOpen);
  if(compact){uiText(studioKeyReady()?"키 등록됨 · 이번 실행에만 사용 · 8초 간격":"키 미등록 · 등록 후 AI 생성 / 규칙 데모 선택",1064,551,10,0xff95a9c2);return;}
  uiText("관찰한 원본 / 현재 결과",1064,568,13,0xffc3cede);
  boolean same=agentBefore!=null && generatedTargetValid();
  drawAgentImage(same?agentPreviewBefore:null,1064,581,164,123);drawAgentImage(same?agentPreviewAfter:null,1240,581,164,123);
  textSize(13);uiText(fitText(edit.generatedRecipe==null?"아직 생성한 필터가 없습니다":edit.generatedRecipe.name+" · "+edit.generatedRecipe.origin,340),1064,729,13,0xffdfd1ff);
  if(same && agentViewObservation!=null)uiText("밝기 "+nf(agentViewObservation.rawLuma,1,1)+" → "+nf(agentViewObservation.outputLuma,1,1)+" / 255",1064,753,11,0xffa9bbd1);
  fill(153,172,195);textSize(10);String history="";for(int i=max(0,agentHistory.size()-2);i<agentHistory.size();i++)history+=agentHistory.get(i)+"\n";text(history,1064,771,340,42);
  uiText("사진 전송 없음 · 8초 간격 · API 사용량 발생",1064,838,10,0xff95a9c2);
}
void drawAgentImage(PImage image,float x,float y,float w,float h){
  panel(x,y,w,h,0xff111925);
  if(image!=null){float s=min((w-8)/image.width,(h-8)/image.height);image(image,x+(w-image.width*s)/2,y+(h-image.height*s)/2,image.width*s,image.height*s);}
  else {fill(112,133,160);textAlign(CENTER,CENTER);textSize(11);text("생성 후 비교",x+w/2,y+h/2);textAlign(LEFT,BASELINE);}
}
