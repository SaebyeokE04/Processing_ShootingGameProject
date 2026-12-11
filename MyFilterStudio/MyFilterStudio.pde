import processing.video.*;
import processing.pdf.*;
import gab.opencv.*;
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
String[] filterNames = {"원본", "흑백", "세피아", "필름", "픽셀아트", "만화풍", "색수차", "하프톤", "듀오톤",
  "쿨톤", "웜톤", "파스텔", "빈티지", "틸앤오렌지", "하이콘트라스트", "네거티브", "포스터라이즈", "엠보스", "AI 생성"};
String[] filterCodes = {"original","grayscale","sepia","film","pixel","cartoon","chromatic","halftone","duotone",
  "cool","warm","pastel","vintage","tealorange","highcontrast","negative","posterize","emboss","generated"};
String[] filterDescriptions = {"원본의 색감을 유지합니다.","밝기 성분만 남긴 흑백 사진","갈색 계열의 클래식한 사진","따뜻한 색감 · 입자 · 비네팅",
  "블록 단위 색상과 6단계 양자화","색상 단순화와 Sobel 윤곽선","RGB 채널이 어긋나는 렌즈 효과","45도 망점으로 만든 인쇄 효과","인디고 · 코랄 · 골드의 밝기 매핑",
  "푸른 그림자와 시원한 색감","붉은 빛과 황금빛의 따뜻한 톤","밝고 부드러운 저채도 파스텔","바랜 검정과 옅은 갈색의 추억","청록 그림자와 주황 하이라이트","S자 곡선으로 명암을 선명하게","RGB를 뒤집은 컬러 네거티브","채널별 4단계의 포스터 색상","대각선 밝기 차이로 만든 양각","AI 생성 탭에서 새 색상 레시피를 만드세요"};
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
final int boothDelayMs=10000;
int boothCount = 0, boothBeepNumber = -1, flashUntilMs = 0;
boolean boothCaptureRequested=false,boothSpaceHeld=false;
long boothLastShotMs=-100000;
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

void settings() { size(1152, 720); pixelDensity(1); }
void setup() {
  surface.setTitle("나만의 필터 스튜디오 | My Filter Studio");
  surface.setResizable(true);
  String fontName = "SansSerif";
  String[] fonts = PFont.list();
  String[] preferred = {"Malgun Gothic", "맑은 고딕", "Noto Sans CJK KR", "NanumGothic", "Dialog"};
  outer: for (String candidate : preferred) for (String f : fonts) if (f.equals(candidate)) { fontName = f; break outer; }
  uiFontName = fontName;
  textFont(createFont(fontName, 14, true));
  setupDropTarget();
  frameRate(30);
  startStudioSound();
}

void draw() {
  handleFiles();
  pollCamera();
  pollExposureChoice();
  pollFaceTracking();
  pollGeneratedAgent();
  if (dirty) refreshPreview();
  updateVideoRecording();
  updateCountdown();
  updateBooth();
  pollStudioSound();
  pollVideoExport();
  pollTextFilter();
  background(15, 20, 31);
  drawStudioUI();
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
        neutral.filter = 0; neutral.brightness = 0; neutral.contrast = 1; neutral.saturation = 1; neutral.strength = 1; neutral.dateStamp = false;neutral.sticker=0;neutral.exposureImage=null;
        compareBefore = renderImage(photos.get(selected).original, neutral, 1000, false);
      } else {
        compareBefore = null;
      }
    }
  } catch (Exception ex) { message="미리보기 실패: "+ex.getMessage(); }
}

