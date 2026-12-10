String localFilterJSON(String prompt,Edit before) throws Exception{
  String text=prompt.toLowerCase(java.util.Locale.ROOT).replaceAll("\\s+","");
  if(text.matches(".*(말고|않|아니|제외|빼고).*"))throw new Exception("오프라인에서는 부정 표현 대신 원하는 효과를 직접 써 주세요. 예: 세피아로 조금 밝게");
  Edit e=before.copy();boolean recognized=false;
  java.util.LinkedHashSet<Integer> styles=new java.util.LinkedHashSet<Integer>();
  if(hasAny(text,"원본","필터없","필터빼","초기화"))styles.add(0);
  if(hasAny(text,"흑백","모노크롬","모노톤","blackandwhite"))styles.add(1);
  if(hasAny(text,"세피아","갈색톤","sepia"))styles.add(2);
  if(hasAny(text,"필름","따뜻","빈티지","film"))styles.add(3);
  if(hasAny(text,"픽셀아트","도트","pixelart") || (text.contains("레트로") && !text.contains("필름")))styles.add(4);
  if(hasAny(text,"만화","카툰","웹툰","cartoon"))styles.add(5);
  if(hasAny(text,"색수차","rgbshift","chromatic"))styles.add(6);
  if(hasAny(text,"하프톤","망점","halftone"))styles.add(7);
  if(hasAny(text,"듀오톤","duotone"))styles.add(8);
  if(styles.size()>1)throw new Exception("한 번에 필터 한 가지를 선택해 주세요. 밝기·대비·채도·강도는 함께 쓸 수 있습니다.");
  if(!styles.isEmpty()){
    recognized=true;e.filter=styles.iterator().next();e.strength=1;
    if(e.filter==3){e.strength=0.75f;e.brightness=before.brightness+6;e.contrast=1.05f;}
    if(e.filter==4)e.pixel=1.5f;
  }
  if(text.contains("초기화")){e.filter=0;e.brightness=0;e.contrast=1;e.saturation=1;e.strength=1;e.pixel=1.5f;recognized=true;}
  float brightnessStep=hasAny(text,"조금","살짝")?10:hasAny(text,"아주","많이")?25:15;
  if(hasAny(text,"밝게","밝은","환하게","화사")){e.brightness=before.brightness+brightnessStep;recognized=true;}
  if(hasAny(text,"어둡게","어두운")){e.brightness=before.brightness-brightnessStep;recognized=true;}
  if(hasAny(text,"차분","부드럽","은은")){e.contrast=0.9f;e.saturation=0.85f;if(e.filter!=1)e.strength=min(e.strength,0.7f);recognized=true;}
  if(hasAny(text,"선명","쨍하게")){e.contrast=1.2f;e.saturation=1.15f;recognized=true;}
  if(hasAny(text,"대비높","대비올","대비강")){e.contrast=before.contrast+0.2f;recognized=true;}
  if(hasAny(text,"대비낮","대비줄","대비약")){e.contrast=before.contrast-0.2f;recognized=true;}
  if(hasAny(text,"채도높","채도올","색감진")){e.saturation=before.saturation+0.2f;recognized=true;}
  if(hasAny(text,"채도낮","채도줄","색감연")){e.saturation=before.saturation-0.2f;recognized=true;}
  if(hasAny(text,"강도낮","강도줄") || (text.contains("약하게") && !hasAny(text,"대비","채도"))){e.strength=before.strength-0.2f;recognized=true;}
  if(hasAny(text,"강도높","강도올") || (text.contains("강하게") && !hasAny(text,"대비","채도"))){e.strength=before.strength+0.2f;recognized=true;}
  Float v=filterNumber(prompt,"밝기|brightness",false);if(v!=null){e.brightness=v;recognized=true;}
  v=filterNumber(prompt,"대비|contrast",false);if(v!=null){e.contrast=v;recognized=true;}
  v=filterNumber(prompt,"채도|saturation",false);if(v!=null){e.saturation=v;recognized=true;}
  v=filterNumber(prompt,"(?:필터\\s*)?강도|strength",true);if(v!=null){e.strength=v;recognized=true;}
  v=filterNumber(prompt,"(?:픽셀|망점)\\s*크기|pixel",false);if(v!=null){e.pixel=v;recognized=true;}
  if(!recognized)throw new Exception("인식한 색상 요청이 없습니다. 예시 문장을 사용하거나 필터 이름/밝기/대비/채도/강도를 적어 주세요.");
  JSONObject result=filterEditJSON(e);result.setString("explanation","키워드와 수치로 색상 설정을 만들었습니다. 표시된 결과를 확인한 뒤 적용하세요.");
  return result.toString();
}
boolean hasAny(String text,String... keys){for(String key:keys)if(text.contains(key))return true;return false;}
Float filterNumber(String prompt,String key,boolean strength) throws Exception{
  java.util.regex.Matcher match=java.util.regex.Pattern.compile("(?:"+key+")\\s*[:=]?\\s*([+-]?(?:[0-9]+(?:\\.[0-9]+)?|\\.[0-9]+))\\s*(%)?",java.util.regex.Pattern.CASE_INSENSITIVE).matcher(prompt);
  Float last=null;
  while(match.find()){
    float number=Float.parseFloat(match.group(1));
    if(!Float.isFinite(number))throw new Exception("수치가 너무 큽니다.");
    if(strength && (match.group(2)!=null || number>1))number/=100;
    last=number;
  }
  return last;
}
JSONObject filterEditJSON(Edit e){
  String[] codes={"original","grayscale","sepia","film","pixel","cartoon","chromatic","halftone","duotone"};
  JSONObject json=new JSONObject();json.setString("filter",codes[e.filter]);
  json.setFloat("brightness",e.brightness);json.setFloat("contrast",e.contrast);json.setFloat("saturation",e.saturation);
  json.setFloat("strength",e.strength);json.setFloat("pixel",e.pixel);return json;
}
FilterSuggestion decodeFilterSuggestion(String reply,Edit before) throws Exception{
  int start=reply.indexOf('{'),end=reply.lastIndexOf('}');
  if(start<0 || end<=start)throw new Exception("추천 응답에 JSON 설정이 없습니다.");
  JSONObject json;
  try{json=JSONObject.parse(reply.substring(start,end+1));}catch(Exception ex){throw new Exception("추천 JSON 형식이 올바르지 않습니다.");}
  if(json==null)throw new Exception("추천 JSON을 읽을 수 없습니다.");
  Edit e=before.copy();boolean any=false;
  if(json.hasKey("filter")){
    String code=json.getString("filter").trim().toLowerCase(java.util.Locale.ROOT);
    String[] codes={"original","grayscale","sepia","film","pixel","cartoon","chromatic","halftone","duotone"};int index=-1;
    for(int i=0;i<codes.length;i++)if(code.equals(codes[i]) || code.equals(filterNames[i]))index=i;
    if(index<0)throw new Exception("지원하지 않는 필터 이름입니다.");e.filter=index;any=true;
  }
  if(json.hasKey("brightness")){e.brightness=validatedFilterValue(json,"brightness",-100,100);any=true;}
  if(json.hasKey("contrast")){e.contrast=validatedFilterValue(json,"contrast",0.2f,2.5f);any=true;}
  if(json.hasKey("saturation")){e.saturation=validatedFilterValue(json,"saturation",0,2);any=true;}
  if(json.hasKey("strength")){e.strength=validatedFilterValue(json,"strength",0,1);any=true;}
  if(json.hasKey("pixel")){e.pixel=validatedFilterValue(json,"pixel",0.3f,5);any=true;}
  if(!any)throw new Exception("추천에 적용할 색상 설정이 없습니다.");
  String reason="현재 설정을 바탕으로 색상 조절값을 제안했습니다.";
  if(json.hasKey("explanation"))try{reason=json.getString("explanation");}catch(Exception ex){}
  reason=reason.replaceAll("[\\r\\n]+"," ");if(reason.length()>150)reason=reason.substring(0,150)+"…";
  return new FilterSuggestion(e,reason);
}
float validatedFilterValue(JSONObject json,String key,float lo,float hi) throws Exception{
  Object raw=json.get(key);
  if(!(raw instanceof Number))throw new Exception(key+" 값은 숫자여야 합니다.");
  float v=((Number)raw).floatValue();if(!Float.isFinite(v))throw new Exception(key+" 값이 유한한 숫자가 아닙니다.");
  return constrain(v,lo,hi);
}

