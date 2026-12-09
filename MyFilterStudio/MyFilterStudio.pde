import processing.video.*;
import java.io.File;
import java.awt.image.BufferedImage;
import javax.imageio.ImageIO;
import java.nio.file.Files;
import java.nio.file.StandardCopyOption;

// 나만의 필터 스튜디오 — Processing 4 / Java mode
ArrayList<Photo> photos = new ArrayList<Photo>();
ArrayList<Integer> picks = new ArrayList<Integer>();
String[] filterNames = {"원본", "흑백", "세피아", "필름", "픽셀아트", "만화풍", "색수차"};
int selected = -1, listOffset = 0, collageMode = 0, bgIndex = 0;
boolean collageStrip = false, collageStamp = true;
int[] paper = {0xfff4f0e8, 0xff171a22, 0xffe9cbd6, 0xffbcd8d5};
float margin = 32, uiScale = 1, ox, oy, mx, my;
boolean live = false, compare = false, cropping = false, draggingCrop = false;
float splitPos = 0.5f;
boolean draggingSplit = false;
PImage compareBefore;
boolean dirty = true, dialogOpen = false;
boolean boothActive = false;
int boothCount = 0, boothDelayMs = 3000, boothNextShotMs = 0, flashUntilMs = 0;
ArrayList<Integer> boothPicks = new ArrayList<Integer>();
String uiFontName = "SansSerif";
float cropAX, cropAY, cropBX, cropBY;
int ratioIndex = 0;
String[] ratioNames = {"자유", "1:1", "4:3", "16:9", "3:4"};
float[] ratios = {0, 1, 4.0f/3, 16.0f/9, 3.0f/4};
CameraTask cameraTask;
String[] devices = new String[0];
int deviceIndex = 0;
PImage rawFrame, preview;
Edit cameraEdit = new Edit();
ArrayList<Edit> camUndo = new ArrayList<Edit>(), camRedo = new ArrayList<Edit>();
Edit sliderBefore = null;
Preset[] presets = new Preset[3];
int nextPresetSlot = 0;
volatile File inputChoice, outputChoice;
volatile boolean inputDone = false, outputDone = false;
String message = "사진을 불러오거나 웹캠을 켜서 시작하세요.";
ArrayList<Button> buttons = new ArrayList<Button>();
ArrayList<Slider> sliders = new ArrayList<Slider>();
Slider activeSlider;
float imageX, imageY, imageW, imageH;

void settings() { size(1100, 825); pixelDensity(1); }
void setup() {
  surface.setTitle("나만의 필터 스튜디오 | My Filter Studio");
  surface.setResizable(true);
  String fontName = "SansSerif";
  String[] fonts = PFont.list();
  String[] preferred = {"Malgun Gothic", "맑은 고딕", "Noto Sans CJK KR", "NanumGothic", "Dialog"};
  outer: for (String candidate : preferred) for (String f : fonts) if (f.equals(candidate)) { fontName = f; break outer; }
  uiFontName = fontName;
  textFont(createFont(fontName, 14, true));
  loadPresets();
  frameRate(30);
}

