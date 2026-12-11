boolean captureReview=false,reviewShowGif=false;
int reviewPhotoIndex=-1;
PImage reviewPhoto;
VideoClip reviewClip;
GifPlayback reviewPlayback;
ArrayList<Photo> reviewPhotos=new ArrayList<Photo>();
CaptureSession reviewSession;
Photo reviewFocusedPhoto;
boolean reviewWhole=false;
int reviewReturnMode=0;

boolean canReviewPhoto(int index){return index>=0 && index<photos.size() && (photos.get(index).captured || index==reviewPhotoIndex);}
ArrayList<Photo> frameReviewPhotos(){
  ArrayList<Photo> result=new ArrayList<Photo>();
  if(collageMode==2 && picks.size()==4){for(int index:picks)if(index>=0 && index<photos.size())result.add(photos.get(index));}
  else if(selected>=0 && selected<photos.size())result.add(photos.get(selected));
  return result;
}
CaptureSession commonCaptureSession(ArrayList<Photo> items){
  if(items.size()!=4)return null;
  CaptureSession session=items.get(0).captureSession;if(session==null)return null;
  for(Photo p:items)if(p.captureSession!=session)return null;
  return session;
}
boolean canReviewFrame(){for(Photo p:frameReviewPhotos())if(p.captured)return true;return false;}
VideoClip photoReviewClip(Photo p){return p.captured?p.captureClip:photos.indexOf(p)==reviewPhotoIndex?reviewClip:null;}
VideoClip frameVideoClip(){
  ArrayList<Photo> items=frameReviewPhotos();CaptureSession session=commonCaptureSession(items);
  if(session!=null && session.clip!=null)return session.clip;
  if(selected>=0 && items.contains(photos.get(selected)) && photos.get(selected).captureClip!=null)return photos.get(selected).captureClip;
  for(Photo p:items)if(p.captureClip!=null)return p.captureClip;
  return null;
}
VideoClip currentViewVideoClip(){
  if(captureReview)return reviewClip;
  if(live)return recordVideo?rollingVideoClip():null;
  if(uiMode==2)return frameVideoClip();
  if(uiMode==0)return selected>=0?photoReviewClip(photos.get(selected)):null;
  return availableVideoClip();
}

