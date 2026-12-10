import processing.video.*;
import ddf.minim.*;
import java.io.File;
import java.awt.Component;
import java.awt.datatransfer.DataFlavor;
import java.awt.datatransfer.Transferable;
import java.awt.dnd.DnDConstants;
import java.awt.dnd.DropTarget;
import java.awt.dnd.DropTargetAdapter;
import java.awt.dnd.DropTargetDragEvent;
import java.awt.dnd.DropTargetDropEvent;
import java.awt.dnd.DropTargetEvent;
import java.awt.image.BufferedImage;
import javax.imageio.ImageIO;
import java.nio.file.Files;
import java.nio.file.StandardCopyOption;

// 나만의 필터 스튜디오 — Processing 4 / Java mode
ArrayList<Photo> photos = new ArrayList<Photo>();
ArrayList<Integer> picks = new ArrayList<Integer>();
String[] filterNames = {"원본", "흑백", "세피아", "필름", "픽셀아트", "만화풍", "색수차", "하프톤", "듀오톤"};
int selected = -1, listOffset = 0, collageMode = 0, bgIndex = 0;
boolean collageStrip = false, collageStamp = true, collageCover = false, collageFilm = false;
int collageDateMode = 0, captionPresetIdx = 0;
String collageTitle = "MY FILTER STUDIO", collageSub = "";
String[][] captionPresets = {
  {"MY FILTER STUDIO", ""},
  {"OUR BEST MOMENT", "MEMORY ARCHIVE"},
  {"HAPPY PHOTO DAY", "WITH MY FAVORITES"},
  {"오늘의 기록", "소중한 순간"}
};
int[] paper = {0xfff4f0e8, 0xff171a22, 0xffe9cbd6, 0xffbcd8d5};
int[] filmPaper = {0xff14161c, 0xff221a16, 0xff121b26, 0xff19201c};
float margin = 32, uiScale = 1, ox, oy, mx, my;
boolean live = false, compare = false, cropping = false, draggingCrop = false;
float splitPos = 0.5f;
boolean draggingSplit = false;
PImage compareBefore;
boolean dirty = true, dialogOpen = false;
boolean boothActive = false;
int boothCount = 0, boothDelayMs = 3000, boothBeepNumber = 3, flashUntilMs = 0;
long boothNextShotMs = 0;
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
Edit sliderBefore = null, lastSliderPreEdit = null;
String lastSliderClickId = "";
int lastSliderClickMs = -1000, lastSliderPreUndoSize = 0;
float lastSliderClickX = 0, lastSliderClickY = 0;
Preset[] presets = new Preset[3];
int nextPresetSlot = 0;
volatile File inputChoice, outputChoice;
volatile boolean inputDone = false, outputDone = false;
volatile String pendingTitle = "MY FILTER STUDIO", pendingSub = "";
volatile boolean captionDone = false, captionConfirmed = false;
final Object dropLock = new Object();
ArrayList<File> pendingDrops = new ArrayList<File>();
volatile boolean dropDone = false, dragHover = false;
boolean showHelp = false;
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
  setupDropTarget();
  frameRate(30);
  startStudioSound();
}