void draw() {
  handleFiles();
  pollCamera();
  updateBooth();
  if (dirty) refreshPreview();
  background(13, 16, 23);
  uiScale = min(width/1200.0f, height/900.0f);
  ox = (width-1200*uiScale)/2; oy = (height-900*uiScale)/2;
  mx = (mouseX-ox)/uiScale; my = (mouseY-oy)/uiScale;
  pushMatrix(); translate(ox, oy); scale(uiScale);
  buttons.clear(); sliders.clear();
  noStroke(); fill(23, 28, 39); rect(0, 0, 1200, 80);
  fill(239); textSize(22); text("나만의 필터 스튜디오", 22, 31);
  fill(141, 155, 177); textSize(12); text("MY FILTER STUDIO  /  JAVA EDITION", 23, 55);
  button("import", "사진 불러오기", 330, 21, 126, 38, false, !dialogOpen && !boothActive);
  button("camera", live?(rawFrame==null?"연결 취소":"웹캠 끄기"):"웹캠 켜기", 466, 21, 116, 38, live, !dialogOpen);
  button("capture", "촬영", 592, 21, 76, 38, false, live && rawFrame!=null && !boothActive);
  button("booth", boothActive ? "4컷 취소" : "4컷 자동촬영", 678, 21, 122, 38, boothActive, live && rawFrame!=null && !dialogOpen);
  button("undo", "실행취소", 810, 21, 64, 38, false, editable() && collageMode==0 && !boothActive && currentUndo().size()>0);
  button("redo", "다시실행", 880, 21, 64, 38, false, editable() && collageMode==0 && !boothActive && currentRedo().size()>0);
  button("savepng", "PNG 저장", 954, 21, 106, 38, false, preview!=null && !live && !dialogOpen);
  button("savejpg", "JPG 저장", 1070, 21, 106, 38, false, preview!=null && !live && !dialogOpen);
  fill(20, 24, 34); rect(14, 96, 190, 720, 12); rect(900, 96, 286, 720, 12);
  fill(218); textSize(15); text("사진 보관함  "+photos.size(), 28, 122);
  fill(145, 157, 177); textSize(11); text("왼쪽 작은 칸: 네 컷 선택 (최대 4)", 26, 144);
  drawPhotoList();
  button("prev", "▲", 26, 772, 78, 28, false, listOffset>0);
  button("next", "▼", 112, 772, 78, 28, false, listOffset+5<photos.size());
  fill(155, 169, 189); textSize(13);
  String title = live ? "LIVE  ·  "+(rawFrame==null?"카메라 연결 중":"실시간 미리보기") : collageMode>0?"네 컷 합성 미리보기" : selected>=0?photos.get(selected).name:"PHOTO PREVIEW";
  if(title.length()>50)title=title.substring(0,48)+"…";
  text(title, 224, 120);
  fill(10, 13, 19); rect(220, 138, 662, 570, 10);
  PImage shown = preview;
  imageW=imageH=0;
  if (shown!=null) {
    float s = min(638.0f/shown.width, 546.0f/shown.height);
    imageW=shown.width*s; imageH=shown.height*s;
    imageX=551-imageW/2; imageY=423-imageH/2;
    image(shown, imageX, imageY, imageW, imageH);
    if (compare && !live && collageMode==0 && selected>=0 && compareBefore!=null) drawSplitCompare();
    if (draggingCrop) drawCropBox();
    drawBoothOverlay();
  } else { fill(126, 140, 164); textAlign(CENTER); textSize(18); text("사진 불러오기 또는 웹캠 켜기", 551, 407); textSize(12); text("JPG / PNG · 원본을 보존하는 편집", 551, 435); textAlign(LEFT); }
  if (collageMode > 0) {
    button("back", "← 사진 편집으로", 224, 724, 130, 34, false, true);
    button("layout", collageStrip ? "레이아웃: 1×4 세로" : "레이아웃: 2×2 격자", 364, 724, 152, 34, collageStrip, true);
    button("stamp", collageStamp ? "날짜 스탬프: 켜짐" : "날짜 스탬프: 꺼짐", 526, 724, 152, 34, collageStamp, true);
  } else {
    button("compare", compare?"분할 비교 끄기":"원본 분할비교", 224, 724, 110, 34, compare, selected>=0 && !live && !cropping);
    button("savepreset", "★ 프리셋 저장", 344, 724, 108, 34, false, editable() && !cropping);
    for (int p = 0; p < presets.length; p++) {
      String pLbl = presets[p] == null ? "프리셋 " + (p + 1) + " (빈칸)" : (p + 1) + ": " + presets[p].label;
      button("preset" + p, pLbl, 460 + p * 102, 724, 96, 34, false, editable() && !cropping && presets[p] != null);
    }
    button("clearpreset", "프리셋 비우기", 768, 724, 108, 34, false, hasAnyPreset() && !cropping);
  }
  fill(142, 159, 180); textSize(12); text(cropping?"미리보기에서 드래그 → 자르기 적용. 비율은 오른쪽에서 선택합니다.":compare?"미리보기 위 세로 구분선을 좌우로 드래그해 원본과 편집 결과를 비교하세요.":"미리보기는 축소 처리 · 저장은 원본 해상도 재처리", 224, 786);
  drawTools();
  fill(23, 28, 39); rect(14, 830, 1172, 54, 10);
  fill(190, 216, 222); textSize(13); text(message, 28, 851, 1142, 30);
  popMatrix();
}

Edit currentEdit() { return live ? cameraEdit : selected>=0 ? photos.get(selected).edit : cameraEdit; }
boolean editable() { return live || selected>=0; }
void changed() { dirty=true; collageMode=0; }

