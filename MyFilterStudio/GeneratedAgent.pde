// 목표 → 색상 통계 관찰 → AI의 도구 선택 → 새 레시피 적용 → 결과 재관찰.
// 네트워크는 작업 스레드, Edit 변경은 draw 스레드에서만 수행한다.
boolean agentEnabled=false,agentUseAI=true,agentOnce=false,agentWasLive=false;
final int AGENT_MAX_STEPS=20;
final long AGENT_INTERVAL=8000;
int agentSteps=0;long agentEpoch=0,agentNextAt=0,agentCameraEpoch;
String agentGoal="부드러운 파스텔 색감, 밝기는 적당하게, 자연스러운 피부색";
String agentPhase="대기",agentNotice="분위기를 입력하고 반복 생성을 시작하세요.",agentThought="";
Photo agentTarget;
Edit agentExpected,agentBefore;
AgentObservation agentObservation;
AgentTask agentTask;
Thread agentWorker;
ArrayList<String> agentHistory=new ArrayList<String>();
volatile boolean agentGoalDone=false;
volatile String agentGoalChoice;

class AgentObservation{
  final JSONObject data;final float rawLuma,rawR,rawG,rawB,outputLuma;
  AgentObservation(JSONObject j,float l,float r,float g,float b,float out){data=j;rawLuma=l;rawR=r;rawG=g;rawB=b;outputLuma=out;}
}
JSONObject imageColorStats(PImage image){
  image.loadPixels();double r=0,g=0,b=0,l=0,sq=0;int n=0,dark=0,bright=0;
  for(int c:image.pixels){if((c>>>24)<16)continue;float y=luma(c);r+=(c>>16)&255;g+=(c>>8)&255;b+=c&255;l+=y;sq+=y*y;n++;if(y<35)dark++;if(y>225)bright++;}
  int count=max(1,n);JSONObject j=new JSONObject();j.setFloat("r",(float)(r/count));j.setFloat("g",(float)(g/count));j.setFloat("b",(float)(b/count));j.setFloat("luma",(float)(l/count));j.setFloat("contrast_sd",(float)Math.sqrt(Math.max(0,sq/count-(l/count)*(l/count))));j.setFloat("dark_fraction",dark/(float)count);j.setFloat("bright_fraction",bright/(float)count);return j;
}
AgentObservation observeGeneratedTarget(){
  PImage src=agentWasLive?rawFrame:agentTarget.original;
  Edit neutral=currentEdit().copy();neutral.filter=0;neutral.brightness=0;neutral.contrast=1;neutral.saturation=1;neutral.dateStamp=false;neutral.sticker=0;neutral.exposureImage=null;
  agentPreviewBefore=renderImage(src,neutral,96,false);agentPreviewAfter=renderImage(src,currentEdit(),96,false);
  JSONObject raw=imageColorStats(agentPreviewBefore);
  JSONObject out=imageColorStats(agentPreviewAfter);
  JSONObject data=new JSONObject();data.setJSONObject("original",raw);data.setJSONObject("result",out);
  if(agentObservation!=null)data.setFloat("previous_result_luma",agentObservation.outputLuma);
  agentViewObservation=new AgentObservation(data,raw.getFloat("luma"),raw.getFloat("r"),raw.getFloat("g"),raw.getFloat("b"),out.getFloat("luma"));return agentViewObservation;
}
boolean generatedTargetValid(){
  if(!editable() || collageMode>0)return false;
  return agentWasLive?live && uiMode==1 && rawFrame!=null && faceEpoch==agentCameraEpoch:!live && uiMode==0 && selected>=0 && photos.get(selected)==agentTarget;
}
boolean generatedCanStart(){return !captureReview && !textFilterOpen && !dialogOpen && !countingDown && !boothActive && !cropping && (uiMode==0 && selected>=0 && !live || uiMode==1 && live && rawFrame!=null);}
void agentLog(String line){agentHistory.add(line);while(agentHistory.size()>6)agentHistory.remove(0);}
void stopGeneratedAgent(String reason){
  agentEnabled=false;agentEpoch++;
  if(agentTask!=null && agentTask.worker!=null)agentTask.worker.interrupt();agentTask=null;
  agentPhase="중지";agentNotice=reason;
}
void startGeneratedAgent(boolean once){
  finishUISlider();
  if(!generatedCanStart()){agentNotice="사진을 선택하거나 웹캠 화면을 준비하세요.";return;}
  if(agentWorker!=null && agentWorker.isAlive()){agentNotice="이전 AI 작업을 정리하고 있습니다. 잠시 후 다시 시작하세요.";return;}
  if(agentUseAI && !studioKeyReady()){agentPhase="키 등록 필요";agentNotice="이번 실행에 사용할 API 키를 등록하세요.";openStudioKeyDialog();return;}
  agentEpoch++;agentEnabled=true;agentOnce=once;agentWasLive=live;agentTarget=live?null:photos.get(selected);agentCameraEpoch=faceEpoch;
  agentBefore=currentEdit().copy();agentExpected=currentEdit().copy();agentObservation=null;agentSteps=0;agentNextAt=videoNow();agentHistory.clear();agentThought="";agentPhase="관찰";agentNotice=agentUseAI?providerName(studioProvider)+"가 새 레시피를 생성합니다. 자동 적용 · 8초 간격 · 최대 20회 API 사용":"규칙 데모입니다. AI 모델은 호출하지 않습니다.";
}
void pollGeneratedAgent(){
  pollStudioProviderDialog();pollStudioKeyDialog();
  if(agentHelpDone){agentHelpDone=false;dialogOpen=false;}
  if(agentGoalDone){agentGoalDone=false;dialogOpen=false;if(agentGoalChoice!=null){String s=agentGoalChoice.trim();if(s.isEmpty()||s.length()>500)agentNotice="분위기는 1~500자로 입력하세요.";else{stopGeneratedAgent("목표를 변경했습니다. 다시 시작하세요.");agentGoal=s;}}}
  if(!agentEnabled)return;
  if(!generatedTargetValid()){stopGeneratedAgent("편집 대상 또는 카메라가 바뀌어 중지했습니다.");return;}
  if(!currentEdit().sameAs(agentExpected)){stopGeneratedAgent("직접 편집한 값을 유지하고 자동 생성을 중지했습니다.");return;}
  if(boothActive || countingDown || captureReview || textFilterOpen || dialogOpen || cropping || activeSlider!=null || activeKnob!=null){
    if(agentTask!=null){agentEpoch++;agentTask.worker.interrupt();agentTask=null;}
    agentPhase="일시 대기";agentNotice="촬영·편집 조작이 끝나면 결과를 다시 관찰합니다.";agentNextAt=videoNow()+AGENT_INTERVAL;return;
  }
  if(agentTask!=null){
    AgentTask t=agentTask;if(!t.done)return;agentTask=null;
    if(t.epoch!=agentEpoch)return;
    if(t.error!=null){stopGeneratedAgent(t.error);agentLog("오류로 중지 · 기존 필터 유지");return;}
    AgentObservation latest=observeGeneratedTarget();
    if(agentWasLive && (abs(latest.rawLuma-t.observation.rawLuma)>30 || abs(latest.rawR-t.observation.rawR)+abs(latest.rawG-t.observation.rawG)+abs(latest.rawB-t.observation.rawB)>100)){
      agentPhase="재관찰";agentNotice="화면 색감이 크게 바뀌어 오래된 응답을 적용하지 않았습니다.";agentLog("장면 변경 → 재관찰");agentNextAt=videoNow()+AGENT_INTERVAL;return;
    }
    AgentDecision d=t.decision;agentThought=d.thought;
    if(d.action.equals("create_filter")){
      Edit next=currentEdit().copy();next.generatedRecipe=d.recipe;next.filter=GENERATED_FILTER;next.strength=1;
      if(!next.sameAs(currentEdit())){pushUndoSnapshot(currentEdit());currentEdit().generatedRecipe=d.recipe;currentEdit().filter=GENERATED_FILTER;currentEdit().strength=1;filterPage=GENERATED_FILTER/9;changed();}
      agentExpected=currentEdit().copy();agentPhase="적용 → 재관찰";agentNotice=d.recipe.origin+" · "+d.recipe.name;agentLog(agentSteps+". 새 필터 · "+d.recipe.name);
      observeGeneratedTarget();
    }else if(d.action.equals("keep")){agentPhase="유지 → 재관찰";agentNotice="현재 결과를 유지하며 다음 상태를 관찰합니다.";agentLog(agentSteps+". 유지 · "+d.thought);}
    else {agentEnabled=false;agentPhase="완료";agentNotice=d.thought;agentLog(agentSteps+". 목표 완료");return;}
    if(agentOnce || agentSteps>=AGENT_MAX_STEPS){agentEnabled=false;agentPhase=agentOnce?"한 번 생성 완료":"20회 상한 도달";return;}
    agentNextAt=videoNow()+AGENT_INTERVAL;return;
  }
  if(agentSteps>=AGENT_MAX_STEPS){stopGeneratedAgent("20회 반복 상한에 도달했습니다.");return;}
  if(videoNow()<agentNextAt || agentWorker!=null && agentWorker.isAlive())return;
  try{
    AgentObservation observed=observeGeneratedTarget();agentSteps++;
    JSONObject request=generatedAgentRequest(agentGoal,agentSteps,observed,currentEdit());
    agentObservation=observed;agentTask=new AgentTask(agentEpoch,agentSteps,observed,request,agentUseAI);
    agentWorker=new Thread(agentTask,"Studio-generated-filter");agentTask.worker=agentWorker;agentWorker.setDaemon(true);agentWorker.start();
    agentPhase=agentUseAI?"관찰 → AI 판단":"관찰 → 규칙 데모";
  }catch(Exception ex){stopGeneratedAgent("관찰 준비 실패: "+ex.getMessage());}
  catch(OutOfMemoryError ex){stopGeneratedAgent("메모리가 부족해 필터 생성을 중지했습니다.");}
}
class AgentDecision{final String action,thought;final GeneratedRecipe recipe;AgentDecision(String a,String t,GeneratedRecipe r){action=a;thought=t;recipe=r;}}
AgentDecision decodeAgentDecision(String reply,boolean ai,boolean hasRecipe)throws Exception{return decodeAgentDecision(reply,ai,hasRecipe,studioProvider);}
AgentDecision decodeAgentDecision(String reply,boolean ai,boolean hasRecipe,int provider)throws Exception{
  int start=reply.indexOf('{'),end=reply.lastIndexOf('}');if(start<0||end<=start)throw new Exception("AI가 필터 JSON을 반환하지 않았습니다.");
  JSONObject j;try{j=JSONObject.parse(reply.substring(start,end+1));}catch(Exception ex){throw new Exception("필터 응답 JSON을 읽을 수 없습니다.");}
  if(j==null)throw new Exception("필터 응답이 비어 있습니다.");recipeKeys(j,"action","thought","recipe");
  String action=j.getString("action","");if(!action.equals("create_filter")&&!action.equals("keep")&&!action.equals("finish"))throw new Exception("지원하지 않는 AI 행동입니다.");
  Object text=j.hasKey("thought")?j.get("thought"):null;if(!(text instanceof String))throw new Exception("AI 판단 설명이 없습니다.");
  String thought=text.toString().replaceAll("[\\r\\n\\p{Cntrl}]+"," ").trim();if(thought.isEmpty()||thought.length()>180)throw new Exception("AI 판단 설명 길이가 올바르지 않습니다.");
  if(!hasRecipe&&!action.equals("create_filter"))throw new Exception("첫 단계에서 새 필터를 생성하지 않았습니다.");
  GeneratedRecipe recipe=action.equals("create_filter")?decodeGeneratedRecipe(j.getJSONObject("recipe"),ai,provider):null;
  return new AgentDecision(action,thought,recipe);
}
JSONObject generatedAgentRequest(String goal,int step,AgentObservation observation,Edit edit)throws Exception{
  File file=new File(dataPath("generated_filter_agent.txt"));if(!file.isFile())throw new Exception("AI 규칙 파일이 없습니다.");
  JSONObject context=new JSONObject();context.setString("goal",goal);context.setInt("step",step);context.setJSONObject("observation",observation.data);context.setJSONObject("controls",filterEditJSON(edit));context.setBoolean("has_recipe",edit.generatedRecipe!=null);if(edit.generatedRecipe!=null)context.setJSONObject("current_recipe",edit.generatedRecipe.json());
  JSONObject message=new JSONObject();message.setString("role","user");message.setString("content",context.toString());JSONArray messages=new JSONArray();messages.append(message);
  final int provider=studioProvider;String model=providerModel(provider);
  JSONObject body=new JSONObject();body.setString("model",model);body.setInt("max_tokens",4096);body.setString("system",Files.readString(file.toPath(),java.nio.charset.StandardCharsets.UTF_8));body.setJSONArray("messages",messages);body.setInt("_provider",provider);return body;
}
String generatedAgentEndpoint(){return "https://api.anthropic.com/v1/messages";}
String callGeneratedAgent(JSONObject request)throws Exception{return callStudioAI(request);}
class AgentTask implements Runnable{
  final long epoch;final int step;final AgentObservation observation;final JSONObject request;final boolean ai;
  volatile boolean done=false;volatile String error;AgentDecision decision;Thread worker;
  AgentTask(long token,int n,AgentObservation o,JSONObject body,boolean use){epoch=token;step=n;observation=o;request=body;ai=use;}
  public void run(){try{
    boolean has=JSONObject.parse(request.getJSONArray("messages").getJSONObject(0).getString("content")).getBoolean("has_recipe");
    decision=decodeAgentDecision(ai?callGeneratedAgent(request):demoAgentDecision(request,step),ai,has,request.getInt("_provider",studioProvider));
  }catch(Exception ex){error="필터 생성 중지: "+ex.getMessage();}
  catch(OutOfMemoryError ex){error="메모리가 부족해 필터 생성을 중지했습니다.";}
  finally{done=true;}}
}
String demoAgentDecision(JSONObject request,int step){
  JSONObject context=JSONObject.parse(request.getJSONArray("messages").getJSONObject(0).getString("content"));
  JSONObject decision=new JSONObject();
  if(step>=3 && context.getBoolean("has_recipe")){decision.setString("action","finish");decision.setString("thought","규칙 데모의 생성·재관찰 3단계를 마쳤습니다. 실제 AI 모델은 호출하지 않았습니다.");return decision.toString();}
  String goal=context.getString("goal");float y=context.getJSONObject("observation").getJSONObject("original").getFloat("luma");
  boolean cool=hasAny(goal,"차가","쿨","푸른","청록"),film=hasAny(goal,"필름","빈티지");
  float[] matrix=cool?new float[]{.91f,.03f,.02f,.02f,1.0f,.02f,.02f,.05f,1.08f}:new float[]{1.04f,.03f,.01f,.01f,.98f,.02f,.02f,.02f,.94f};
  float lift=constrain((145-y)/800,-.08f,.12f);
  GeneratedRecipe recipe=new GeneratedRecipe(cool?"데모 청록빛":"데모 소프트빛","규칙 데모 (AI 아님)",matrix,new float[]{lift,lift,lift},1.08f,.78f,.93f,film?8:0,.08f,cool?0xff16566a:0xff604c68,0xffffe1bf,.13f);
  decision.setString("action","create_filter");decision.setString("thought","관찰한 밝기와 키워드로 규칙 레시피를 만들었습니다. AI 판단은 아닙니다.");decision.setJSONObject("recipe",recipe.json());return decision.toString();
}
