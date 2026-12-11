// CH13: 원본 두 장은 변경하지 않고 샘플링할 때만 혼합한다.
String[] exposureNames={"보통","스크린","곱하기","더하기"};
volatile File exposureChoice;
volatile boolean exposureChosen=false;
Photo exposureTarget;
Edit exposureTargetEdit;
boolean pendingSavePdf=false;
int exportFormat=0; // PNG / JPG / PDF
String resultSavePath(String path,String ext){
  String low=path.toLowerCase(java.util.Locale.ROOT);
  if(low.endsWith("."+ext) || (ext.equals("jpg") && low.endsWith(".jpeg")))return path;
  if(low.endsWith(".png") || low.endsWith(".jpg") || low.endsWith(".jpeg") || low.endsWith(".pdf"))path=path.substring(0,path.lastIndexOf('.'));
  return path+"."+ext;
}

void chooseExposureImage(){
  if(live || selected<0 || dialogOpen)return;
  exposureTarget=photos.get(selected);exposureTargetEdit=exposureTarget.edit;dialogOpen=true;
  try{selectInput("겹칠 JPG / PNG 사진 선택","exposureImageChosen");}
  catch(Exception ex){dialogOpen=false;message="합성 사진 선택 실패: "+ex.getMessage();}
}
void exposureImageChosen(File f){exposureChoice=f;exposureChosen=true;}
void pollExposureChoice(){
  if(!exposureChosen)return;
  exposureChosen=false;dialogOpen=false;File f=exposureChoice;
  Photo target=exposureTarget;Edit expected=exposureTargetEdit;exposureTarget=null;exposureTargetEdit=null;
  if(f==null){message="합성 사진 선택을 취소했습니다.";return;}
  if(target==null || !photos.contains(target) || target.edit!=expected){message="편집 대상이 바뀌어 합성 사진을 적용하지 않았습니다.";return;}
  try{
    if(!hasSupportedImageExt(f.getName()))throw new Exception("JPG 또는 PNG 사진을 선택하세요.");
    PImage img=loadImage(f.getAbsolutePath());
    if(img==null || img.width<1 || img.height<1)throw new Exception("이미지를 읽을 수 없습니다.");
    pushUndoSnapshot(target.edit);target.edit.exposureImage=img;target.edit.exposureName=f.getName();
    changed();message="다중 노출 사진 추가: "+f.getName();
  }catch(Exception ex){message="합성 사진 불러오기 실패: "+ex.getMessage();}
  catch(OutOfMemoryError ex){message="합성 사진이 너무 큽니다. 작은 사진으로 시도하세요.";}
}
void cycleExposurePhoto(){
  if(selected<0 || live)return;
  Edit e=currentEdit();int at=-1;
  for(int i=0;i<photos.size();i++)if(photos.get(i).original==e.exposureImage)at=i;
  for(int n=1;n<=photos.size();n++){
    int idx=(at+n)%photos.size();if(idx==selected)continue;
    pushUndoSnapshot(e);e.exposureImage=photos.get(idx).original;e.exposureName=photos.get(idx).name;
    changed();message="보관함 사진과 합성: "+e.exposureName;return;
  }
  message="다른 사진을 한 장 더 불러오거나 합성 사진 선택 버튼을 누르세요.";
}
int exposureSample(PImage src,Edit e,float u,float v){
  if(e.flip)u=1-u;
  float a=u,b=v;
  if(e.turns==1){a=v;b=1-u;}else if(e.turns==2){a=1-u;b=1-v;}else if(e.turns==3){a=1-v;b=u;}
  PImage over=e.exposureImage;
  float sc=e.exposureCover?max(src.width/(float)over.width,src.height/(float)over.height):min(src.width/(float)over.width,src.height/(float)over.height);
  float x=(a*src.width-(src.width-over.width*sc)/2)/sc,y=(b*src.height-(src.height-over.height*sc)/2)/sc;
  if(x<0 || y<0 || x>=over.width || y>=over.height)return 0;
  return over.pixels[constrain((int)y,0,over.height-1)*over.width+constrain((int)x,0,over.width-1)];
}
int mixExposure(int base,int top,float amount,int mode){
  float sa=((top>>>24)&255)/255.0f*amount,ba=((base>>>24)&255)/255.0f,alpha=sa+ba*(1-sa);
  if(sa<=0)return base;if(alpha<=0)return 0;
  int out=round(alpha*255)<<24;
  for(int shift=0;shift<=16;shift+=8){
    float cb=(base>>shift)&255,cs=(top>>shift)&255,blend=cs;
    if(mode==1)blend=255-(255-cb)*(255-cs)/255;
    else if(mode==2)blend=cb*cs/255;
    else if(mode==3)blend=min(255,cb+cs);
    // 알파가 있는 PNG도 가장자리에 검은 테두리가 생기지 않도록 선곱 후 정규화한다.
    float channel=(sa*(1-ba)*cs+sa*ba*blend+(1-sa)*ba*cb)/alpha;
    out|=round(constrain(channel,0,255))<<shift;
  }
  return out;
}
void beginPdfSave(){
  if(selected<0 || live || dialogOpen)return;
  try{
    pendingSave=collageMode>0?makeCollage(true):renderImage(photos.get(selected).original,currentEdit(),0,false);
    pendingSavePdf=true;dialogOpen=true;
    selectOutput("PDF 저장 위치","saveChosen",new File(sketchPath("studio_result.pdf")));
  }catch(Exception ex){dialogOpen=false;pendingSave=null;message="PDF 저장 준비 실패: "+ex.getMessage();}
  catch(OutOfMemoryError ex){dialogOpen=false;pendingSave=null;message="PDF 저장 메모리가 부족합니다.";}
}
void writePdfResult(PImage img,File target) throws Exception{
  File temp=File.createTempFile("studio-pdf-",".pdf",target.getAbsoluteFile().getParentFile());
  PGraphics pdf=null;
  try{
    // 사진 픽셀은 원본 해상도로 넣고, 종이 크기는 긴 변 최대 10인치(720pt)로 정한다.
    float scale=min(1,720.0f/max(img.width,img.height));
    int pw=max(1,round(img.width*scale)),ph=max(1,round(img.height*scale));
    pdf=createGraphics(pw,ph,PDF,temp.getAbsolutePath());pdf.beginDraw();pdf.background(255);
    pdf.image(img,0,0,pw,ph);pdf.endDraw();pdf.dispose();pdf=null;
    Files.move(temp.toPath(),target.toPath(),StandardCopyOption.REPLACE_EXISTING);
  }finally{if(pdf!=null)pdf.dispose();if(temp.exists())temp.delete();}
}
boolean effectAction(String id){
  if(id.startsWith("fx_sticker_")){
    pushUndoSnapshot(currentEdit());currentEdit().sticker=Integer.parseInt(id.substring(11));changed();return true;
  }
  if(id.equals("fx_rescan")){if(live)cameraEdit.faces=null;else if(selected>=0)photos.get(selected).edit.faces=null;lastFacePhoto=null;return true;}
  if(id.equals("fx_load")){chooseExposureImage();return true;}
  if(id.equals("fx_library")){cycleExposurePhoto();return true;}
  if(id.equals("fx_mode")){pushUndoSnapshot(currentEdit());currentEdit().exposureMode=(currentEdit().exposureMode+1)%4;changed();return true;}
  if(id.equals("fx_clear")){pushUndoSnapshot(currentEdit());currentEdit().exposureImage=null;currentEdit().exposureName="";changed();return true;}
  if(id.equals("fx_fit")){pushUndoSnapshot(currentEdit());currentEdit().exposureCover=!currentEdit().exposureCover;changed();return true;}
  return false;
}