void refreshPreview() {
  dirty=false;
  try {
    if (collageMode>0) { preview=makeCollage(false); compareBefore=null; }
    else if (live) { preview=rawFrame==null?null:renderImage(rawFrame, cameraEdit, 800, false); compareBefore=null; }
    else if (selected<0) { preview=null; compareBefore=null; }
    else {
      Edit e = currentEdit();
      preview = renderImage(photos.get(selected).original, e, 1000, cropping);
      if (compare && !cropping) {
        Edit neutral = e.copy();
        neutral.filter = 0; neutral.brightness = 0; neutral.contrast = 1; neutral.saturation = 1; neutral.strength = 1;
        compareBefore = renderImage(photos.get(selected).original, neutral, 1000, false);
      } else {
        compareBefore = null;
      }
    }
  } catch (Exception ex) { message="미리보기 실패: "+ex.getMessage(); }
}

void drawPhotoList() {
  for (int row=0; row<5; row++) {
    int i=listOffset+row; if(i>=photos.size()) break;
    Photo p=photos.get(i); float y=158+row*120;
    fill(i==selected && !live?color(43, 78, 87):color(31, 37, 50)); rect(24,y,170,112,8);
    float s=min(124.0f/p.thumb.width,76.0f/p.thumb.height);
    image(p.thumb,110-p.thumb.width*s/2,y+7,p.thumb.width*s,p.thumb.height*s);
    fill(picks.contains(i)?color(72,205,178):color(68,77,94)); rect(29,y+10,20,20,4);
    if(picks.contains(i)) { fill(12,30,34); textSize(12); text(""+(picks.indexOf(i)+1),35,y+25); }
    boolean delHover = !boothActive && mx>=168 && mx<=188 && my>=y+10 && my<=y+30;
    fill(delHover ? color(210,72,82) : color(58,66,82)); rect(168,y+10,20,20,4);
    fill(delHover ? color(255) : color(195,205,220)); textSize(12); textAlign(CENTER,CENTER); text("×",178,y+19); textAlign(LEFT,BASELINE);
    fill(219); textSize(11); String n=p.name; if(n.length()>21)n=n.substring(0,19)+"…"; text(n,31,y+101);
  }
}

void drawTools() {
  Edit e=currentEdit(); boolean ok=editable() && collageMode==0;
  fill(224); textSize(15); text("필터 & 세부 편집", 918, 124);
  for(int i=0;i<6;i++) button("f"+i,filterNames[i],918+(i%3)*86,138+(i/3)*36,80,30,e.filter==i,ok);
  button("f6","색수차 (RGB Shift)",918,210,252,30,e.filter==6,ok);
  slider("brightness","밝기",e.brightness,-100,100,265,ok);
  slider("contrast","대비",e.contrast,0,2,318,ok);
  slider("saturation","채도",e.saturation,0,2,371,ok);
  slider("strength","필터 강도",e.strength,0,1,424,ok);
  slider("pixel","픽셀 크기 (% 폭)",e.pixel,0.3f,5,477,ok && e.filter==4);
  button("flip","좌우 반전",918,526,122,30,e.flip,ok && !cropping);
  button("rotate","90° 회전",1048,526,122,30,false,ok && !cropping);
  button("crop","자르기 영역",918,564,122,30,cropping,ok && !live);
  button("ratio",ratioNames[ratioIndex],1048,564,122,30,false,cropping);
  button("applycrop","자르기 적용",918,602,122,30,false,cropping && draggingCrop);
  button("cancelcrop","취소",1048,602,122,30,false,cropping);
  button("reset","현재 사진 초기화",918,640,252,30,false,ok);
  fill(177); textSize(12); text("네 컷 · 선택 "+picks.size()+" / 4",918,696);
  button("collage1","한 장 × 4필터",918,706,122,30,collageMode==1,selected>=0 && !live);
  button("collage4","선택한 네 장",1048,706,122,30,collageMode==2,picks.size()==4 && !live);
  button("margin","여백: "+(int)margin,918,744,122,28,false,collageMode>0);
  button("paper","배경색 변경",1048,744,122,28,false,collageMode>0);
  button("device","카메라 선택 "+(devices.length==0?"(검색 전)":(deviceIndex+1)+"/"+devices.length),918,780,252,26,false,!live);
}

