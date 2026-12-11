// 화면 배치만 담당한다. 사진 처리·촬영·저장은 기존 탭의 함수를 그대로 사용한다.
// B안: 큰 사진 + 아래 보관함 / C안: 네 컷 스트립 + 라이브 화면 + 큰 셔터.
final int UI_WIDTH=1440, UI_HEIGHT=900;
int uiMode=1, inspectorTab=0; // 내부 ID: 0 사진 편집 / 1 촬영 / 2 프레임 설정
int filterPage=0;
boolean autoFour=true, exportJpg=false;
PImage[] filterTiles=new PImage[filterNames.length];
boolean[] filterTileReady=new boolean[filterNames.length];
PImage filterTileSource;
Edit filterTileEdit;
boolean filterTileLive=false;
long filterTileTime=-10000;

int uiAccent(){return captureReview || uiMode!=0 ? 0xffffb98e : 0xffb9a3f7;}
int uiInk(){return 0xff171c28;}
void panel(float x,float y,float w,float h,int c){noStroke();fill(c);rect(x,y,w,h,14);}
void uiText(String value,float x,float y,float size,int c){fill(c);textSize(size);textAlign(LEFT,BASELINE);text(value,x,y);}
String fitText(String value,float available){
  if(value==null)return "";
  if(textWidth(value)<=available)return value;
  while(value.length()>0 && textWidth(value+"…")>available)value=value.substring(0,value.length()-1);
  return value+"…";
}
void updateUILayout(boolean modal){
  // 일반 화면과 기존 모달의 논리 좌표를 각각 화면에 맞춘다. 마우스도 같은 역변환을 쓴다.
  float logicalW=modal?1200:UI_WIDTH;
  uiScale=min(width/logicalW,height/(float)UI_HEIGHT);
  ox=(width-logicalW*uiScale)/2;oy=(height-UI_HEIGHT*uiScale)/2;
  mx=(mouseX-ox)/uiScale;my=(mouseY-oy)/uiScale;
}
void releaseControlGesture(){
  if((activeSlider!=null || activeKnob!=null) && sliderBefore!=null && !sliderBefore.sameAs(currentEdit()))pushUndoSnapshot(sliderBefore);
  activeSlider=null;activeKnob=null;sliderBefore=null;
}
void finishUISlider(){
  releaseControlGesture();lastSliderPreEdit=null;lastSliderClickId="";lastKnobId="";lastKnobBefore=null;
}
void setUIMode(int mode){
  finishUISlider();
  if(agentEnabled)stopGeneratedAgent("화면 전환으로 중지했습니다.");
  if(mode!=1)stopCamera();
  uiMode=mode;inspectorTab=0;showHelp=false;compare=draggingSplit=cropping=draggingCrop=false;
  filterPage=(mode==1?cameraEdit:currentEdit()).filter/9;
  if(selected<0 && !photos.isEmpty())selected=photos.size()-1;
  collageMode=0;
  if(mode==2){
    if(picks.isEmpty() && photos.size()>=4)for(int i=photos.size()-4;i<photos.size();i++)picks.add(i);
    collageMode=picks.size()==4?2:selected>=0?1:0;
    collageStrip=true;
    if(photos.isEmpty())message="사진을 불러오거나 촬영한 뒤 네 컷을 만들어 보세요.";
  }
  dirty=true;
}
void drawStudioUI(){
  updateUILayout(false);
  pushMatrix();translate(ox,oy);scale(uiScale);
  buttons.clear();sliders.clear();knobs.clear();
  drawStudioHeader();
  if(uiMode==1){drawCaptureStrip();drawStudioPreview(276,94,752,524);drawShutterControls();drawCaptureInspector();}
  else if(uiMode==0){drawEditorRail();drawStudioPreview(98,94,930,562);drawEditorToolbar();drawPhotoFilmstrip();drawEditInspector();}
  else {drawCollagePicker();drawStudioPreview(276,94,752,680);drawCollageFooter();drawCollageInspector();}
  noStroke();fill(21,26,38);rect(0,876,UI_WIDTH,24);
  fill(164,176,196);textSize(11);text(fitText(message,1384),24,893);
  popMatrix();
  if(showHelp || captureReview || textFilterOpen){
    // 캔버스 크기가 바뀌어도 모달 표시 위치와 버튼 클릭 좌표가 일치한다.
    noStroke();fill(0,115);rect(0,0,width,height);
    updateUILayout(true);pushMatrix();translate(ox,oy);scale(uiScale);
    if(showHelp){buttons.clear();sliders.clear();knobs.clear();drawHelpOverlay();}
    if(captureReview)drawCaptureReview();
    if(textFilterOpen)drawTextFilter();
    popMatrix();
  }
  if(dragHover && !captureReview && !textFilterOpen && !showHelp){
    updateUILayout(false);pushMatrix();translate(ox,oy);scale(uiScale);
    noStroke();fill(13,19,30,220);rect(0,78,UI_WIDTH,798);
    noFill();stroke(uiAccent());strokeWeight(3);rect(24,100,1392,752,14);noStroke();
    fill(238);textAlign(CENTER,CENTER);textSize(25);text("JPG · PNG 파일이나 사진 폴더를 여기에 놓으세요",720,450);textAlign(LEFT,BASELINE);
    popMatrix();
  }
}
void drawStudioHeader(){
  noStroke();fill(25,31,44);rect(0,0,UI_WIDTH,78);
  drawCameraIcon(40,37,30,uiAccent());
  uiText("나만의 필터 스튜디오",70,39,22,0xfff4f3f7);
  uiText("MY FILTER STUDIO",71,59,10,0xff8f9bb1);
  String[] tabs={"촬영","사진 편집","프레임 설정"};int[] modes={1,0,2};
  for(int i=0;i<3;i++)button("ui_mode_"+modes[i],tabs[i],420+i*156,18,148,42,uiMode==modes[i],true);
  if(uiMode==1){
    button("help","?",1106,18,38,42,false,true);
    button("soundtoggle",soundEnabled?"소리 ON":"소리 OFF",1156,18,92,42,soundEnabled,true);
    button("import","사진 불러오기",1260,18,156,42,false,true);
  }else{
    button("help","?",916,18,38,42,false,true);
    button("soundtoggle",soundEnabled?"소리 ON":"소리 OFF",966,18,92,42,soundEnabled,true);
    button("import","사진 불러오기",1070,18,146,42,false,true);
    boolean save=selected>=0 && !live && (uiMode==0 || collageMode>0);
    button("ui_format",exportFormat==2?"PDF":exportJpg?"JPG":"PNG",1228,18,66,42,false,save);
    button("ui_save","저장",1306,18,110,42,true,save);
  }
}
void drawCameraIcon(float x,float y,float size,int c){
  pushStyle();noFill();stroke(c);strokeWeight(max(1.6f,size/13));rect(x-size*.52f,y-size*.33f,size*1.04f,size*.72f,size*.12f);
  line(x-size*.25f,y-size*.34f,x-size*.15f,y-size*.49f);line(x-size*.15f,y-size*.49f,x+size*.15f,y-size*.49f);line(x+size*.15f,y-size*.49f,x+size*.25f,y-size*.34f);
  ellipse(x,y+size*.02f,size*.39f,size*.39f);popStyle();
}
void drawStudioPreview(float x,float y,float w,float h){
  panel(x,y,w,h,0xff0d121c);imageW=imageH=0;
  PImage shown=uiMode==1 && !live?null:preview;
  if(uiMode==2 && collageMode==0)shown=null;
  if(shown!=null){
    float s=min((w-24)/shown.width,(h-24)/shown.height);
    imageW=shown.width*s;imageH=shown.height*s;imageX=x+(w-imageW)/2;imageY=y+(h-imageH)/2;
    image(shown,imageX,imageY,imageW,imageH);
    if(compare && uiMode==0 && compareBefore!=null)drawSplitCompare();
    if(draggingCrop)drawCropBox();
    drawBoothOverlay();if(countingDown)drawCountdown();
    if(uiMode==1 && boothActive)drawBoothReplay(x+16,y+h-184);
  }else{
    drawCameraIcon(x+w/2,y+h*.41f,65,0xff637086);
    fill(225,229,237);textAlign(CENTER,CENTER);textSize(23);
    String heading=uiMode==1?(live?"카메라에 연결하고 있어요":"나만의 순간을 담아 보세요"):uiMode==2?"네 컷에 담을 사진을 선택하세요":"사진을 불러와 편집을 시작하세요";
    text(heading,x+w/2,y+h*.58f);
    fill(138,151,174);textSize(13);text(uiMode==1?"아래 카메라 버튼으로 웹캠을 켜 주세요":"상단 사진 불러오기 · 파일과 폴더 드래그 앤 드롭",x+w/2,y+h*.66f);textAlign(LEFT,BASELINE);
    if(uiMode==1 && !live)button("device","카메라 선택 "+(devices.length==0?"· 장치 검색":(deviceIndex+1)+" / "+devices.length),x+w/2-128,y+h*.78f,256,36,false,true);
  }
  if(uiMode==1){
    panel(x+16,y+16,live?100:124,28,0xdf202736);
    fill(live && rawFrame!=null?0xff6cdda1:0xff96a0b2);ellipse(x+30,y+30,8,8);
    uiText(live?(rawFrame==null?"연결 중":"LIVE"):"카메라 OFF",x+42,y+35,12,0xfff2f3f6);
    if(live)button("camera",rawFrame==null?"연결 취소":"웹캠 끄기",x+w-136,y+16,120,28,false,true);
  }else{
    panel(x+14,y+14,min(w-28,320),26,0xdf202736);
    fill(190,201,218);textSize(11);text(fitText(uiMode==2?"네 컷 합성 미리보기":selected>=0?photos.get(selected).name:"PHOTO PREVIEW",290),x+26,y+32);
  }
}
ArrayList<Integer> captureStripPhotos(){
  ArrayList<Integer> ids=new ArrayList<Integer>();
  if(boothActive)ids.addAll(boothPicks);
  else if(!picks.isEmpty())ids.addAll(picks);
  else for(int i=max(0,photos.size()-4);i<photos.size();i++)ids.add(i);
  return ids;
}
void coverImage(PImage img,float x,float y,float w,float h){
  float s=max(w/img.width,h/img.height),sw=w/s,sh=h/s;
  int left=max(0,floor((img.width-sw)/2)),top=max(0,floor((img.height-sh)/2));
  image(img,x,y,w,h,left,top,min(img.width,ceil(left+sw)),min(img.height,ceil(top+sh)));
}
void drawCaptureStrip(){
  panel(16,94,244,764,0xfff6efe3);uiText("촬영한 사진",36,128,19,uiInk());
  ArrayList<Integer> ids=captureStripPhotos();
  for(int i=0;i<4;i++){
    float y=148+i*138;
    if(i<ids.size()){
      int idx=ids.get(i);Photo p=photos.get(idx);
      button("ui_photo_"+idx,"",36,y,204,126,false,!boothActive);
      coverImage(p.liveThumb(),40,y+4,196,118);
    }else{
      panel(36,y,204,126,0xffe7e0d6);
      fill(162,153,142);textAlign(CENTER,CENTER);textSize(25);text(i+1,138,y+53);textSize(12);text("촬영을 기다리고 있어요",138,y+83);textAlign(LEFT,BASELINE);
    }
  }
  for(int i=0;i<4;i++){fill(i<ids.size()?uiAccent():0xffddd7cf);ellipse(90+i*32,723,23,23);fill(uiInk());textAlign(CENTER,CENTER);textSize(11);text(i+1,90+i*32,722);textAlign(LEFT,BASELINE);}
  fill(uiInk());textAlign(CENTER,CENTER);textSize(18);text("오늘의 기록",138,764);textAlign(LEFT,BASELINE);
  button("ui_mode_2","프레임 설정  >",32,800,212,40,true,!photos.isEmpty());
}
void drawShutterControls(){
  button("ui_single","한 장",440,638,204,42,!autoFour,true);
  button("ui_four","자동 네 컷",656,638,204,42,autoFour,true);
  String id=boothActive?"booth_now":countingDown?"capture":live?"ui_shutter":"camera";
  boolean ready=!live || rawFrame!=null;
  button(id,"",602,706,100,100,true,ready);
  drawCameraIcon(652,755,38,uiInk());
  button(boothActive?"booth":"back",boothActive?"네 컷 취소":"촬영/GIF 확인",292,742,148,36,false,boothActive || (!live && canReviewPhoto(selected)));
  button("exportvideo",videoBusy?"GIF 저장 중…":"GIF 저장",864,742,148,36,false,videoReady() && !videoBusy);
  fill(242,241,244);textAlign(CENTER,CENTER);textSize(21);
  text(boothActive?"지금 "+(boothCount+1)+"컷 촬영":countingDown?"촬영 취소":!live?"웹캠 켜기":rawFrame==null?"연결 중…":"촬영 시작",652,831);
  fill(151,165,186);textSize(12);text(autoFour?"컷마다 최대 10초 · 버튼/Space로 즉시 촬영 · ESC로 취소":"3초 뒤 한 장 촬영 · GIF 4배속 고정",652,857);textAlign(LEFT,BASELINE);
}
void drawFilterGrid(boolean compact){
  updateFilterTiles();Edit e=uiMode==1?cameraEdit:currentEdit();
  boolean ok=uiMode==1?live && rawFrame!=null:editable() && !live && collageMode==0;
  float y0=compact?196:198,step=compact?98:112,hh=compact?90:104;
  for(int slot=0;slot<9;slot++){
    int i=filterPage*9+slot;if(i>=filterNames.length)break;
    float x=1064+(slot%3)*116,y=y0+(slot/3)*step;
    button("f"+i,"",x,y,108,hh,e.filter==i,ok && (i!=GENERATED_FILTER || e.generatedRecipe!=null));
    if(filterTiles[i]!=null)coverImage(filterTiles[i],x+4,y+4,100,hh-29);
    else{fill(61+i*2,68+i*2,82+i*2);rect(x+4,y+4,100,hh-29,4);}
    fill(e.filter==i && ok && studioActionAllowed("f"+i)?uiInk():0xffe2e6ed);textAlign(CENTER,CENTER);textSize(12);
    text(fitText(filterNames[i],100),x+54,y+hh-13);textAlign(LEFT,BASELINE);
  }
  float pageY=compact?490:546;int pages=(filterNames.length+8)/9;
  button("ui_filter_prev","< 이전",1064,pageY,88,28,false,filterPage>0);
  uiText((filterPage+1)+" / "+pages+" · 총 "+filterNames.length+"종",1172,pageY+19,12,0xffa6b4cb);
  button("ui_filter_next","다음 >",1316,pageY,88,28,false,filterPage+1<pages);
}
void updateFilterTiles(){
  PImage src=uiMode==1?rawFrame:selected>=0?photos.get(selected).original:null;
  if(src==null){if(filterTileSource!=null){filterTiles=new PImage[filterNames.length];filterTileSource=null;filterTileEdit=null;filterTileReady=new boolean[filterNames.length];}return;}
  Edit e=uiMode==1?cameraEdit:currentEdit();long now=videoNow();
  // 카메라는 최대 초당 1회 견본을 갱신하고, 새 페이지는 즉시 생성한다.
  boolean same=filterTileEdit!=null && e.sameAs(filterTileEdit) && filterTileLive==live;
  boolean fresh=same && (live?now-filterTileTime<1000:src==filterTileSource);
  if(!fresh){
    if((!live && src!=filterTileSource) || (filterTileEdit!=null && e.filter!=filterTileEdit.filter))filterPage=e.filter/9;
    filterTileReady=new boolean[filterNames.length];filterTileSource=src;filterTileEdit=e.copy();filterTileLive=live;filterTileTime=now;
  }
  boolean ready=true;for(int i=filterPage*9;i<min(filterNames.length,filterPage*9+9);i++)if(!filterTileReady[i])ready=false;
  if(ready)return;
  // 보이는 페이지의 필터 견본만 작은 이미지로 만든다. 전체 원본은 복사하지 않는다.
  // 고해상도 원본 전체를 복사하지 않고 축소본을 직접 만든다.
  PImage small=renderImage(src,new Edit(),180,false);
  for(int i=filterPage*9;i<min(filterNames.length,filterPage*9+9);i++){Edit sample=e.copy();sample.filter=i;filterTiles[i]=renderImage(small,sample,120,false);filterTileReady[i]=true;}
}
void drawInspectorTabs(String heading){
  uiText(heading,1064,125,19,0xfff0f1f6);
  String[] labels={"필터","보정","효과","AI 생성"},ids={"ui_filters","ui_adjust","ui_effects","ui_agent"};
  for(int i=0;i<4;i++)button(ids[i],labels[i],1064+i*87,142,79,38,inspectorTab==i,true);
}
void drawCaptureInspector(){
  panel(1044,94,380,474,0xff242c3b);drawInspectorTabs("촬영 설정");
  if(inspectorTab==0){
    drawFilterGrid(true);
    button("textfilter","문장으로 설정",1064,528,340,28,false,live && rawFrame!=null);
  }
  else if(inspectorTab==1)drawAdjustmentSliders(true);
  else if(inspectorTab==2)drawEffectsInspector(true);
  else drawGeneratedAgentInspector(true);
  panel(1044,582,380,148,0xff242c3b);uiText("촬영 전 GIF 기록",1064,612,17,0xffedf0f5);
  button("recordvideo",recordVideo?"ON":"OFF",1330,594,74,28,recordVideo,!videoBusy);
  VideoClip clip=availableVideoClip();float secs=clip==null?0:clip.durationMs()/1000.0f;
  uiText(live && recordVideo?"최근 "+nf(secs,1,1)+" / 10초":videoReady()?"저장할 GIF 기록이 있어요":"웹캠을 켜면 최근 10초를 기록해요",1064,640,11,0xffaebbd0);
  fill(65,75,93);rect(1064,651,340,5,3);fill(uiAccent());rect(1064,651,340*min(1,secs/10),5,3);
  panel(1064,670,340,32,0xff353f50);uiText("GIF 미리보기 · 저장: 4배속 고정",1080,691,12,0xffe1e6ef);
  panel(1044,744,380,114,0xff242c3b);uiText("촬영 소리",1064,775,17,0xffedf0f5);
  button("soundtoggle",soundEnabled?"ON":"OFF",1330,756,74,28,soundEnabled,true);
  uiKnob("soundvolume","음량",soundVolume,0,1,1122,814,24,true);
  drawSoundPulse(1260,814,24);uiText("오디오 반응",1320,832,10,0xffa6b4cb);
}
void drawAdjustmentSliders(boolean compact){
  Edit e=uiMode==1?cameraEdit:currentEdit();boolean ok=uiMode==1?live && rawFrame!=null:editable() && !live;
  float start=compact?202:212,gap=compact?55:60;
  uiSlider("brightness","밝기",e.brightness,-100,100,1064,start,340,ok);
  uiSlider("contrast","대비",e.contrast,.2f,2.5f,1064,start+gap,340,ok);
  uiSlider("saturation","채도",e.saturation,0,2,1064,start+gap*2,340,ok);
  uiSlider("strength","필터 강도",e.strength,0,1,1064,start+gap*3,340,ok);
  uiSlider("pixel",e.filter==7?"망점 크기 (% 폭)":"픽셀 크기 (% 폭)",e.pixel,.3f,5,1064,start+gap*4,340,ok && (e.filter==4 || e.filter==7));
  if(compact){
    button("photostamp",e.dateStamp?"필름날짜 ON":"필름날짜 OFF",1064,470,164,30,e.dateStamp,ok);button("reset","설정 초기화",1240,470,164,30,false,ok);
    button("flip","좌우 반전",1064,510,164,36,e.flip,ok);button("rotate","90도 회전",1240,510,164,36,false,ok);
  }
}
void drawEditorRail(){
  panel(16,94,66,764,0xff1c2331);
  String[] ids={"ui_adjust","crop","rotate","compare","reset"},labels={"보정","자르기","회전","비교","초기화"};
  for(int i=0;i<ids.length;i++)button(ids[i],labels[i],22,112+i*72,54,54,ids[i].equals("crop")?cropping:ids[i].equals("compare")?compare:false,selected>=0);
}
void drawEditorToolbar(){
  boolean ok=selected>=0 && !live;
  button("compare",compare?"비교 종료":"원본 비교",98,674,144,40,compare,ok && !cropping);
  button("crop","자르기",254,674,112,40,cropping,ok);
  button("rotate","회전",378,674,112,40,false,ok && !cropping);
  button("flip","좌우 반전",502,674,128,40,currentEdit().flip,ok && !cropping);
  button("undo","실행 취소",642,674,112,40,false,ok && currentUndo().size()>0 && !cropping);
  button("redo","다시 실행",766,674,112,40,false,ok && currentRedo().size()>0 && !cropping);
  button("ui_review","GIF 미리보기",890,674,138,40,false,canReviewPhoto(selected) && !cropping);
}
void drawPhotoFilmstrip(){
  panel(98,736,930,122,0xff202735);uiText("사진 "+photos.size()+"장 · 썸네일을 눌러 편집",114,759,12,0xffc7cfdd);
  button("prev","<",916,744,40,24,false,listOffset>0);button("next",">",968,744,40,24,false,listOffset+5<photos.size());
  for(int i=0;i<5;i++){
    int idx=listOffset+i;if(idx>=photos.size())break;Photo p=photos.get(idx);float x=114+i*156;
    button("ui_photo_"+idx,"",x,776,144,60,idx==selected,true);coverImage(p.liveThumb(),x+4,780,136,52);
    fill(idx==selected?uiAccent():0xffc7cfdd);textSize(10);text(fitText(p.name+(p.captureClip!=null?" · GIF":""),116),x,852);
    button("ui_delete_"+idx,"×",x+126,840,18,16,false,true);
  }
  button("import","+ 사진 추가",894,778,118,56,false,true);
}
void drawEditInspector(){
  panel(1044,94,380,764,0xff242c3b);drawInspectorTabs("사진 편집");
  boolean ok=selected>=0 && !live;Edit e=currentEdit();
  if(inspectorTab==0){
    drawFilterGrid(false);
    uiKnob("strength","필터 강도",e.strength,0,1,1120,656,30,ok);
    if(e.filter==4 || e.filter==7)uiSlider("pixel",e.filter==7?"망점 크기":"픽셀 크기",e.pixel,.3f,5,1192,642,212,ok);
    else {uiText("원형 다이얼로 강도 조절",1192,651,11,0xffa6b4cb);uiText("더블클릭: 기본값",1192,676,11,0xffa6b4cb);}
    textSize(19);uiText(fitText(e.filter==GENERATED_FILTER && e.generatedRecipe!=null?e.generatedRecipe.name:filterNames[e.filter],340),1064,742,19,0xffe5dcff);
    fill(169,185,207);textSize(12);text(filterDescriptions[e.filter],1064,763,340,42);
    uiText("1~9: 현재 페이지 필터 · 더블클릭: 강도 초기화",1064,829,11,0xffa6b4cb);
  }else if(inspectorTab==1){
    drawAdjustmentSliders(false);
    uiText("슬라이더 더블클릭: 기본값으로 복귀",1064,543,11,0xffa6b4cb);
    button("photostamp",e.dateStamp?"필름날짜 ON":"필름날짜 OFF",1064,568,164,38,e.dateStamp,ok && !cropping);
    button("reset","사진 초기화",1240,568,164,38,false,ok);
    button("ratio","자르기 비율: "+ratioNames[ratioIndex],1064,634,340,38,cropping,cropping);
    button("applycrop","자르기 적용",1064,686,164,38,true,cropping && draggingCrop);
    button("cancelcrop","자르기 취소",1240,686,164,38,false,cropping);
    uiText(cropping?"중앙 사진 위에서 영역을 드래그하세요":"아래 자르기 버튼으로 영역을 정할 수 있어요",1064,757,11,0xffa6b4cb);
  }else if(inspectorTab==2)drawEffectsInspector(false);
  else drawGeneratedAgentInspector(false);
}
void drawCollagePicker(){
  panel(16,94,244,764,0xff202735);uiText("네 컷 사진 선택",36,128,19,0xfff0f1f6);
  uiText("번호 순서대로 배치 · "+picks.size()+" / 4",36,151,12,0xffa6b4cb);
  for(int i=0;i<5;i++){
    int idx=listOffset+i;if(idx>=photos.size())break;Photo p=photos.get(idx);float y=174+i*116;
    button("ui_pick_"+idx,"",32,y,212,104,picks.contains(idx),true);coverImage(p.liveThumb(),72,y+6,164,70);
    fill(picks.contains(idx)?uiInk():0xffd9e0ec);textSize(11);text(fitText(p.name,192),40,y+94);
    fill(picks.contains(idx)?uiInk():0xff8c9bb3);textAlign(CENTER,CENTER);textSize(15);text(picks.contains(idx)?""+(picks.indexOf(idx)+1):"+",51,y+41);textAlign(LEFT,BASELINE);
  }
  button("prev","< 이전",32,792,100,40,false,listOffset>0);button("next","다음 >",144,792,100,40,false,listOffset+5<photos.size());
}
void drawCollageInspector(){
  panel(1044,94,380,764,0xff242c3b);uiText("프레임 설정",1064,128,20,0xfff0f1f6);
  boolean ok=selected>=0;uiText("사진 구성",1064,168,12,0xffa6b4cb);
  button("collage1","한 장 × 4필터",1064,184,164,38,collageMode==1,ok);button("collage4","선택한 네 장",1240,184,164,38,collageMode==2,picks.size()==4);
  uiText("레이아웃 · 프레임",1064,264,12,0xffa6b4cb);
  button("layout",collageStrip?"1×4 세로":"2×2 격자",1064,282,164,38,collageStrip,ok);button("filmframe",collageFilm?"필름 프레임":"기본 프레임",1240,282,164,38,collageFilm,ok);
  button("cellfit",collageCover?"사진 꽉 채우기":"사진 비율 맞춤",1064,332,340,38,collageCover,ok);
  button("margin","여백: "+(int)margin,1064,382,164,38,false,ok);button("paper","배경색 변경",1240,382,164,38,false,ok);
  uiText("문구 · 날짜",1064,467,12,0xffa6b4cb);
  button("stamp",collageStamp?"하단 스탬프 ON":"하단 스탬프 OFF",1064,484,340,38,collageStamp,ok);
  button("caption","문구 입력…",1064,534,340,38,false,ok && collageStamp);
  button("captionpreset","추천 문구",1064,584,164,38,false,ok && collageStamp);button("captionreset","문구 초기화",1240,584,164,38,false,ok && collageStamp && !isDefaultCaption());
  button("datefmt","날짜: "+dateModeLabel(),1064,634,340,38,false,ok && collageStamp);
  fill(178,190,210);textSize(12);text(currentStampSummary(),1064,699,340,58);
  button("ui_save","프레임 사진 저장",1064,800,340,40,true,collageMode>0);
}
void drawCollageFooter(){
  button("ui_mode_0","사진 편집으로",276,792,164,40,false,true);
  button("ui_review","GIF 미리보기",452,792,164,40,false,canReviewFrame());
  button("exportvideo",videoBusy?"GIF 저장 중…":"GIF 저장",628,792,164,40,false,currentViewVideoClip()!=null && !videoBusy);
  panel(804,792,112,40,0xff303a4c);uiText("4배속 고정",818,817,13,0xffd9e0ec);
  fill(157,174,196);textSize(12);text("저장 전 GIF 확인 · 사진/프레임 편집은 정지 사진에 적용됩니다",276,858);
}
void drawEffectsInspector(boolean compact){
  Edit e=uiMode==1?cameraEdit:currentEdit();boolean ok=uiMode==1?live && rawFrame!=null:selected>=0 && !live;
  uiText("얼굴을 따라가는 스티커",1064,213,16,0xffe9edf5);
  String[] labels={"없음","고양이","왕관","안경"};
  for(int i=0;i<4;i++)button("fx_sticker_"+i,labels[i],1064+i*87,230,79,34,e.sticker==i,ok);
  fill(170,185,207);textSize(11);
  String info=e.sticker==0?"스티커를 선택하면 정면 얼굴을 찾습니다.":faceWorker!=null && faceWorker.failure!=null?"OpenCV 오류 · README 설치 안내 확인":e.faces==null?"얼굴을 찾는 중…":e.faces.length==0?"얼굴 0개 · 정면 사진을 사용해 주세요":"검출한 얼굴 "+e.faces.length+"개";
  text(info,1064,293);
  button("fx_rescan","다시 찾기",1296,278,108,28,false,ok && e.sticker>0);
  uiSlider("stickerscale","스티커 크기",e.stickerScale,.6f,1.8f,1064,324,340,ok && e.sticker>0);
  if(compact){
    fill(158,174,196);textSize(12);text("검출은 별도 스레드에서 처리합니다.\n촬영 사진과 GIF에도 스티커가 반영됩니다.",1064,410,340,64);
    uiText("사진 두 장 합성은 사진 편집 > 효과에서",1064,520,11,0xffa6b4cb);return;
  }
  uiText("사진 두 장 · 다중 노출",1064,397,16,0xffe9edf5);
  button("fx_load","합성 사진 선택",1064,416,164,38,false,ok);
  button("fx_library","보관함 사진",1240,416,164,38,false,ok && photos.size()>1);
  fill(169,185,207);textSize(11);text(fitText(e.exposureImage==null?"겹칠 사진을 선택하세요":e.exposureName,340),1064,476);
  boolean blend=ok && e.exposureImage!=null;
  button("fx_mode","방식: "+exposureNames[e.exposureMode],1064,490,164,36,false,blend);
  button("fx_clear","합성 해제",1240,490,164,36,false,blend);
  uiKnob("exposureopacity","겹침 강도",e.exposureOpacity,0,1,1120,581,30,blend);
  button("fx_fit",e.exposureCover?"겹칠 사진: 꽉 채우기":"겹칠 사진: 비율 맞춤",1192,546,212,36,e.exposureCover,blend);
  uiText("사진의 원본은 바뀌지 않습니다",1192,609,11,0xffa6b4cb);
  panel(1064,652,340,136,0xff141c29);
  if(e.exposureImage!=null){float s=min(320.0f/e.exposureImage.width,116.0f/e.exposureImage.height);image(e.exposureImage,1234-e.exposureImage.width*s/2,720-e.exposureImage.height*s/2,e.exposureImage.width*s,e.exposureImage.height*s);}
  else {fill(109,126,151);textAlign(CENTER,CENTER);textSize(13);text("두 번째 사진 미리보기",1234,720);textAlign(LEFT,BASELINE);}
  uiText("회전·자르기·고해상도 저장에도 같은 합성 적용",1064,827,11,0xffa6b4cb);
}
boolean uiAction(String id){
  if(id.equals("ui_review")){if(uiMode==2)openFrameCaptureReview();else openCaptureReview();return true;}
  if(id.startsWith("ui_mode_")){setUIMode(id.charAt(8)-'0');return true;}
  if(id.equals("ui_filters") || id.equals("ui_adjust") || id.equals("ui_effects") || id.equals("ui_agent")){finishUISlider();inspectorTab=id.equals("ui_filters")?0:id.equals("ui_adjust")?1:id.equals("ui_effects")?2:3;return true;}
  if(id.equals("ui_single") || id.equals("ui_four")){autoFour=id.equals("ui_four");return true;}
  if(id.equals("ui_shutter")){finishUISlider();action(autoFour?"booth":"capture");return true;}
  if(id.equals("ui_format")){exportFormat=(exportFormat+1)%3;exportJpg=exportFormat==1;message="저장 형식: "+(exportFormat==2?"PDF":exportJpg?"JPG":"PNG");return true;}
  if(id.equals("ui_save")){if(exportFormat==2)beginPdfSave();else beginSave(exportJpg);return true;}
  if(id.equals("ui_filter_prev") || id.equals("ui_filter_next")){finishUISlider();filterPage=constrain(filterPage+(id.equals("ui_filter_next")?1:-1),0,(filterNames.length-1)/9);return true;}
  if(id.startsWith("ui_speed_")){message="GIF는 4배속 고정입니다.";return true;}
  if(id.startsWith("ui_photo_")){finishUISlider();stopCamera();selectPhotoByIndex(Integer.parseInt(id.substring(9)));uiMode=0;return true;}
  if(id.startsWith("ui_delete_")){finishUISlider();deletePhoto(Integer.parseInt(id.substring(10)));return true;}
  if(id.startsWith("ui_pick_")){togglePickForPhoto(Integer.parseInt(id.substring(8)));if(picks.size()==4){collageMode=2;dirty=true;}else if(collageMode==0 && selected>=0){collageMode=1;dirty=true;}return true;}
  return false;
}
