boolean countingDown=false;
long countdownStarted;
int countdownNumber=3;

void startCountdown(){
  if(!live || rawFrame==null || dialogOpen || captureReview){message="웹캠 화면이 준비된 뒤 촬영해 주세요.";return;}
  countingDown=true;countdownStarted=videoNow();countdownNumber=3;playStudioCue("beep");
  message="3초 뒤 촬영합니다. 촬영 버튼을 다시 누르면 취소됩니다.";
}
void cancelCountdown(boolean notify){
  if(countingDown){countingDown=false;if(notify)message="촬영을 취소했습니다. 웹캠과 최근 10초 기록은 계속됩니다.";}
}
void updateCountdown(){
  if(!countingDown)return;
  if(!live || rawFrame==null){cancelCountdown(true);return;}
  if(cameraTask!=null && System.nanoTime()-cameraTask.lastActivity>1500000000L){cancelCountdown(false);message="카메라 프레임이 지연되어 촬영을 취소했습니다.";return;}
  int remaining=3-(int)((videoNow()-countdownStarted)/1000);
  if(remaining<=0){countingDown=false;takePhotoNow();return;}
  if(remaining!=countdownNumber){countdownNumber=remaining;playStudioCue("beep");}
}
void takePhotoNow(){
  if(!live || rawFrame==null)return;
  playStudioCue("shutter");
  VideoClip shotClip=recordVideo?rollingVideoClip():null;
  if(shotClip!=null)latestVideoClip=shotClip;
  Photo p=new Photo(rawFrame.get(),"촬영 "+(photos.size()+1));p.edit=cameraEdit.copy();
  p.captured=true;p.captureClip=shotClip;
  photos.add(p);selected=photos.size()-1;listOffset=max(0,selected-4);
  stopCamera();uiMode=0;changed();reviewPhotoIndex=selected;reviewClip=shotClip;openCaptureReview();
  if(p.edit.sticker>0)queueFaceJob(new FaceJob(p.original,p,p.edit));
}
void drawCountdown(){
  // delay() 없이 시간을 비교하므로 카운트다운 동안에도 draw와 GIF 기록이 계속 실행된다.
  float px=imageX+imageW/2,py=imageY+imageH/2;
  noStroke();fill(0,175);ellipse(px,py,156,156);
  fill(236,255,249);textAlign(CENTER,CENTER);textSize(84);text(countdownNumber,px,py-7);
  textSize(14);text("포즈를 잡아 주세요",px,py+55);textAlign(LEFT,BASELINE);
}