void mousePressed() {
  for(Button b:buttons) if(b.enabled && b.hit(mx,my)) { action(b.id); return; }
  for(Slider s:sliders) if(s.enabled && s.hit(mx,my)) { sliderBefore=currentEdit().copy(); activeSlider=s; setSlider(s); return; }
  if(mx>=24 && mx<194 && my>=158 && my<758) {
    int row=(int)((my-158)/120), i=listOffset+row;
    float localY=(my-158)-row*120;
    if(i<photos.size()) {
      if(!boothActive && mx>=168 && mx<=188 && localY>=10 && localY<=30) { deletePhoto(i); return; }
      if(mx<52) { if(picks.contains(i))picks.remove((Integer)i); else if(picks.size()<4)picks.add(i); else message="네 장까지 선택할 수 있습니다."; if(collageMode==2){if(picks.size()!=4)collageMode=0;dirty=true;} }
      else { cancelBooth(null); stopCamera(); selected=i; compare=draggingSplit=cropping=draggingCrop=false; changed(); }
    } return;
  }
  if(compare && !live && collageMode==0 && !cropping && imageW>0 && mx>=imageX && mx<=imageX+imageW && my>=imageY && my<=imageY+imageH) {
    draggingSplit=true;
    splitPos=constrain((mx-imageX)/imageW, 0.02f, 0.98f);
    return;
  }
  if(cropping && imageW>0 && mx>=imageX && mx<=imageX+imageW && my>=imageY && my<=imageY+imageH) {
    cropAX=(mx-imageX)/imageW; cropAY=(my-imageY)/imageH;
    cropBX=cropAX; cropBY=cropAY; draggingCrop=true;
  }
}
void mouseDragged() {
  mx=(mouseX-ox)/uiScale; my=(mouseY-oy)/uiScale;
  if(activeSlider!=null) setSlider(activeSlider);
  else if(draggingSplit && imageW>0) {
    splitPos=constrain((mx-imageX)/imageW, 0.02f, 0.98f);
  }
  else if(cropping && draggingCrop) {
    cropBX=constrain((mx-imageX)/imageW,0,1); cropBY=constrain((my-imageY)/imageH,0,1);
    float ratio=ratios[ratioIndex];
    if(ratio>0) {
      float dx=cropBX-cropAX, dy=cropBY-cropAY;
      float w=abs(dx), h=abs(dy), nr=ratio*imageH/imageW;
      w=min(w,h*nr); h=w/nr;
      cropBX=cropAX+(dx<0?-w:w); cropBY=cropAY+(dy<0?-h:h);
    }
  }
}
void mouseReleased() {
  if (activeSlider != null && sliderBefore != null) {
    if (!sliderBefore.sameAs(currentEdit())) pushUndoSnapshot(sliderBefore);
    sliderBefore = null;
  }
  activeSlider=null;
  draggingSplit=false;
}
void keyPressed() {
  if (dialogOpen || boothActive) return;
  boolean ctrl = (keyEvent != null) && (keyEvent.isControlDown() || keyEvent.isMetaDown());
  if (ctrl && (keyCode == 'Z' || key == 26)) {
    if (keyEvent.isShiftDown()) doRedo(); else doUndo();
  } else if (ctrl && (keyCode == 'Y' || key == 25)) {
    doRedo();
  }
}
void mouseWheel(processing.event.MouseEvent event) {
  if(mx<204)listOffset=constrain(listOffset+(int)event.getCount(),0,max(0,photos.size()-5));
}