void mousePressed() { mousePressed(null); }
void mousePressed(processing.event.MouseEvent event) {
  mx=(mouseX-ox)/uiScale;my=(mouseY-oy)/uiScale;
  if (showHelp) {
    for (Button b : buttons) if (b.id.equals("help") && b.hit(mx, my)) { showHelp = false; return; }
    showHelp = false;
    return;
  }
  for(Button b:buttons) if(b.enabled && b.hit(mx,my)) { action(b.id); return; }
  if(dialogOpen)return;
  if(pressKnob())return;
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
  if(captureReview || textFilterOpen || countingDown || boothActive)return;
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
  if(showHelp || dialogOpen)return;
  mx=(mouseX-ox)/uiScale; my=(mouseY-oy)/uiScale;
  if(activeKnob!=null && studioActionAllowed(activeKnob.id))setKnob(activeKnob);
  else if(activeSlider!=null && studioActionAllowed(activeSlider.id))setSlider(activeSlider);
  else if(captureReview || textFilterOpen || countingDown || boothActive)return;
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
void mouseReleased() {releaseControlGesture();draggingSplit=false;}
void keyReleased(){boothSpaceHeld=false;}
void keyReleased(processing.event.KeyEvent event){if(event==null || event.getKey()==' ' || event.getKeyCode()==32)boothSpaceHeld=false;}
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
    else if (uiMode==2) { setUIMode(0); message = "ESC: 사진 편집 화면으로 돌아왔습니다."; }
    else if (live) { stopCamera(); changed(); message = "ESC: 웹캠을 종료했습니다."; }
    return;
  }
  if(boothActive && (kc==' ' || ch==' ')){if(!boothSpaceHeld){boothSpaceHeld=true;action("booth_now");}return;}
  if(countingDown && (kc==' ' || ch==' ')){action("capture");return;}
  if (boothActive || countingDown || captureReview || textFilterOpen) return;
  if(showHelp){showHelp=false;return;}

  if (ctrl && !alt) {
    if (kc == 'Z' || ch == 26) { if(uiMode!=1 || live){if (shift) doRedo(); else doUndo();} return; }
    if (kc == 'Y' || ch == 25) { if(uiMode!=1 || live)doRedo(); return; }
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

  if(uiMode==1 && (kc==' ' || ch==' ')){if(!live)action("camera");else if(rawFrame!=null){action("ui_shutter");if(boothActive)boothSpaceHeld=true;}return;}
  if(uiMode==1 && !live)return;
  // 숫자 1~9는 현재 보이는 페이지의 필터를 선택한다. 문자 키와 충돌하지 않는다.
  if (editable() && collageMode == 0 && kc >= '1' && kc <= '9' && !shift) {
    int nf = filterPage*9 + kc - '1';
    if(nf>=filterNames.length)return;
    action("f" + nf);
    message = "필터 적용: " + filterNames[nf] + " (현재 페이지 단축키 " + (kc-'0') + ")";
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
  finishUISlider();uiMode=0;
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
  if((uiMode==0 && my>=736 && my<=858) || (uiMode==2 && mx<260))listOffset=constrain(listOffset+(int)event.getCount(),0,max(0,photos.size()-5));
}

boolean studioActionAllowed(String id) {
  // 모달·촬영 중에는 뒤쪽 편집과 단축키가 설정을 바꾸지 못하게 한다.
  if(captureReview && !(id.startsWith("review") || id.startsWith("sound") || id.equals("videospeed") || id.equals("exportvideo")))return false;
  if(textFilterOpen && !id.startsWith("text_"))return false;
  if(dialogOpen)return false;
  if(countingDown && !(id.equals("capture") || id.equals("camera") || id.startsWith("sound")))return false;
  if(boothActive && !(id.equals("booth") || id.equals("booth_now") || id.equals("camera") || id.startsWith("sound")))return false;
  return true;
}
void action(String id) {
  if(!studioActionAllowed(id))return;
  if(uiAction(id))return;
  if(generatedAgentAction(id))return;
  if(effectAction(id))return;
  if(id.equals("textfilter")) { if(uiMode==1 && live)openTextFilter(); return; }
  if(id.startsWith("text_")) { textFilterAction(id); return; }
  if(id.startsWith("sound")) { soundAction(id); return; }
  if(id.startsWith("review")) { reviewAction(id); return; }
  if(id.equals("recordvideo")){if(recordVideo)freezeVideoClip();recordVideo=!recordVideo;videoBuffer.clear();lastRecordedSource=null;message=recordVideo?"웹캠의 최근 10초를 기록합니다.":"영상 기록을 껐습니다. 확보된 기록은 GIF로 저장할 수 있습니다.";return;}
  if(id.equals("exportvideo")){beginVideoExport();return;}
  if(id.equals("videospeed")){message="GIF 재생과 저장은 4배속으로 고정되어 있습니다.";return;}
  if(id.equals("booth_now")){requestBoothShot();return;}
  if(id.equals("help")) { showHelp = !showHelp; return; }
  if(id.equals("import")) { cancelBooth(null); dialogOpen=true; selectInput("JPG 또는 PNG 사진 선택", "photoChosen"); }
  else if(id.equals("camera")) { if(live){cancelBooth(null);stopCamera();changed();}else startCamera(); }
  else if(id.equals("capture")){if(countingDown)cancelCountdown(true);else startCountdown();}
  else if(id.equals("booth")) {
    if (boothActive) { cancelBooth("4컷 자동촬영을 취소했습니다."); }
    else if (live && rawFrame != null) {
      boothActive = true; boothCount = 0; boothPicks.clear();
      boothCaptureRequested=false;boothSpaceHeld=false;boothLastShotMs=videoNow()-300;
      beginBoothVideo();
      boothNextShotMs = boothVideoStarted + boothDelayMs;
      boothBeepNumber=-1;
      reviewPhotoIndex=-1;reviewClip=null;
      message = "네 컷 시작! 각 컷은 10초 뒤 촬영 · 촬영 버튼/Space로 즉시 촬영 · ESC로 취소";
    }
  }
  else if(id.equals("undo")) doUndo();
  else if(id.equals("redo")) doRedo();
  else if(id.equals("savepreset") || id.equals("clearpreset") || id.startsWith("preset"))return;
  else if(id.startsWith("save")) beginSave(id.equals("savejpg"));
  else if(id.matches("f[0-9]+")) {
    int nf;try{nf=Integer.parseInt(id.substring(1));}catch(NumberFormatException ex){return;}
    if(nf<0 || nf>=filterNames.length)return;
    if(nf==GENERATED_FILTER && currentEdit().generatedRecipe==null){message="AI 생성 탭에서 필터를 먼저 만들어 주세요.";return;}
    filterPage=nf/9;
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
  else if(id.equals("crop")) { inspectorTab=1;cropping=!cropping; draggingCrop=false; compare=false;dirty=true; }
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
  else if(id.equals("back")){if(collageMode>0)setUIMode(0);else openCaptureReview();}
  else if(id.equals("collage1") || id.equals("collage4")) {uiMode=2;collageMode=id.equals("collage1")?1:2;cropping=draggingCrop=compare=false;dirty=true;}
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
  noFill(); stroke(uiAccent()); strokeWeight(2);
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
  fill(hover ? uiAccent() : color(20, 26, 38, 220));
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
    fill(uiAccent()); textSize(11); text("AFTER 편집", imageX + imageW - 51, imageY + 22);
  }
  textAlign(LEFT, BASELINE);
}

void cancelBooth(String msg) {
  if (!boothActive) return;
  boothActive = false;
  boothCaptureRequested=false;boothSpaceHeld=false;
  discardBoothVideo();
  boothCount = 0;
  boothPicks.clear();
  if (msg != null) message = msg;
}

void requestBoothShot(){
  // 자동 셔터와 수동 입력이 같은 프레임에 겹쳐도 한 컷만 찍는다.
  if(boothActive && videoNow()-boothLastShotMs>=250)boothCaptureRequested=true;
}
void updateBooth() {
  if (!boothActive) return;
  if (!live || rawFrame == null || (cameraTask!=null && System.nanoTime()-cameraTask.lastActivity>1500000000L)) {
    cancelBooth("웹캠 연결이 끊겨 4컷 자동촬영을 중단했습니다.");
    return;
  }
  int remaining=max(0,(int)((boothNextShotMs-videoNow()+999)/1000));
  if(remaining>0 && remaining<=3 && remaining!=boothBeepNumber){boothBeepNumber=remaining;playStudioCue("beep");}
  if (videoNow() >= boothNextShotMs || boothCaptureRequested) {
    boothCaptureRequested=false;boothLastShotMs=videoNow();
    playStudioCue("shutter");
    VideoClip shotClip=captureBoothSegment();
    if(shotClip!=null)latestVideoClip=shotClip;
    Photo p = new Photo(rawFrame.get(), "포토부스 " + (photos.size() + 1));
    p.edit = cameraEdit.copy();
    p.captured=true;p.captureClip=shotClip;p.captureSession=boothSession;
    p.captureOrder=boothCount+1;
    photos.add(p);
    if(p.edit.sticker>0)queueFaceJob(new FaceJob(p.original,p,p.edit));
    int idx = photos.size() - 1;
    boothPicks.add(idx);
    selected = idx;
    listOffset = max(0, selected - 4);
    boothCount++;
    flashUntilMs = millis() + 300;
    if (boothCount < 4) {
      boothNextShotMs = boothLastShotMs + boothDelayMs;
      boothBeepNumber=-1;
      message = boothCount+" / 4 촬영 완료 · 직전 구간 GIF 4배속 · 다음 컷은 10초 뒤, 버튼/Space로 즉시 촬영";
    } else {
      boothActive = false;
      CaptureSession completedSession=finishBoothVideo();
      picks.clear();
      picks.addAll(boothPicks);
      boothPicks.clear();
      stopCamera();
      if(completedSession!=null && completedSession.clip!=null)latestVideoClip=completedSession.clip;
      uiMode=2;
      collageMode = 2;
      collageStrip = true;
      collageStamp = true;
      cropping = draggingCrop = compare = false;
      dirty = true;
      message = "4컷 자동촬영 완료! 1×4 인생네컷 미리보기를 확인하고 저장하세요.";
      openCaptureReview();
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
    fill(uiAccent()); textAlign(CENTER, CENTER); textSize(13);
    text("포토부스 자동촬영  " + (boothCount + 1) + " / 4", cx, imageY + 30);
    // 중앙 카운트다운 원형 링
    fill(10, 14, 22, 175); ellipse(cx, cy, 118, 118);
    noFill(); stroke(65, 80, 102, 180); strokeWeight(5); ellipse(cx, cy, 106, 106);
    stroke(uiAccent()); arc(cx, cy, 106, 106, -HALF_PI, -HALF_PI + TWO_PI * prog);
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
  if(captureReview && reviewPhotos.contains(photos.get(idx)))closeCaptureReview();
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

void resetSliderToDefault(Slider s) {
  if(s.id.equals("soundseek")){requestMusicSeek(0);activeSlider=null;sliderBefore=null;lastSliderClickId="";return;}
  if(s.id.equals("soundvolume")){
    soundVolume=.35f;activeSlider=null;sliderBefore=null;lastSliderClickId="";lastSliderPreEdit=null;
    message="음량을 기본값 35%로 되돌렸습니다.";return;
  }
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
  fill(uiAccent());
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
  fill(uiAccent());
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
    {"1 ~ 9", "현재 페이지의 3×3 필터 선택 (총 18종 · 2페이지)"},
    {"0", "현재 사진 편집 설정 초기화"},
    {"↑ / ↓  (또는 [ / ])", "보관함 이전 · 다음 사진 선택 (목록 자동 스크롤)"},
    {"Space", "네 컷 대기 중 즉시 촬영 · 한 장 촬영 시작/취소"},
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