void openCaptureReview(){
  if(!canReviewPhoto(selected) || live || dialogOpen || cropping)return;
  ArrayList<Photo> items=new ArrayList<Photo>();Photo shot=photos.get(selected);
  if(shot.captureSession!=null){for(Photo p:photos)if(p.captureSession==shot.captureSession)items.add(p);}
  else items.add(shot);
  startCaptureReview(items,false);
}
void openFrameCaptureReview(){
  if(live || dialogOpen || !canReviewFrame()){message="선택한 사진에는 촬영 GIF 기록이 없습니다.";return;}
  startCaptureReview(frameReviewPhotos(),true);
}
void startCaptureReview(ArrayList<Photo> items,boolean preferWhole){
  if(items.isEmpty())return;
  finishUISlider();reviewReturnMode=uiMode;reviewPhotos=items;reviewSession=commonCaptureSession(items);
  try{
    captureReview=true;activeSlider=null;
    if(preferWhole && items.size()==4 && reviewSession!=null)selectWholeReview();
    else{
      int at=selected>=0?items.indexOf(photos.get(selected)):-1;
      if(at<0 || (preferWhole && photoReviewClip(items.get(at))==null)){
        at=0;for(int i=0;i<items.size();i++)if(photoReviewClip(items.get(i))!=null){at=i;break;}
      }
      selectReviewCut(at);
    }
    if(studioSound!=null)studioSound.wantMusic=musicWanted && soundEnabled;
    message=reviewPlayback==null?"사진 촬영 완료. 저장 전 사진을 확인하세요. GIF 기록은 확보되지 않았습니다.":"촬영 완료. 사진과 움직이는 GIF를 확인한 뒤 저장하세요.";
  }catch(Exception ex){closeCaptureReview();message="촬영 미리보기 실패: "+ex.getMessage();}
  catch(OutOfMemoryError ex){closeCaptureReview();message="미리보기 메모리가 부족합니다. 작은 사진으로 다시 시도하세요.";}
}
void selectReviewCut(int index){
  if(index<0 || index>=reviewPhotos.size())return;
  Photo shot=reviewPhotos.get(index);VideoClip clip=photoReviewClip(shot);
  reviewWhole=false;reviewFocusedPhoto=shot;reviewPhotoIndex=photos.indexOf(shot);reviewClip=clip;
  refreshReviewStill();restartReviewPlayback();
}
void selectWholeReview(){
  if(reviewPhotos.size()!=4)return;
  reviewWhole=true;reviewFocusedPhoto=null;reviewClip=reviewSession==null?null:reviewSession.clip;
  refreshReviewStill();restartReviewPlayback();
}
void restartReviewPlayback(){reviewPlayback=reviewClip==null?null:new GifPlayback(reviewClip,videoSpeed,videoNow());reviewShowGif=reviewPlayback!=null;}
PImage renderReviewStill(boolean high){
  if(!reviewWhole)return reviewFocusedPhoto==null?null:renderImage(reviewFocusedPhoto.original,reviewFocusedPhoto.edit,high?0:1000,false);
  ArrayList<Integer> oldPicks=picks;int oldMode=collageMode;
  try{
    picks=new ArrayList<Integer>();for(Photo p:reviewPhotos){int index=photos.indexOf(p);if(index<0)throw new IllegalStateException("촬영 사진이 삭제되었습니다.");picks.add(index);}
    collageMode=2;return makeCollage(high);
  }finally{picks=oldPicks;collageMode=oldMode;}
}
void refreshReviewStill(){if(captureReview)reviewPhoto=renderReviewStill(false);}
void beginReviewPngSave(){
  if(dialogOpen || !captureReview)return;
  try{
    pendingSave=renderReviewStill(true);pendingSavePdf=false;saveJpg=false;dialogOpen=true;
    selectOutput("미리보기 사진 PNG 저장 위치","saveChosen",new File(sketchPath("studio_result.png")));
  }catch(Exception ex){pendingSave=null;dialogOpen=false;message="사진 저장 준비 실패: "+ex.getMessage();}
  catch(OutOfMemoryError ex){pendingSave=null;dialogOpen=false;message="저장 메모리가 부족합니다.";}
}
void closeCaptureReview(){captureReview=false;reviewPlayback=null;reviewPhoto=null;reviewFocusedPhoto=null;reviewPhotos.clear();reviewSession=null;reviewWhole=false;if(studioSound!=null)studioSound.wantMusic=false;}
void reviewAction(String id){
  if(id.equals("reviewphoto"))reviewShowGif=false;
  else if(id.equals("reviewgif") && reviewPlayback!=null)reviewShowGif=true;
  else if(id.equals("reviewpause") && reviewPlayback!=null)reviewPlayback.togglePause(videoNow());
  else if(id.equals("reviewrestart") && reviewPlayback!=null)reviewPlayback.restart(videoNow());
  else if(id.equals("reviewwhole"))selectWholeReview();
  else if(id.startsWith("reviewcut_")){try{selectReviewCut(Integer.parseInt(id.substring(10)));}catch(NumberFormatException ex){}}
  else if(id.equals("reviewclose"))closeCaptureReview();
  else if(id.equals("reviewretake")){closeCaptureReview();startCamera();}
  else if(id.equals("reviewpng"))beginReviewPngSave();
}
void drawCaptureReview(){
  // 모달에 표시한 버튼만 입력 대상으로 남겨 뒤쪽 편집 도구의 오동작을 막는다.
  buttons.clear();sliders.clear();knobs.clear();
  noStroke();fill(0,185);rect(0,0,1200,900);
  fill(25,32,45);rect(180,90,840,730,14);
  fill(235);textSize(21);text("촬영 결과 미리보기",208,128);
  fill(153,173,193);textSize(12);text("저장은 아래 버튼을 눌러 위치를 선택한 뒤 진행합니다.",208,148);
  button("reviewphoto",reviewWhole?"네 컷 사진":"촬영 사진",208,160,170,30,!reviewShowGif,true);
  button("reviewgif","움직이는 GIF",388,160,170,30,reviewShowGif,reviewPlayback!=null);
  if(reviewPhotos.size()>1){
    button("reviewwhole","전체",600,160,72,30,reviewWhole,reviewPhotos.size()==4);
    for(int i=0;i<reviewPhotos.size();i++)button("reviewcut_"+i,(reviewPhotos.get(i).captureOrder>0?reviewPhotos.get(i).captureOrder:i+1)+"컷",680+i*80,160,72,30,!reviewWhole && reviewFocusedPhoto==reviewPhotos.get(i),true);
  }
  fill(9,13,20);rect(208,202,784,284,8);
  PImage shown=reviewPhoto;
  if(reviewShowGif && reviewPlayback!=null){
    shown=reviewPlayback.imageAt(videoNow());
    if(reviewPlayback.error!=null)message="GIF 미리보기 실패: "+reviewPlayback.error;
  }
  if(shown!=null){
    float s=min(760.0f/shown.width,260.0f/shown.height);
    image(shown,600-shown.width*s/2,344-shown.height*s/2,shown.width*s,shown.height*s);
  }
  boolean gif=reviewShowGif && reviewPlayback!=null;
  if(gif){
    fill(uiAccent());rect(208,492,784*reviewPlayback.position(videoNow())/(reviewPlayback.timing.totalCs*10.0f),3);
  }
  button("reviewpause",gif && reviewPlayback.paused?"재생":"일시정지",208,504,112,32,false,gif);
  button("reviewrestart","처음부터",330,504,112,32,false,gif);
  noStroke();fill(48,58,76);rect(452,504,112,32,8);fill(210,220,235);textSize(13);text("4배속 고정",464,525);
  fill(176,198,214);textSize(12);
  text(gif?nf(reviewPlayback.position(videoNow())/1000.0f,1,2)+" / "+nf(reviewPlayback.timing.totalCs/100.0f,1,2)+"초 · 반복 재생":"사진은 원본 해상도로 저장됩니다.",584,525);
  drawReviewSoundControls();
  fill(140,158,181);textSize(12);text(reviewClip==null?"이 선택에는 GIF 기록이 없습니다. 기록 ON 상태에서 촬영한 컷을 선택하세요.":(reviewWhole?"네 컷 전체":boothSegmentLabel(reviewFocusedPhoto==null?0:reviewFocusedPhoto.captureOrder))+" · 4배속 · GIF는 촬영 당시 모습으로 유지됩니다.",208,701);
  button("reviewclose",reviewReturnMode==2?"프레임 설정":reviewReturnMode==1?"촬영 화면":"사진 편집",208,718,130,36,false,!dialogOpen);
  button("reviewretake","다시 촬영",348,718,130,36,false,!dialogOpen);
  button("reviewpng",reviewWhole?"네 컷 PNG 저장":"사진 PNG 저장",602,718,172,36,false,!dialogOpen);
  button("exportvideo",videoBusy?"GIF 저장 중…":"GIF 저장",784,718,208,36,false,reviewClip!=null && !videoBusy && !dialogOpen);
  fill(190,216,222);textSize(12);text(message,208,778,784,44);
}