void action(String id) {
  if(id.equals("import")) { cancelBooth(null); dialogOpen=true; selectInput("JPG 또는 PNG 사진 선택", "photoChosen"); }
  else if(id.equals("camera")) { if(live){cancelBooth(null);stopCamera();changed();}else startCamera(); }
  else if(id.equals("capture")) {
    Photo p=new Photo(rawFrame.get(),"촬영 "+(photos.size()+1)); p.edit=cameraEdit.copy();
    photos.add(p); selected=photos.size()-1; listOffset=max(0,selected-4); stopCamera(); changed(); message="촬영한 원본 프레임과 편집 설정을 사진 목록에 추가했습니다.";
  }
  else if(id.equals("booth")) {
    if (boothActive) { cancelBooth("4컷 자동촬영을 취소했습니다."); }
    else if (live && rawFrame != null) {
      boothActive = true; boothCount = 0; boothPicks.clear();
      boothNextShotMs = millis() + boothDelayMs;
      message = "4컷 자동촬영 시작! 3초마다 4장을 연속 촬영합니다.";
    }
  }
  else if(id.equals("undo")) doUndo();
  else if(id.equals("redo")) doRedo();
  else if(id.equals("savepreset")) saveCurrentPreset();
  else if(id.startsWith("preset")) applySavedPreset(id.charAt(6) - '0');
  else if(id.equals("clearpreset")) clearAllPresets();
  else if(id.startsWith("save")) beginSave(id.equals("savejpg"));
  else if(id.length()==2 && id.charAt(0)=='f') {
    int nf=id.charAt(1)-'0';
    if(currentEdit().filter!=nf){ pushUndoSnapshot(currentEdit()); currentEdit().filter=nf; changed(); }
  }
  else if(id.equals("flip")) { pushUndoSnapshot(currentEdit()); currentEdit().flip=!currentEdit().flip; currentEdit().clearCrop(); changed(); }
  else if(id.equals("rotate")) { pushUndoSnapshot(currentEdit()); currentEdit().turns=(currentEdit().turns+1)%4; currentEdit().clearCrop(); changed(); }
  else if(id.equals("reset")) {
    Edit def=new Edit();
    if(!currentEdit().sameAs(def)){ pushUndoSnapshot(currentEdit()); if(live)cameraEdit=def;else photos.get(selected).edit=def; }
    cropping=draggingCrop=false;changed();
  }
  else if(id.equals("compare")) {
    compare=!compare; draggingSplit=false;
    if(compare){ splitPos=0.5f; message="분할 비교 모드: 세로 구분선을 좌우로 드래그해 원본과 비교하세요."; }
    dirty=true;
  }
  else if(id.equals("crop")) { cropping=!cropping; draggingCrop=false; compare=false;dirty=true; }
  else if(id.equals("ratio")) {ratioIndex=(ratioIndex+1)%ratios.length;draggingCrop=false;}
  else if(id.equals("cancelcrop")) {cropping=draggingCrop=false;dirty=true;}
  else if(id.equals("applycrop")) {
    if(abs(cropBX-cropAX)*imageW<5 || abs(cropBY-cropAY)*imageH<5) {message="자르기 영역이 너무 작습니다. 다시 드래그하세요.";return;}
    pushUndoSnapshot(currentEdit());
    Edit e=currentEdit();e.cx=min(cropAX,cropBX);e.cy=min(cropAY,cropBY);e.cw=abs(cropBX-cropAX);e.ch=abs(cropBY-cropAY);
    cropping=draggingCrop=false;changed();
  }
  else if(id.equals("prev"))listOffset=max(0,listOffset-5);
  else if(id.equals("next"))listOffset=min(max(0,photos.size()-5),listOffset+5);
  else if(id.equals("back"))changed();
  else if(id.equals("collage1") || id.equals("collage4")) {collageMode=id.equals("collage1")?1:2;cropping=draggingCrop=compare=false;dirty=true;}
  else if(id.equals("layout")) {collageStrip=!collageStrip;dirty=true;}
  else if(id.equals("stamp")) {collageStamp=!collageStamp;dirty=true;}
  else if(id.equals("margin")) {margin=margin>=80?0:margin+16;dirty=true;}
  else if(id.equals("paper")) {bgIndex=(bgIndex+1)%paper.length;dirty=true;}
  else if(id.equals("device")) {
    if(devices.length>0){deviceIndex=(deviceIndex+1)%devices.length;message="카메라: "+devices[deviceIndex];}
    else beginCameraTask(true);
  }
}

void drawCropBox() {
  noFill(); stroke(80,236,196); strokeWeight(2);
  rect(imageX+min(cropAX,cropBX)*imageW,imageY+min(cropAY,cropBY)*imageH,abs(cropBX-cropAX)*imageW,abs(cropBY-cropAY)*imageH);
  noStroke();
}

