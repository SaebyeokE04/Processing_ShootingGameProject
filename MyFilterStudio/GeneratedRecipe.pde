// AI는 실행 코드를 만들지 않고 검증 가능한 색상 레시피를 만든다.
// 레시피는 생성 후 변경하지 않아 Photo/Edit가 같은 객체를 안전하게 공유한다.
final int GENERATED_FILTER=18;
class GeneratedRecipe{
  final String name,origin;
  final float gamma,saturation,contrast,grain,vignette,tint;
  final int shadows,highlights;
  private final float[] matrix,offset,lut=new float[256];
  GeneratedRecipe(String n,String source,float[] m,float[] o,float ga,float sa,float co,float gr,float vi,int sh,int hi,float ti){
    name=n;origin=source;matrix=m.clone();offset=o.clone();gamma=ga;saturation=sa;contrast=co;grain=gr;vignette=vi;shadows=sh;highlights=hi;tint=ti;
    // gamma 곡선을 미리 계산해 실시간 영상에서 픽셀마다 pow()를 반복하지 않는다.
    for(int i=0;i<256;i++)lut[i]=(float)Math.pow(i/255.0,1.0/gamma)*255;
  }
  float tone(float value){float v=constrain(value,0,255);int lo=(int)v;return lerp(lut[lo],lut[min(255,lo+1)],v-lo);}
  JSONObject json(){
    JSONObject j=new JSONObject();j.setString("name",name);JSONArray m=new JSONArray(),o=new JSONArray();
    for(float v:matrix)m.append(v);for(float v:offset)o.append(v);j.setJSONArray("matrix",m);j.setJSONArray("offset",o);
    j.setFloat("gamma",gamma);j.setFloat("saturation",saturation);j.setFloat("contrast",contrast);j.setFloat("grain",grain);j.setFloat("vignette",vignette);j.setFloat("tint",tint);
    j.setString("shadows",String.format(java.util.Locale.ROOT,"#%06X",shadows&0xffffff));j.setString("highlights",String.format(java.util.Locale.ROOT,"#%06X",highlights&0xffffff));return j;
  }
}
boolean sameGeneratedRecipe(GeneratedRecipe a,GeneratedRecipe b){return a==b || (a!=null && b!=null && a.origin.equals(b.origin) && a.json().toString().equals(b.json().toString()));}
void recipeKeys(JSONObject j,String... allowed)throws Exception{
  java.util.HashSet<String> keys=new java.util.HashSet<String>(java.util.Arrays.asList(allowed));
  for(Object key:j.keys())if(!keys.contains(key.toString()))throw new Exception("허용되지 않은 생성 필터 항목입니다.");
}
float recipeNumber(JSONObject j,String key,float lo,float hi)throws Exception{
  if(!j.hasKey(key) || !(j.get(key) instanceof Number))throw new Exception("필터의 "+key+" 수치가 없습니다.");
  float v=((Number)j.get(key)).floatValue();if(!Float.isFinite(v) || v<lo || v>hi)throw new Exception("필터의 "+key+" 범위를 확인하세요.");return v;
}
float[] recipeArray(JSONObject j,String key,int count,float lo,float hi)throws Exception{
  JSONArray arr;try{arr=j.getJSONArray(key);}catch(Exception ex){throw new Exception("필터 행렬 형식이 올바르지 않습니다.");}
  if(arr==null || arr.size()!=count)throw new Exception("필터 행렬 길이가 올바르지 않습니다.");
  float[] result=new float[count];for(int i=0;i<count;i++){Object raw=arr.get(i);if(!(raw instanceof Number))throw new Exception("필터 행렬은 숫자여야 합니다.");float v=((Number)raw).floatValue();if(!Float.isFinite(v)||v<lo||v>hi)throw new Exception("필터 행렬 범위를 확인하세요.");result[i]=v;}return result;
}
int recipeColor(JSONObject j,String key)throws Exception{
  Object raw=j.get(key);if(!(raw instanceof String)||!raw.toString().matches("#[0-9a-fA-F]{6}"))throw new Exception("필터 색상은 #RRGGBB 형식이어야 합니다.");return 0xff000000|(int)Long.parseLong(raw.toString().substring(1),16);
}
GeneratedRecipe decodeGeneratedRecipe(JSONObject j,boolean ai)throws Exception{return decodeGeneratedRecipe(j,ai,studioProvider);}
GeneratedRecipe decodeGeneratedRecipe(JSONObject j,boolean ai,int provider)throws Exception{
  recipeKeys(j,"name","matrix","offset","gamma","saturation","contrast","grain","vignette","shadows","highlights","tint");
  Object rawName=j.get("name");if(!(rawName instanceof String))throw new Exception("생성 필터 이름이 없습니다.");
  String name=rawName.toString().trim();if(name.isEmpty()||name.length()>28||name.matches("(?s).*[\\r\\n\\p{Cntrl}].*"))throw new Exception("생성 필터 이름이 올바르지 않습니다.");
  float[] m=recipeArray(j,"matrix",9,-.25f,1.5f),o=recipeArray(j,"offset",3,-.2f,.2f);
  for(int row=0;row<3;row++){float sum=m[row*3]+m[row*3+1]+m[row*3+2];if(sum<.4f||sum>1.8f)throw new Exception("필터 채널의 합이 허용 범위를 벗어났습니다.");}
  return new GeneratedRecipe(name,ai?providerShort(provider)+" AI":"규칙 데모 (AI 아님)",m,o,recipeNumber(j,"gamma",.65f,1.6f),recipeNumber(j,"saturation",.4f,1.6f),recipeNumber(j,"contrast",.65f,1.45f),recipeNumber(j,"grain",0,18),recipeNumber(j,"vignette",0,.4f),recipeColor(j,"shadows"),recipeColor(j,"highlights"),recipeNumber(j,"tint",0,.4f));
}