void draw() {
  handleFiles();
  pollCamera();
  if (dirty) refreshPreview();
  updateVideoRecording();
  updateCountdown();
  updateBooth();
  pollStudioSound();
  pollVideoExport();
  pollTextFilter();
  background(13, 16, 23);
  uiScale = min(width/1200.0f, height/900.0f);
  ox = (width-1200*uiScale)/2; oy = (height-900*uiScale)/2;
  mx = (mouseX-ox)/uiScale; my = (mouseY-oy)/uiScale;
  pushMatrix(); translate(ox, oy); scale(uiScale);
  buttons.clear(); sliders.clear();
  noStroke(); fill(23, 28, 39); rect(0, 0, 1200, 90);
  fill(239); textSize(22); text("나만의 필터 스튜디오", 22, 31);
  fill(141, 155, 177); textSize(12); text("MY FILTER STUDIO  /  JAVA EDITION", 23, 55);
  button("import", "사진 불러오기", 330, 21, 126, 38, false, !dialogOpen && !boothActive);
  button("camera", live?(rawFrame==null?"연결 취소":"웹캠 끄기"):"웹캠 켜기", 466, 21, 116, 38, live, !dialogOpen);
  button("capture", countingDown?"촬영 취소":"촬영", 592, 21, 76, 38, countingDown, live && rawFrame!=null && !boothActive && !dialogOpen);
  drawMainSoundControls();
  button("booth", boothActive ? "4컷 취소" : "4컷 자동촬영", 678, 21, 122, 38, boothActive, live && rawFrame!=null && !dialogOpen && !countingDown);
  button("undo", "실행취소", 810, 21, 64, 38, false, editable() && collageMode==0 && !boothActive && !countingDown && currentUndo().size()>0);
  button("redo", "다시실행", 880, 21, 64, 38, false, editable() && collageMode==0 && !boothActive && !countingDown && currentRedo().size()>0);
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
  if(title.length()>44)title=title.substring(0,42)+"…";
  text(title, 224, 120);
  button("help", showHelp ? "단축키 닫기" : "단축키 (?)", 786, 102, 96, 26, showHelp, true);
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
    if(countingDown)drawCountdown();
  } else { fill(126, 140, 164); textAlign(CENTER); textSize(18); text("사진 불러오기 또는 웹캠 켜기", 551, 407); textSize(12); text("JPG / PNG · 탐색기에서 파일이나 폴더를 이 창으로 드래그 앤 드롭해도 추가됩니다", 551, 435); textAlign(LEFT); }
  if (collageMode > 0) {
    button("back", "← 편집으로", 220, 718, 98, 32, false, true);
    button("layout", collageStrip ? "1×4 세로" : "2×2 격자", 326, 718, 114, 32, collageStrip, true);
    button("cellfit", collageCover ? "셀: 꽉 채우기" : "셀: 비율 맞춤", 448, 718, 134, 32, collageCover, true);
    button("filmframe", collageFilm ? "프레임: 필름" : "프레임: 기본", 590, 718, 134, 32, collageFilm, true);
    button("stamp", collageStamp ? "하단 스탬프: 켜짐" : "하단 스탬프: 꺼짐", 732, 718, 150, 32, collageStamp, true);
    button("caption", "문구 입력…", 220, 756, 140, 30, !isDefaultCaption(), collageStamp && !dialogOpen);
    button("captionpreset", "문구 프리셋 전환", 368, 756, 144, 30, false, collageStamp);
    button("captionreset", "문구 초기화", 520, 756, 112, 30, false, collageStamp && !isDefaultCaption());
    button("datefmt", "날짜: " + dateModeLabel(), 640, 756, 242, 30, collageDateMode != 3, collageStamp);
    fill(142, 159, 180); textSize(12);
    text(collageStamp ? "스탬프 미리보기: " + currentStampSummary() : "하단 스탬프가 꺼져 있습니다. 켜면 커스텀 문구와 날짜 형식을 설정할 수 있습니다.", 224, 807);
  } else {
    button("compare", compare?"분할 비교 끄기":"원본 분할비교", 224, 724, 110, 34, compare, selected>=0 && !live && !cropping);
    button("savepreset", "★ 프리셋 저장", 344, 724, 108, 34, false, editable() && !cropping);
    for (int p = 0; p < presets.length; p++) {
      String pLbl = presets[p] == null ? "프리셋 " + (p + 1) + " (빈칸)" : (p + 1) + ": " + presets[p].label;
      button("preset" + p, pLbl, 460 + p * 102, 724, 96, 34, false, editable() && !cropping && presets[p] != null);
    }
    button("clearpreset", "프리셋 비우기", 768, 724, 108, 34, false, hasAnyPreset() && !cropping);
    fill(142, 159, 180); textSize(12);
    button("back", "촬영 미리보기",224,766,118,30,false,selected>=0 && selected==reviewPhotoIndex && !live);
    button("recordvideo",recordVideo?"영상 기록 ON":"영상 기록 OFF",352,766,124,30,recordVideo,!videoBusy && !countingDown && !boothActive);
    button("exportvideo",videoBusy?"GIF 저장 중…":"GIF 저장",486,766,118,30,false,!videoBusy && !dialogOpen && !countingDown && !boothActive && videoReady());
    button("videospeed","배속: "+videoSpeed+"배",614,766,118,30,false,!videoBusy);
    fill(104,211,184);textSize(11);text(cropping?"미리보기에서 드래그한 뒤 오른쪽 자르기 적용을 누르세요.":compare?"세로 구분선을 좌우로 드래그해 원본과 비교하세요.":videoStatus(),224,814);
  }
  drawTools();
  fill(23, 28, 39); rect(14, 830, 1172, 54, 10);
  fill(190, 216, 222); textSize(13); text(message, 28, 851, 1142, 30);
  if (showHelp) drawHelpOverlay();
  if (dragHover) drawDragOverlay();
  if(captureReview)drawCaptureReview();
  if(textFilterOpen)drawTextFilter();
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
        neutral.filter = 0; neutral.brightness = 0; neutral.contrast = 1; neutral.saturation = 1; neutral.strength = 1; neutral.dateStamp = false;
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
    PImage th=p.liveThumb();
    float s=min(124.0f/th.width,76.0f/th.height);
    image(th,110-th.width*s/2,y+7,th.width*s,th.height*s);
    fill(picks.contains(i)?color(72,205,178):color(68,77,94)); rect(29,y+10,20,20,4);
    if(picks.contains(i)) { fill(12,30,34); textSize(12); text(""+(picks.indexOf(i)+1),35,y+25); }
    boolean delHover = !boothActive && mx>=168 && mx<=188 && my>=y+10 && my<=y+30;
    fill(delHover ? color(210,72,82) : color(58,66,82)); rect(168,y+10,20,20,4);
    fill(delHover ? color(255) : color(195,205,220)); textSize(12); textAlign(CENTER,CENTER); text("×",178,y+19); textAlign(LEFT,BASELINE);
    boolean edited = !p.edit.isUnmodified();
    fill(219); textSize(11);
    String n=p.name;
    int maxLen = edited ? 14 : 21;
    if(n.length()>maxLen) n=n.substring(0,maxLen-2)+"…";
    text(n,31,y+101);
    if(edited) {
      String tag = p.edit.filter > 0 ? filterNames[p.edit.filter] : "보정";
      fill(96, 224, 196); textSize(10); textAlign(RIGHT, BASELINE);
      text(tag, 187, y+101);
      textAlign(LEFT, BASELINE);
    }
  }
}