String boothSegmentLabel(int order){return order<=0?"촬영 전 기록":order==1?"1컷 촬영 전":(order-1)+"→"+order+"컷 사이";}
void drawBoothReplay(float x,float y){
  if(boothReplay==null)return;
  pushStyle();noStroke();fill(18,25,37,245);rect(x,y,216,168,9);
  fill(255,192,151);textSize(11);textAlign(LEFT,BASELINE);text(boothSegmentLabel(boothReplayCut)+" GIF · 4배속",x+10,y+19);
  PImage frame=boothReplay.imageAt(videoNow());
  if(frame!=null){float s=min(196.0f/frame.width,132.0f/frame.height);image(frame,x+108-frame.width*s/2,y+96-frame.height*s/2,frame.width*s,frame.height*s);}
  else {fill(165);text("GIF 기록이 준비되지 않았습니다",x+10,y+96);}
  popStyle();
}

class GifPlayback{
  final ArrayList<RecordedFrame> frames;
  final GifTiming timing;
  final java.awt.image.IndexColorModel palette=gifPalette();
  long started,offset=0;
  boolean paused=false;
  int decodedIndex=-1;
  PImage decodedImage;
  String error;
  GifPlayback(VideoClip clip,int speed,long now){frames=clip.timeline();timing=new GifTiming(frames.size(),VIDEO_SAMPLE_FPS*speed);started=now;}
  long position(long now){return Math.floorMod(offset+(paused?0:Math.max(0L,now-started)),timing.totalCs*10L);}
  void togglePause(long now){offset=position(now);started=now;paused=!paused;}
  void restart(long now){offset=0;started=now;paused=false;}
  int frameIndex(long now){return timing.frameAt(position(now));}
  PImage imageAt(long now){
    int index=frameIndex(now);
    if(index==decodedIndex || error!=null)return decodedImage;
    try{
      // 파일을 만들지 않고 메모리의 촬영 프레임으로 저장 GIF와 같은 256색 화면을 재현한다.
      BufferedImage source=ImageIO.read(new java.io.ByteArrayInputStream(frames.get(index*timing.stride).jpeg));
      if(source==null)throw new java.io.IOException("촬영 프레임을 읽을 수 없습니다.");
      BufferedImage indexed=gifIndexedImage(source,palette);
      PImage next=createImage(indexed.getWidth(),indexed.getHeight(),RGB);next.loadPixels();
      indexed.getRGB(0,0,next.width,next.height,next.pixels,0,next.width);next.updatePixels();
      decodedImage=next;decodedIndex=index;
    }catch(Exception ex){error=ex.getMessage();}
    return decodedImage;
  }
}
