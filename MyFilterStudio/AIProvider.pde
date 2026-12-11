// 공급자별 인증·요청·응답 차이는 이 탭에서 처리한다. 키를 URL이나 본문에 넣지 않는다.
final int AI_OPENAI=0,AI_CLAUDE=1,AI_GEMINI=2;
volatile int studioProvider=AI_OPENAI;
volatile boolean studioProviderDone=false;
volatile int studioProviderChoice=-1;
String providerName(int provider){return provider==AI_OPENAI?"GPT (OpenAI)":provider==AI_CLAUDE?"Claude":"Gemini";}
String providerShort(int provider){return provider==AI_OPENAI?"GPT":provider==AI_CLAUDE?"Claude":"Gemini";}
void checkProvider(int provider)throws Exception{if(provider<0||provider>2)throw new Exception("지원하지 않는 AI 서비스입니다.");}
String providerModel(int provider)throws Exception{
  checkProvider(provider);
  String env=provider==AI_OPENAI?"FILTER_STUDIO_OPENAI_MODEL":provider==AI_CLAUDE?"FILTER_STUDIO_MODEL":"FILTER_STUDIO_GEMINI_MODEL";
  String model=System.getenv(env);
  if(model==null||model.trim().isEmpty())model=provider==AI_OPENAI?"gpt-6.1-terra":provider==AI_CLAUDE?"claude-haiku-5-5":"gemini-3.8-flash";
  model=model.trim();if(!model.matches("[A-Za-z0-9][A-Za-z0-9._-]{0,119}"))throw new Exception("모델 ID 형식을 확인하세요.");return model;
}
synchronized void selectStudioProvider(int provider)throws Exception{
  checkProvider(provider);if(provider==studioProvider)return;
  stopGeneratedAgent("AI 서비스를 변경했습니다.");clearStudioApiKey();studioProvider=provider;
  agentPhase="키 등록 필요";agentNotice=providerName(provider)+" 선택 · 이 서비스의 키를 새로 등록하세요.";
}
void openStudioProviderDialog(){
  if(dialogOpen)return;stopGeneratedAgent("서비스 선택 후 다시 시작하세요.");dialogOpen=true;
  final int selectedProvider=studioProvider;
  java.awt.EventQueue.invokeLater(new Runnable(){public void run(){try{
    String[] names={"GPT (OpenAI)","Claude","Gemini"};
    Object value=javax.swing.JOptionPane.showInputDialog(null,"사용할 AI 서비스를 선택하세요.\n서비스를 바꾸면 이전 키가 삭제됩니다.","AI 서비스 선택",javax.swing.JOptionPane.PLAIN_MESSAGE,null,names,names[selectedProvider]);
    studioProviderChoice=-1;for(int i=0;i<names.length;i++)if(names[i].equals(value))studioProviderChoice=i;
  }finally{studioProviderDone=true;}}});
}
void pollStudioProviderDialog(){
  if(!studioProviderDone)return;studioProviderDone=false;dialogOpen=false;
  if(studioProviderChoice<0){agentNotice="서비스 선택을 취소했습니다.";return;}
  try{selectStudioProvider(studioProviderChoice);}catch(Exception ex){agentNotice="서비스를 선택할 수 없습니다.";}
}
String providerEndpoint(int provider,String model){
  if(provider==AI_OPENAI)return "https://api.openai.com/v1/responses";
  if(provider==AI_CLAUDE)return generatedAgentEndpoint();
  return "https://generativelanguage.googleapis.com/v1beta/models/"+model+":generateContent";
}
JSONObject providerTextPart(String text){JSONObject part=new JSONObject();part.setString("text",text);return part;}
// 앱 내부에서는 system/messages 형식 하나를 사용하고 전송 직전에 각 API 형식으로 바꾼다.
JSONObject providerBody(JSONObject request,int provider)throws Exception{
  checkProvider(provider);String model=request.getString("model");
  String system=request.getString("system");String user=request.getJSONArray("messages").getJSONObject(0).getString("content");
  int limit=request.getInt("max_tokens");JSONObject body=new JSONObject();
  if(provider==AI_OPENAI){
    body.setString("model",model);body.setString("instructions",system);
    // JSON 모드는 instructions만이 아니라 실제 input에도 JSON 출력 지시가 있어야 한다.
    // 한국어 목표와 숫자 통계만 있는 요청에서도 API의 입력 검사를 통과하도록 고정 지시를 붙인다.
    body.setString("input","Return exactly one JSON object following the instructions.\n"+user);body.setInt("max_output_tokens",max(4096,limit));body.setBoolean("store",false);
    JSONObject format=new JSONObject();format.setString("type","json_object");JSONObject text=new JSONObject();text.setJSONObject("format",format);body.setJSONObject("text",text);
    if(model.equals("gpt-6.1-terra")){JSONObject reasoning=new JSONObject();reasoning.setString("effort","low");body.setJSONObject("reasoning",reasoning);}
  }else if(provider==AI_CLAUDE){
    body.setString("model",model);body.setString("system",system);body.setInt("max_tokens",limit);body.setJSONArray("messages",request.getJSONArray("messages"));
  }else{
    JSONArray rules=new JSONArray();rules.append(providerTextPart(system));JSONObject instruction=new JSONObject();instruction.setJSONArray("parts",rules);body.setJSONObject("systemInstruction",instruction);
    JSONArray parts=new JSONArray();parts.append(providerTextPart(user));JSONObject content=new JSONObject();content.setString("role","user");content.setJSONArray("parts",parts);JSONArray contents=new JSONArray();contents.append(content);body.setJSONArray("contents",contents);
    JSONObject config=new JSONObject();config.setInt("maxOutputTokens",max(4096,limit));config.setString("responseMimeType","application/json");
    if(model.equals("gemini-3.8-flash")){JSONObject thinking=new JSONObject();thinking.setString("thinkingLevel","LOW");config.setJSONObject("thinkingConfig",thinking);}
    body.setJSONObject("generationConfig",config);
  }
  return body;
}
String callStudioAI(JSONObject request)throws Exception{
  final int provider=request.getInt("_provider",studioProvider);checkProvider(provider);
  // 키의 공급자와 요청의 공급자를 함께 확인한다. 이후 전송 주소는 이 사본만 사용한다.
  String key=studioApiKey(provider);String model=request.getString("model");
  if(!model.matches("[A-Za-z0-9][A-Za-z0-9._-]{0,119}"))throw new Exception("모델 ID 형식을 확인하세요.");
  JSONObject body=providerBody(request,provider);
  java.net.http.HttpClient client=java.net.http.HttpClient.newBuilder().connectTimeout(java.time.Duration.ofSeconds(8)).followRedirects(java.net.http.HttpClient.Redirect.NEVER).build();
  java.net.http.HttpRequest.Builder builder=java.net.http.HttpRequest.newBuilder(java.net.URI.create(providerEndpoint(provider,model))).timeout(java.time.Duration.ofSeconds(25)).header("content-type","application/json");
  if(provider==AI_OPENAI)builder.header("Authorization","Bearer "+key);
  else if(provider==AI_CLAUDE)builder.header("x-api-key",key).header("anthropic-version","2023-06-01");
  else builder.header("x-goog-api-key",key);
  java.net.http.HttpRequest query=builder.POST(java.net.http.HttpRequest.BodyPublishers.ofString(body.toString(),java.nio.charset.StandardCharsets.UTF_8)).build();
  try{
    java.net.http.HttpResponse<String> reply=client.send(query,java.net.http.HttpResponse.BodyHandlers.ofString(java.nio.charset.StandardCharsets.UTF_8));
    return readProviderResponse(provider,reply.statusCode(),reply.body());
  }catch(java.net.http.HttpTimeoutException ex){throw new Exception("AI 연결 시간이 초과되었습니다. 다시 시작해 주세요.");}
  catch(java.io.IOException ex){throw new Exception("AI 서버 연결 실패. 인터넷과 API 설정을 확인하세요.");}
}
// 오류 원문을 출력하지 않고 알려진 오류 유형/항목만 한국어 안내로 바꾼다.
String providerHTTPError(int provider,int status,String body){
  String prefix=providerShort(provider)+" 요청 오류 (HTTP "+status+"): ";
  if(provider==AI_OPENAI && (status==400||status==404)){
    try{
      JSONObject root=new JSONObject(new java.io.StringReader(body));JSONObject error=root.getJSONObject("error");
      String code=error.isNull("code")?"":error.getString("code","");
      String param=error.isNull("param")?"":error.getString("param","");
      String message=error.getString("message","").toLowerCase(java.util.Locale.ROOT);
      if(code.equals("model_not_found")||param.equals("model"))return prefix+"모델 ID 또는 계정의 모델 접근 권한을 확인하세요.";
      if(message.contains("input")&&message.contains("json")&&(message.contains("contain")||message.contains("include")))return prefix+"입력의 JSON 출력 지시를 확인하세요. 최신 스케치를 다시 실행하세요.";
      if(code.equals("context_length_exceeded"))return prefix+"입력이 모델의 길이 한도를 넘었습니다. 분위기 문장을 줄여 주세요.";
      if(code.equals("unsupported_parameter")||code.equals("unsupported_value")||code.equals("invalid_json_schema")){
        String field="";for(String allowed:new String[]{"input","text.format","text.format.type","reasoning.effort","max_output_tokens","store"})if(allowed.equals(param))field=" ("+allowed+")";
        return prefix+"선택한 모델이 요청 옵션을 지원하지 않습니다"+field+".";
      }
    }catch(Exception ignored){} // 서버 원문·키·임의 필드 이름을 예외나 로그에 넣지 않는다.
  }
  return prefix+"서비스·키·모델과 요청 설정을 확인하세요.";
}
String readProviderResponse(int provider,int status,String body)throws Exception{
  if(status==401||status==403)throw new Exception("선택한 AI 서비스의 키와 접근 권한을 확인하세요.");
  if(status==429)throw new Exception("AI 요청 한도 또는 잔액을 확인하고 잠시 후 다시 시도하세요.");
  if(status<200||status>=300)throw new Exception(providerHTTPError(provider,status,body));
  // 서버 오류 본문은 자격 증명 등을 포함할 수 있어 화면이나 로그로 전달하지 않는다.
  try{
    if(provider==AI_CLAUDE)return readFilterAIResponse(status,body);
    JSONObject json=new JSONObject(new java.io.StringReader(body));StringBuilder result=new StringBuilder();
    if(provider==AI_OPENAI){
      if(json==null||!json.getString("status","").equals("completed"))throw new Exception();
      JSONArray output=json.getJSONArray("output");
      for(int i=0;i<output.size();i++){JSONObject item=output.getJSONObject(i);if(!item.getString("type","").equals("message"))continue;
        JSONArray blocks=item.getJSONArray("content");for(int j=0;j<blocks.size();j++){JSONObject block=blocks.getJSONObject(j);if(block.getString("type","").equals("refusal"))throw new Exception();if(block.getString("type","").equals("output_text"))result.append(block.getString("text",""));}
      }
    }else{
      JSONObject feedback=json.hasKey("promptFeedback")?json.getJSONObject("promptFeedback"):null;if(feedback!=null&&!feedback.getString("blockReason","").isEmpty())throw new Exception();
      JSONObject candidate=json.getJSONArray("candidates").getJSONObject(0);if(!candidate.getString("finishReason","").equals("STOP"))throw new Exception();
      JSONArray parts=candidate.getJSONObject("content").getJSONArray("parts");for(int i=0;i<parts.size();i++){JSONObject part=parts.getJSONObject(i);if(!part.getBoolean("thought",false))result.append(part.getString("text",""));}
    }
    if(result.length()==0)throw new Exception();return result.toString();
  }catch(Exception ex){throw new Exception("AI 응답을 사용할 수 없습니다. 응답 중단·거절·길이 제한 또는 형식을 확인하세요.");}
}