void drawTools() {
  Edit e=currentEdit(); boolean ok=editable() && collageMode==0 && !countingDown && !boothActive;
  fill(224); textSize(15); text("필터 & 편집", 918, 124);
  button("textfilter","문장으로 설정",1044,105,126,27,false,ok && !cropping && !dialogOpen && !captureReview);
  for(int i=0;i<filterNames.length;i++) button("f"+i,filterNames[i],918+(i%3)*86,138+(i/3)*36,80,30,e.filter==i,ok);
  slider("brightness","밝기",e.brightness,-100,100,265,ok);
  slider("contrast","대비",e.contrast,0.2f,2.5f,318,ok);
  slider("saturation","채도",e.saturation,0,2,371,ok);
  slider("strength","필터 강도",e.strength,0,1,424,ok);
  slider("pixel",e.filter==7?"망점 크기 (% 폭)":"픽셀 크기 (% 폭)",e.pixel,0.3f,5,477,ok && (e.filter==4 || e.filter==7));
  button("flip","좌우 반전",918,526,122,30,e.flip,ok && !cropping);
  button("rotate","90° 회전",1048,526,122,30,false,ok && !cropping);
  button("crop","자르기 영역",918,564,122,30,cropping,ok && !live);
  button("ratio",ratioNames[ratioIndex],1048,564,122,30,false,cropping);
  button("applycrop","자르기 적용",918,602,122,30,false,cropping && draggingCrop);
  button("cancelcrop","취소",1048,602,122,30,false,cropping);
  button("photostamp",e.dateStamp?"필름날짜: 켜짐":"필름날짜: 꺼짐",918,640,122,30,e.dateStamp,ok && !cropping);
  button("reset","사진 초기화",1048,640,122,30,false,ok);
  fill(177); textSize(12); text("네 컷 · 선택 "+picks.size()+" / 4",918,696);
  button("collage1","한 장 × 4필터",918,706,122,30,collageMode==1,selected>=0 && !live);
  button("collage4","선택한 네 장",1048,706,122,30,collageMode==2,picks.size()==4 && !live);
  button("margin","여백: "+(int)margin,918,744,122,28,false,collageMode>0);
  button("paper",collageFilm?"필름톤 변경":"배경색 변경",1048,744,122,28,false,collageMode>0);
  button("device","카메라 선택 "+(devices.length==0?"(검색 전)":(deviceIndex+1)+"/"+devices.length),918,780,252,26,false,!live);
}