JSONObject filterAIRequest(String prompt,Edit before,String model,String rules){
  JSONObject body=new JSONObject();body.setString("model",model);body.setInt("max_tokens",1024);body.setString("system",rules);
  JSONObject message=new JSONObject();message.setString("role","user");
  message.setString("content","원하는 분위기: "+prompt+"\n현재 색상 설정: "+filterEditJSON(before).toString());
  JSONArray messages=new JSONArray();messages.append(message);body.setJSONArray("messages",messages);return body;
}
String callFilterAI(String prompt,Edit before) throws Exception{
  String key=validatedFilterAPIKey(System.getenv("ANTHROPIC_API_KEY"));
  String model=System.getenv("FILTER_STUDIO_MODEL");if(model==null || model.trim().isEmpty())model="claude-haiku-5-5";
  File rulesFile=new File(dataPath("filter_assistant_system.txt"));
  if(!rulesFile.isFile())throw new Exception("data/filter_assistant_system.txt가 없습니다.");
  String rules=Files.readString(rulesFile.toPath(),java.nio.charset.StandardCharsets.UTF_8);
  JSONObject body=filterAIRequest(prompt,before,model,rules);
  java.net.http.HttpClient client=java.net.http.HttpClient.newBuilder().connectTimeout(java.time.Duration.ofSeconds(8)).build();
  java.net.http.HttpRequest request=java.net.http.HttpRequest.newBuilder(java.net.URI.create("https://api.anthropic.com/v1/messages"))
    .timeout(java.time.Duration.ofSeconds(25)).header("x-api-key",key).header("anthropic-version","2023-06-01")
    .header("content-type","application/json").POST(java.net.http.HttpRequest.BodyPublishers.ofString(body.toString(),java.nio.charset.StandardCharsets.UTF_8)).build();
  java.net.http.HttpResponse<String> response;
  try{response=client.send(request,java.net.http.HttpResponse.BodyHandlers.ofString(java.nio.charset.StandardCharsets.UTF_8));}
  catch(java.net.http.HttpTimeoutException ex){throw new Exception("AI 연결 시간이 초과되었습니다. 연결 상태를 확인하거나 오프라인 모드를 사용하세요.");}
  catch(java.io.IOException ex){throw new Exception("AI 서버에 연결할 수 없습니다. 인터넷 연결을 확인하세요.");}
  return readFilterAIResponse(response.statusCode(),response.body());
}
String validatedFilterAPIKey(String raw) throws Exception{
  if(raw==null || raw.trim().isEmpty())throw new Exception("ANTHROPIC_API_KEY가 없습니다. 설정 후 Processing을 재시작하거나 오프라인 모드를 사용하세요.");
  String key=raw.trim();
  for(int i=0;i<key.length();i++)if(key.charAt(i)<=32 || key.charAt(i)>=127)throw new Exception("API 키 형식을 확인하세요. 공백이나 줄바꿈은 허용하지 않습니다.");
  return key;
}
String readFilterAIResponse(int status,String body) throws Exception{
  if(status==401 || status==403)throw new Exception("AI 키 또는 접근 권한을 확인하세요.");
  if(status==429)throw new Exception("AI 요청 한도에 도달했습니다. 잠시 후 다시 시도하세요.");
  if(status<200 || status>=300)throw new Exception("AI 연결 오류 (HTTP "+status+"). 모델 설정과 연결 상태를 확인하세요.");
  JSONObject json;
  try{json=JSONObject.parse(body);}catch(Exception ex){throw new Exception("AI 응답 형식을 읽을 수 없습니다.");}
  if(json==null || !json.hasKey("content"))throw new Exception("AI 응답에 텍스트가 없습니다.");
  if(json.getString("stop_reason","").equals("max_tokens"))throw new Exception("AI 응답이 길이 제한으로 잘렸습니다. 문장을 짧게 바꿔 주세요.");
  JSONArray content=json.getJSONArray("content");StringBuilder text=new StringBuilder();
  for(int i=0;i<content.size();i++){JSONObject block=content.getJSONObject(i);if(block.getString("type","").equals("text"))text.append(block.getString("text",""));}
  if(text.length()==0)throw new Exception("AI 응답에 텍스트가 없습니다.");return text.toString();
}
