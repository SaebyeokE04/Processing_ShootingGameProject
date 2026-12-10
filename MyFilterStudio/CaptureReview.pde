boolean captureReview=false,reviewShowGif=false;
int reviewPhotoIndex=-1;
PImage reviewPhoto;
VideoClip reviewClip;
GifPlayback reviewPlayback;

void openCaptureReview(){
  if(selected<0 || selected!=reviewPhotoIndex)return;
  try{
    Photo shot=photos.get(selected);
    reviewPhoto=renderImage(shot.original,shot.edit,1000,false);
    reviewPlayback=reviewClip==null?null:new GifPlayback(reviewClip,videoSpeed,videoNow());
    reviewShowGif=reviewPlayback!=null;captureReview=true;activeSlider=null;
    if(studioSound!=null)studioSound.wantMusic=musicWanted && soundEnabled;
    message=reviewPlayback==null?"사진 촬영 완료. 저장 전 사진을 확인하세요. GIF 기록은 확보되지 않았습니다.":"촬영 완료. 사진과 움직이는 GIF를 확인한 뒤 저장하세요.";
  }catch(Exception ex){message="촬영 미리보기 실패: "+ex.getMessage();}
}
void closeCaptureReview(){captureReview=false;reviewPlayback=null;reviewPhoto=null;if(studioSound!=null)studioSound.wantMusic=false;}
void reviewAction(String id){
  if(id.equals("reviewphoto"))reviewShowGif=false;
  else if(id.equals("reviewgif") && reviewPlayback!=null)reviewShowGif=true;
  else if(id.equals("reviewpause") && reviewPlayback!=null)reviewPlayback.togglePause(videoNow());
  else if(id.equals("reviewrestart") && reviewPlayback!=null)reviewPlayback.restart(videoNow());
  else if(id.equals("reviewclose"))closeCaptureReview();
  else if(id.equals("reviewretake")){closeCaptureReview();startCamera();}
  else if(id.equals("reviewpng"))beginSave(false);
}
void drawCaptureReview(){
  // 모달에 표시한 버튼만 입력 대상으로 남겨 뒤쪽 편집 도구의 오동작을 막는다.
  buttons.clear();sliders.clear();
  noStroke();fill(0,185);rect(0,0,1200,900);
  fill(25,32,45);rect(180,90,840,730,14);
  fill(235);textSize(21);text("촬영 결과 미리보기",208,128);
  fill(153,173,193);textSize(12);text("저장은 아래 버튼을 눌러 위치를 선택한 뒤 진행합니다.",208,148);
  button("reviewphoto","촬영 사진",208,160,170,30,!reviewShowGif,true);
  button("reviewgif","움직이는 GIF",388,160,170,30,reviewShowGif,reviewPlayback!=null);
  fill(9,13,20);rect(208,202,784,324,8);
  PImage shown=reviewPhoto;
  if(reviewShowGif && reviewPlayback!=null){
    shown=reviewPlayback.imageAt(videoNow());
    if(reviewPlayback.error!=null)message="GIF 미리보기 실패: "+reviewPlayback.error;
  }
  if(shown!=null){
    float s=min(760.0f/shown.width,300.0f/shown.height);
    image(shown,600-shown.width*s/2,364-shown.height*s/2,shown.width*s,shown.height*s);
  }
  boolean gif=reviewShowGif && reviewPlayback!=null;
  if(gif){
    fill(72,203,173);rect(208,532,784*reviewPlayback.position(videoNow())/(reviewPlayback.timing.totalCs*10.0f),3);
  }
  button("reviewpause",gif && reviewPlayback.paused?"재생":"일시정지",208,540,112,32,false,gif);
  button("reviewrestart","처음부터",330,540,112,32,false,gif);
  button("videospeed","배속: "+videoSpeed+"배",452,540,112,32,false,gif && !videoBusy);
  fill(176,198,214);textSize(12);
  text(gif?nf(reviewPlayback.position(videoNow())/1000.0f,1,2)+" / "+nf(reviewPlayback.timing.totalCs/100.0f,1,2)+"초 · 반복 재생":"사진은 원본 해상도로 저장됩니다.",584,560);
  drawReviewSoundControls();
  fill(140,158,181);textSize(12);text(reviewClip==null?"GIF를 함께 보려면 영상 기록 ON 상태에서 잠시 기다린 뒤 촬영하세요.":"GIF는 기록 당시 필터를 사용합니다. 배속을 바꾸면 처음부터 재생합니다.",208,692);
  button("reviewclose","사진 편집",208,710,130,36,false,!dialogOpen);
  button("reviewretake","다시 촬영",348,710,130,36,false,!dialogOpen);
  button("reviewpng","사진 PNG 저장",602,710,172,36,false,!dialogOpen);
  button("exportvideo",videoBusy?"GIF 저장 중…":"GIF 저장",784,710,208,36,false,reviewClip!=null && !videoBusy && !dialogOpen);
  fill(190,216,222);textSize(12);text(message,208,766,784,44);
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