void mousePressed() { mousePressed(null); }
void mousePressed(processing.event.MouseEvent event) {
  if (showHelp) {
    for (Button b : buttons) if (b.id.equals("help") && b.hit(mx, my)) { showHelp = false; return; }
    showHelp = false;
    return;
  }
  for(Button b:buttons) if(b.enabled && b.hit(mx,my)) { action(b.id); return; }
  if(captureReview || textFilterOpen || dialogOpen || countingDown || boothActive)return;
  for(Slider s:sliders) if(s.enabled && s.hitDouble(mx,my)) {
    int now = millis();
    boolean isDbl = (event != null && event.getCount() >= 2 && s.id.equals(lastSliderClickId))
      || (s.id.equals(lastSliderClickId) && now - lastSliderClickMs <= 380 && dist(mx, my, lastSliderClickX, lastSliderClickY) <= 28);
    if (isDbl) {
      resetSliderToDefault(s);
      return;
    }
    if (s.hit(mx, my)) {
      lastSliderPreEdit = currentEdit().copy();
      lastSliderPreUndoSize = currentUndo().size();
      lastSliderClickId = s.id;
      lastSliderClickMs = now;
      lastSliderClickX = mx;
      lastSliderClickY = my;
      sliderBefore = currentEdit().copy();
      activeSlider = s;
      setSlider(s);
      return;
    } else {
      // 라벨 영역 첫 클릭도 더블클릭 감지를 위해 기록한다.
      lastSliderPreEdit = currentEdit().copy();
      lastSliderPreUndoSize = currentUndo().size();
      lastSliderClickId = s.id;
      lastSliderClickMs = now;
      lastSliderClickX = mx;
      lastSliderClickY = my;
      return;
    }
  }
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
  if(captureReview || textFilterOpen)return;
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
  if(captureReview || textFilterOpen){activeSlider=null;sliderBefore=null;return;}
  if (activeSlider != null && sliderBefore != null) {
    if (!sliderBefore.sameAs(currentEdit())) pushUndoSnapshot(sliderBefore);
    sliderBefore = null;
  }
  activeSlider=null;
  draggingSplit=false;
}
void keyPressed(processing.event.KeyEvent event) {
  if (dialogOpen) return;
  int kc = (event != null) ? event.getKeyCode() : keyCode;
  char ch = (event != null) ? event.getKey() : key;
  boolean ctrl = (event != null) && (event.isControlDown() || event.isMetaDown());
  boolean shift = (event != null) && event.isShiftDown();
  boolean alt = (event != null) && event.isAltDown();

  if (ch == ESC || kc == 27) {
    key = 0; // Processing 기본 ESC 창 종료 방지
    if (textFilterOpen) { closeTextFilter(); return; }
    if (captureReview) { closeCaptureReview(); return; }
    if (countingDown) { cancelCountdown(true); return; }
    if (showHelp) { showHelp = false; message = "단축키 도움말을 닫았습니다."; }
    else if (boothActive) { cancelBooth("ESC: 4컷 자동촬영을 취소했습니다."); }
    else if (cropping) { cropping = draggingCrop = false; dirty = true; message = "ESC: 자르기를 취소했습니다."; }
    else if (compare) { compare = draggingSplit = false; dirty = true; message = "ESC: 분할 비교를 종료했습니다."; }
    else if (collageMode > 0) { changed(); message = "ESC: 사진 편집 화면으로 돌아왔습니다."; }
    else if (live) { stopCamera(); changed(); message = "ESC: 웹캠을 종료했습니다."; }
    return;
  }
  if (boothActive || countingDown || captureReview || textFilterOpen) return;

  if (ctrl && !alt) {
    if (kc == 'Z' || ch == 26) { if (shift) doRedo(); else doUndo(); return; }
    if (kc == 'Y' || ch == 25) { doRedo(); return; }
    if (kc == 'O' || ch == 15) { action("import"); return; }
    if ((kc == 'S' || ch == 19) && preview != null && !live) { action(shift ? "savejpg" : "savepng"); return; }
    return;
  }
  if (alt) return;

  if (ch == '?' || kc == 'H' || ch == 'h' || ch == 'H') {
    showHelp = !showHelp;
    return;
  }
  if (showHelp) {
    showHelp = false;
    return;
  }

  // 숫자 1~9: 필터 즉시 전환, 0: 사진 초기화
  if (editable() && collageMode == 0 && kc >= '1' && kc < '1' + filterNames.length && !shift) {
    int nf = kc - '1';
    action("f" + nf);
    message = "필터 적용: " + filterNames[nf] + " (단축키 " + (nf + 1) + ")";
    return;
  }
  if (editable() && collageMode == 0 && kc == '0' && !shift) {
    action("reset");
    message = "현재 사진 편집 설정을 초기화했습니다. (단축키 0)";
    return;
  }

  // 보관함 이전 / 다음 사진 이동 (↑/↓ 또는 [/])
  if (!live && !photos.isEmpty() && (kc == UP || kc == '[' || ch == '[')) {
    selectPhotoByIndex(max(0, selected - 1));
    return;
  }
  if (!live && !photos.isEmpty() && (kc == DOWN || kc == ']' || ch == ']')) {
    selectPhotoByIndex(min(photos.size() - 1, selected < 0 ? 0 : selected + 1));
    return;
  }

  // Space: 웹캠 촬영 또는 현재 사진 네 컷 선택/해제
  if (kc == ' ' || ch == ' ') {
    if (live && rawFrame != null) {
      action("capture");
    } else if (!live && selected >= 0 && !cropping) {
      togglePickForPhoto(selected);
    }
    return;
  }

  // 회전(R), 좌우 반전(F), 비교/셀채움(C), 날짜스탬프(D), 자르기(X / Enter), 삭제(Delete / Backspace)
  if ((kc == 'R' || ch == 'r' || ch == 'R') && editable() && collageMode == 0 && !cropping) {
    action("rotate");
    message = "90° 회전했습니다. (단축키 R)";
    return;
  }
  if ((kc == 'F' || ch == 'f' || ch == 'F') && editable() && collageMode == 0 && !cropping) {
    action("flip");
    message = "좌우 반전을 전환했습니다. (단축키 F)";
    return;
  }
  if (kc == 'C' || ch == 'c' || ch == 'C') {
    if (collageMode > 0) action("cellfit");
    else if (selected >= 0 && !live && !cropping) action("compare");
    return;
  }
  if (kc == 'D' || ch == 'd' || ch == 'D') {
    if (collageMode > 0) action("stamp");
    else if (editable() && !cropping) action("photostamp");
    return;
  }
  if ((kc == 'X' || ch == 'x' || ch == 'X') && selected >= 0 && !live && collageMode == 0) {
    action("crop");
    return;
  }
  if ((kc == ENTER || kc == RETURN || ch == '\n' || ch == '\r') && cropping && draggingCrop) {
    action("applycrop");
    return;
  }
  if ((kc == DELETE || kc == BACKSPACE || ch == DELETE || ch == BACKSPACE) && !live && collageMode == 0 && !cropping && selected >= 0) {
    deletePhoto(selected);
  }
}