void drawSplitCompare() {
  float splitX = imageX + imageW * splitPos;
  float leftW = imageW * splitPos;
  int srcSplitPx = constrain(round(compareBefore.width * splitPos), 1, compareBefore.width);
  PImage leftSlice = compareBefore.get(0, 0, srcSplitPx, compareBefore.height);
  image(leftSlice, imageX, imageY, leftW, imageH);
  // 구분선 및 드래그 핸들
  boolean hover = draggingSplit || (abs(mx - splitX) < 18 && my >= imageY && my <= imageY + imageH);
  stroke(255, 235); strokeWeight(2);
  line(splitX, imageY, splitX, imageY + imageH);
  noStroke();
  float handleY = imageY + imageH / 2.0f;
  fill(hover ? color(75, 208, 178) : color(20, 26, 38, 220));
  stroke(255, 230); strokeWeight(1.8f);
  ellipse(splitX, handleY, 32, 32);
  noStroke();
  fill(hover ? color(12, 24, 28) : color(245));
  textAlign(CENTER, CENTER); textSize(11);
  text("◀▶", splitX, handleY - 1);
  // BEFORE / AFTER 라벨
  if (leftW > 88) {
    fill(12, 16, 24, 185); rect(imageX + 10, imageY + 10, 82, 24, 6);
    fill(235); textSize(11); text("BEFORE 원본", imageX + 51, imageY + 22);
  }
  if (imageW - leftW > 88) {
    fill(12, 16, 24, 185); rect(imageX + imageW - 92, imageY + 10, 82, 24, 6);
    fill(80, 236, 196); textSize(11); text("AFTER 편집", imageX + imageW - 51, imageY + 22);
  }
  textAlign(LEFT, BASELINE);
}

void cancelBooth(String msg) {
  if (!boothActive) return;
  boothActive = false;
  boothCount = 0;
  boothPicks.clear();
  if (msg != null) message = msg;
}

void updateBooth() {
  if (!boothActive) return;
  if (!live || rawFrame == null) {
    cancelBooth("웹캠 연결이 끊겨 4컷 자동촬영을 중단했습니다.");
    return;
  }
  if (millis() >= boothNextShotMs) {
    Photo p = new Photo(rawFrame.get(), "포토부스 " + (photos.size() + 1));
    p.edit = cameraEdit.copy();
    photos.add(p);
    int idx = photos.size() - 1;
    boothPicks.add(idx);
    selected = idx;
    listOffset = max(0, selected - 4);
    boothCount++;
    flashUntilMs = millis() + 300;
    if (boothCount < 4) {
      boothNextShotMs = millis() + boothDelayMs;
      message = "포토부스 " + boothCount + " / 4 촬영 완료! 다음 컷을 준비하세요.";
    } else {
      boothActive = false;
      picks.clear();
      picks.addAll(boothPicks);
      boothPicks.clear();
      stopCamera();
      collageMode = 2;
      collageStrip = true;
      collageStamp = true;
      cropping = draggingCrop = compare = false;
      dirty = true;
      message = "4컷 자동촬영 완료! 1×4 인생네컷 미리보기를 확인하고 저장하세요.";
    }
  }
}

void drawBoothOverlay() {
  if (imageW <= 0 || imageH <= 0) return;
  int now = millis();
  if (boothActive) {
    int remMs = max(0, boothNextShotMs - now);
    int sec = max(1, (remMs + 999) / 1000);
    float prog = constrain(remMs / (float)boothDelayMs, 0, 1);
    float cx = imageX + imageW / 2, cy = imageY + imageH / 2;
    // 상단 진행 배지
    noStroke(); fill(13, 18, 28, 200); rect(cx - 105, imageY + 14, 210, 32, 16);
    fill(80, 236, 196); textAlign(CENTER, CENTER); textSize(13);
    text("포토부스 자동촬영  " + (boothCount + 1) + " / 4", cx, imageY + 30);
    // 중앙 카운트다운 원형 링
    fill(10, 14, 22, 175); ellipse(cx, cy, 118, 118);
    noFill(); stroke(65, 80, 102, 180); strokeWeight(5); ellipse(cx, cy, 106, 106);
    stroke(80, 236, 196); arc(cx, cy, 106, 106, -HALF_PI, -HALF_PI + TWO_PI * prog);
    noStroke(); fill(250); textSize(48); text(str(sec), cx, cy - 3);
    // 하단 4컷 진행 점
    for (int i = 0; i < 4; i++) {
      fill(i < boothCount ? color(80, 236, 196) : i == boothCount ? color(255) : color(110, 125, 148, 180));
      ellipse(cx - 36 + i * 24, imageY + imageH - 22, 10, 10);
    }
    textAlign(LEFT, BASELINE);
  }
  if (now < flashUntilMs) {
    float alpha = map(flashUntilMs - now, 0, 300, 0, 220);
    noStroke(); fill(255, alpha);
    rect(imageX, imageY, imageW, imageH);
  }
}