void selectPhotoByIndex(int idx) {
  if (idx < 0 || idx >= photos.size()) return;
  selected = idx;
  if (selected < listOffset) listOffset = selected;
  else if (selected >= listOffset + 5) listOffset = selected - 4;
  compare = draggingSplit = cropping = draggingCrop = false;
  changed();
  message = "사진 선택 (" + (selected + 1) + " / " + photos.size() + "): " + photos.get(selected).name;
}

void togglePickForPhoto(int idx) {
  if (idx < 0 || idx >= photos.size()) return;
  if (picks.contains(idx)) {
    picks.remove((Integer) idx);
    message = "네 컷 선택 해제: " + photos.get(idx).name + " (" + picks.size() + " / 4)";
  } else if (picks.size() < 4) {
    picks.add(idx);
    message = "네 컷 " + picks.size() + "번으로 선택됨: " + photos.get(idx).name + " (" + picks.size() + " / 4)";
  } else {
    message = "네 장까지 선택할 수 있습니다.";
  }
  if (collageMode == 2) {
    if (picks.size() != 4) collageMode = 0;
    dirty = true;
  }
}
void mouseWheel(processing.event.MouseEvent event) {
  if(captureReview || textFilterOpen)return;
  if(mx<204)listOffset=constrain(listOffset+(int)event.getCount(),0,max(0,photos.size()-5));
}

boolean studioActionAllowed(String id) {
  // 모달·촬영 중에는 뒤쪽 편집과 단축키가 설정을 바꾸지 못하게 한다.
  if(captureReview && !(id.startsWith("review") || id.startsWith("sound") || id.equals("videospeed") || id.equals("exportvideo")))return false;
  if(textFilterOpen && !id.startsWith("text_"))return false;
  if(dialogOpen)return false;
  if(countingDown && !(id.equals("capture") || id.equals("camera") || id.startsWith("sound")))return false;
  if(boothActive && !(id.equals("booth") || id.equals("camera") || id.startsWith("sound")))return false;
  return true;
}
void action(String id) {
  if(!studioActionAllowed(id))return;
  if(id.equals("textfilter")) { openTextFilter(); return; }
  if(id.startsWith("text_")) { textFilterAction(id); return; }
  if(id.startsWith("sound")) { soundAction(id); return; }
  if(id.startsWith("review")) { reviewAction(id); return; }
  if(id.equals("recordvideo")){if(recordVideo)freezeVideoClip();recordVideo=!recordVideo;videoBuffer.clear();lastRecordedSource=null;message=recordVideo?"웹캠의 최근 10초를 기록합니다.":"영상 기록을 껐습니다. 확보된 기록은 GIF로 저장할 수 있습니다.";return;}
  if(id.equals("exportvideo")){beginVideoExport();return;}
  if(id.equals("videospeed")){videoSpeed=videoSpeed==8?1:videoSpeed*2;if(captureReview && reviewClip!=null)reviewPlayback=new GifPlayback(reviewClip,videoSpeed,videoNow());return;}
  if(id.equals("help")) { showHelp = !showHelp; return; }
  if(id.equals("import")) { cancelBooth(null); dialogOpen=true; selectInput("JPG 또는 PNG 사진 선택", "photoChosen"); }
  else if(id.equals("camera")) { if(live){cancelBooth(null);stopCamera();changed();}else startCamera(); }
  else if(id.equals("capture")){if(countingDown)cancelCountdown(true);else startCountdown();}
  else if(id.equals("booth")) {
    if (boothActive) { cancelBooth("4컷 자동촬영을 취소했습니다."); }
    else if (live && rawFrame != null) {
      boothActive = true; boothCount = 0; boothPicks.clear();
      boothNextShotMs = videoNow() + boothDelayMs;
      boothBeepNumber=3;playStudioCue("beep");
      reviewPhotoIndex=-1;reviewClip=null;
      message = "4컷 자동촬영 시작! 3초마다 4장을 연속 촬영합니다.";
    }
  }
  else if(id.equals("undo")) doUndo();
  else if(id.equals("redo")) doRedo();
  else if(id.equals("savepreset")) saveCurrentPreset();
  else if(id.startsWith("preset")) applySavedPreset(id.charAt(6) - '0');
  else if(id.equals("clearpreset")) clearAllPresets();
  else if(id.startsWith("save")) beginSave(id.equals("savejpg"));
  else if(id.length()==2 && id.charAt(0)=='f' && id.charAt(1)>='0' && id.charAt(1)<'0'+filterNames.length) {
    int nf=id.charAt(1)-'0';
    if(currentEdit().filter!=nf){ pushUndoSnapshot(currentEdit()); currentEdit().filter=nf; changed(); }
  }
  else if(id.equals("flip")) { pushUndoSnapshot(currentEdit()); currentEdit().flip=!currentEdit().flip; currentEdit().clearCrop(); changed(); }
  else if(id.equals("rotate")) { pushUndoSnapshot(currentEdit()); currentEdit().turns=(currentEdit().turns+1)%4; currentEdit().clearCrop(); changed(); }
  else if(id.equals("photostamp")) {
    pushUndoSnapshot(currentEdit());
    currentEdit().dateStamp = !currentEdit().dateStamp;
    changed();
    message = currentEdit().dateStamp ? "레트로 필름 날짜 스탬프('YY MM DD)를 켰습니다." : "필름 날짜 스탬프를 껐습니다.";
  }
  else if(id.equals("reset")) {
    Edit def=new Edit(); def.seed=currentEdit().seed;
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
  else if(id.equals("back")){if(collageMode>0)changed();else openCaptureReview();}
  else if(id.equals("collage1") || id.equals("collage4")) {collageMode=id.equals("collage1")?1:2;cropping=draggingCrop=compare=false;dirty=true;}
  else if(id.equals("layout")) {collageStrip=!collageStrip;dirty=true;}
  else if(id.equals("cellfit")) {
    collageCover = !collageCover;
    dirty = true;
    message = collageCover ? "네 컷 셀 채움: 꽉 채우기 (중앙 크롭으로 여백 없이 채움)" : "네 컷 셀 채움: 비율 맞춤 (사진 전체가 보이도록 맞춤)";
  }
  else if(id.equals("filmframe")) {
    collageFilm = !collageFilm;
    dirty = true;
    message = collageFilm ? "35mm 필름 타공 프레임을 적용했습니다. 우측 '필름톤 변경'으로 색감을 바꿀 수 있습니다." : "기본 네 컷 프레임으로 전환했습니다.";
  }
  else if(id.equals("stamp")) {collageStamp=!collageStamp;dirty=true;}
  else if(id.equals("caption")) { openCaptionDialog(); }
  else if(id.equals("captionpreset")) {
    captionPresetIdx = (captionPresetIdx + 1) % captionPresets.length;
    collageTitle = captionPresets[captionPresetIdx][0];
    collageSub = captionPresets[captionPresetIdx][1];
    dirty = true;
    message = "스탬프 문구 프리셋 적용: " + currentStampSummary();
  }
  else if(id.equals("captionreset")) {
    captionPresetIdx = 0;
    collageTitle = "MY FILTER STUDIO";
    collageSub = "";
    dirty = true;
    message = "스탬프 문구를 기본값으로 초기화했습니다.";
  }
  else if(id.equals("datefmt")) {
    collageDateMode = (collageDateMode + 1) % 4;
    dirty = true;
    message = "네 컷 날짜 표시 형식: " + dateModeLabel();
  }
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
  if (!live || rawFrame == null || (cameraTask!=null && System.nanoTime()-cameraTask.lastActivity>1500000000L)) {
    cancelBooth("웹캠 연결이 끊겨 4컷 자동촬영을 중단했습니다.");
    return;
  }
  int remaining=max(0,(int)((boothNextShotMs-videoNow()+999)/1000));
  if(remaining>0 && remaining!=boothBeepNumber){boothBeepNumber=remaining;playStudioCue("beep");}
  if (videoNow() >= boothNextShotMs) {
    playStudioCue("shutter");
    if(recordVideo)freezeVideoClip();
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
      boothNextShotMs = videoNow() + boothDelayMs;
      boothBeepNumber=3;playStudioCue("beep");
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
    int remMs = (int)Math.max(0L, boothNextShotMs - videoNow());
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
  if(reviewPhotoIndex==idx){closeCaptureReview();reviewPhotoIndex=-1;reviewClip=null;}
  else if(reviewPhotoIndex>idx)reviewPhotoIndex--;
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

void resetSliderToDefault(Slider s) {
  Edit baseBefore = (lastSliderPreEdit != null) ? lastSliderPreEdit : currentEdit().copy();
  ArrayList<Edit> u = currentUndo();
  while (u.size() > lastSliderPreUndoSize) u.remove(u.size() - 1);
  Edit after = currentEdit().copy();
  applySliderDefault(after, s.id);
  if (!baseBefore.sameAs(after)) pushUndoSnapshot(baseBefore);
  applySliderDefault(currentEdit(), s.id);
  activeSlider = null;
  sliderBefore = null;
  lastSliderClickId = "";
  lastSliderPreEdit = null;
  changed();
  float d = sliderDefaultValue(s.id);
  String valTxt = s.id.equals("brightness") ? str(round(d)) : nf(d, 1, 2);
  message = s.label + " 슬라이더를 기본값(" + valTxt + ")으로 되돌렸습니다.";
}

boolean isDefaultCaption() {
  return "MY FILTER STUDIO".equals(collageTitle) && (collageSub == null || collageSub.length() == 0);
}

String dateModeLabel() {
  if (collageDateMode == 1) return formatCollageDate(1) + " (필름식)";
  if (collageDateMode == 2) return formatCollageDate(2);
  if (collageDateMode == 3) return "숨김 (문구만)";
  return formatCollageDate(0);
}

String currentStampSummary() {
  String t = collageTitle == null ? "" : collageTitle.trim();
  String d = formatCollageDate(collageDateMode);
  String sub = (collageSub != null && collageSub.trim().length() > 0) ? collageSub.trim() : (collageStrip ? "PHOTO BOOTH" : "FOUR CUTS");
  String line2 = d.length() > 0 ? (sub.length() > 0 ? d + " · " + sub : d) : sub;
  if (t.length() == 0) return line2;
  return t + "  /  " + line2;
}

void drawDragOverlay() {
  noStroke();
  fill(10, 15, 24, 196);
  rect(14, 96, 1172, 720, 12);
  noFill();
  stroke(80, 236, 196, 235);
  strokeWeight(3);
  rect(30, 112, 1140, 688, 12);
  noStroke();
  fill(20, 29, 43, 242);
  rect(350, 378, 500, 152, 14);
  stroke(80, 236, 196, 160);
  strokeWeight(1.5f);
  noFill();
  rect(350, 378, 500, 152, 14);
  noStroke();
  fill(80, 236, 196);
  textAlign(CENTER, CENTER);
  textSize(13);
  text("DRAG & DROP IMPORT", 600, 412);
  fill(242);
  textSize(20);
  text("여기에 놓아 사진을 보관함에 추가하세요", 600, 448);
  fill(158, 174, 196);
  textSize(12);
  text("JPG · PNG 여러 장 또는 사진 폴더 동시 드롭 지원", 600, 486);
  textAlign(LEFT, BASELINE);
}

void drawHelpOverlay() {
  noStroke();
  fill(8, 12, 20, 200);
  rect(0, 80, 1200, 820);
  float cx = 290, cy = 165, cw = 620, ch = 530;
  fill(22, 28, 40, 248);
  rect(cx, cy, cw, ch, 14);
  noFill();
  stroke(75, 208, 178, 170);
  strokeWeight(1.5f);
  rect(cx, cy, cw, ch, 14);
  noStroke();
  fill(80, 236, 196);
  textSize(17);
  text("키보드 단축키 & 빠른 조작 안내", cx + 28, cy + 38);
  fill(145, 159, 180);
  textSize(12);
  textAlign(RIGHT, BASELINE);
  text("아무 곳이나 클릭하거나 H / ? / ESC 키로 닫기", cx + cw - 28, cy + 38);
  textAlign(LEFT, BASELINE);
  stroke(54, 66, 86);
  strokeWeight(1);
  line(cx + 26, cy + 54, cx + cw - 26, cy + 54);
  noStroke();
  String[][] rows = {
    {"1 ~ 9", "우측 3×3 필터 즉시 전환 (1: 원본 ~ 9: 듀오톤)"},
    {"0", "현재 사진 편집 설정 초기화"},
    {"↑ / ↓  (또는 [ / ])", "보관함 이전 · 다음 사진 선택 (목록 자동 스크롤)"},
    {"Space", "현재 사진 네 컷 선택/해제 · 웹캠 3초 뒤 촬영"},
    {"R  /  F", "90° 회전 (R)  ·  좌우 반전 (F)"},
    {"C", "원본 분할비교 토글 (네 컷 모드에서는 셀 채움 토글)"},
    {"D", "필름 날짜 스탬프 토글 (네 컷 모드에서는 하단 스탬프 토글)"},
    {"X  /  Enter", "자르기 영역 모드 (X)  ·  드래그한 자르기 적용 (Enter)"},
    {"Delete / Backspace", "현재 선택된 사진을 보관함에서 삭제"},
    {"Ctrl+Z / Ctrl+Y", "실행 취소 (Ctrl+Z)  ·  다시 실행 (Ctrl+Y, Ctrl+Shift+Z)"},
    {"Ctrl+O / Ctrl+S", "사진 불러오기 (Ctrl+O) · PNG 저장 (Ctrl+S) · JPG 저장 (Ctrl+Shift+S)"},
    {"ESC", "자르기 · 분할비교 · 4컷 촬영 · 네 컷 · 웹캠 취소 및 복귀"},
    {"슬라이더 더블클릭", "해당 슬라이더(밝기·대비·채도·강도·크기) 기본값으로 초기화"},
    {"파일 드래그 앤 드롭", "탐색기에서 JPG/PNG 여러 장 또는 폴더를 창에 놓아 즉시 추가"}
  };
  for (int i = 0; i < rows.length; i++) {
    float ry = cy + 84 + i * 31;
    fill(34, 43, 60);
    rect(cx + 28, ry - 16, 156, 23, 5);
    fill(114, 234, 204);
    textSize(11);
    textAlign(CENTER, CENTER);
    text(rows[i][0], cx + 106, ry - 5);
    textAlign(LEFT, BASELINE);
    fill(222, 230, 240);
    textSize(12);
    text(rows[i][1], cx + 198, ry);
  }
}