ArrayList<Edit> currentUndo() { return live ? camUndo : selected >= 0 ? photos.get(selected).undoStack : camUndo; }
ArrayList<Edit> currentRedo() { return live ? camRedo : selected >= 0 ? photos.get(selected).redoStack : camRedo; }

void pushUndoSnapshot(Edit before) {
  if (before == null) return;
  ArrayList<Edit> u = currentUndo(), r = currentRedo();
  if (!u.isEmpty() && u.get(u.size() - 1).sameAs(before)) return;
  u.add(before.copy());
  if (u.size() > 40) u.remove(0);
  r.clear();
}

void doUndo() {
  if (!editable() || collageMode > 0) return;
  ArrayList<Edit> u = currentUndo(), r = currentRedo();
  if (u.isEmpty()) return;
  r.add(currentEdit().copy());
  Edit prev = u.remove(u.size() - 1);
  if (live) cameraEdit = prev; else photos.get(selected).edit = prev;
  cropping = draggingCrop = false;
  changed();
  message = "실행 취소 (남은 기록 " + u.size() + "단계)";
}

void doRedo() {
  if (!editable() || collageMode > 0) return;
  ArrayList<Edit> u = currentUndo(), r = currentRedo();
  if (r.isEmpty()) return;
  u.add(currentEdit().copy());
  Edit next = r.remove(r.size() - 1);
  if (live) cameraEdit = next; else photos.get(selected).edit = next;
  cropping = draggingCrop = false;
  changed();
  message = "다시 실행 (남은 기록 " + r.size() + "단계)";
}

void deletePhoto(int idx) {
  if (idx < 0 || idx >= photos.size()) return;
  String removedName = photos.get(idx).name;
  photos.remove(idx);
  ArrayList<Integer> updatedPicks = new ArrayList<Integer>();
  for (int p : picks) {
    if (p < idx) updatedPicks.add(p);
    else if (p > idx) updatedPicks.add(p - 1);
  }
  picks = updatedPicks;
  if (collageMode == 2 && picks.size() != 4) collageMode = 0;
  if (photos.isEmpty()) {
    selected = -1;
    collageMode = 0;
    cropping = draggingCrop = compare = false;
  } else if (selected == idx) {
    selected = min(idx, photos.size() - 1);
    cropping = draggingCrop = compare = false;
  } else if (selected > idx) {
    selected--;
  }
  listOffset = constrain(listOffset, 0, max(0, photos.size() - 5));
  dirty = true;
  message = "보관함에서 삭제됨: " + removedName;
}

boolean hasAnyPreset() {
  for (Preset p : presets) if (p != null) return true;
  return false;
}

void saveCurrentPreset() {
  if (!editable()) return;
  int slot = -1;
  for (int i = 0; i < presets.length; i++) {
    if (presets[i] == null) { slot = i; break; }
  }
  if (slot < 0) {
    slot = nextPresetSlot % presets.length;
    nextPresetSlot = (slot + 1) % presets.length;
  } else {
    nextPresetSlot = (slot + 1) % presets.length;
  }
  Edit e = currentEdit();
  presets[slot] = new Preset(filterNames[e.filter], e);
  savePresetsToDisk();
  message = "프리셋 " + (slot + 1) + "에 현재 필터/색감(" + filterNames[e.filter] + ")을 저장했습니다. (presets.json)";
}

void applySavedPreset(int slot) {
  if (!editable() || slot < 0 || slot >= presets.length || presets[slot] == null) return;
  Edit target = currentEdit();
  Edit probe = target.copy();
  probe.applyPreset(presets[slot].edit);
  if (!target.sameAs(probe)) {
    pushUndoSnapshot(target);
    target.applyPreset(presets[slot].edit);
    changed();
  }
  message = "프리셋 " + (slot + 1) + " (" + presets[slot].label + ") 적용됨";
}

void clearAllPresets() {
  for (int i = 0; i < presets.length; i++) presets[i] = null;
  nextPresetSlot = 0;
  savePresetsToDisk();
  message = "저장된 모든 프리셋을 비웠습니다.";
}
