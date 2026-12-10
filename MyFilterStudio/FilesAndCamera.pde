boolean saveJpg=false;
PImage pendingSave;
void photoChosen(File f){inputChoice=f;inputDone=true;}
void saveChosen(File f){outputChoice=f;outputDone=true;}
void handleFiles(){
  if(inputDone){
    inputDone=false;dialogOpen=false;File f=inputChoice;
    if(f==null){message="사진 선택을 취소했습니다.";}
    else try {
      if(!hasSupportedImageExt(f.getName()))throw new Exception("JPG 또는 PNG 파일을 선택하세요.");
      PImage img=loadImage(f.getAbsolutePath());
      if(img==null||img.width<=0||img.height<=0)throw new Exception("이미지를 읽을 수 없습니다.");
      photos.add(new Photo(img,f.getName()));selected=photos.size()-1;listOffset=max(0,selected-4);
      stopCamera();cropping=draggingCrop=false;changed();message="추가됨: "+f.getName()+" ("+img.width+" × "+img.height+")";
    }catch(Exception ex){message="불러오기 실패: "+ex.getMessage();}
    catch(OutOfMemoryError ex){message="메모리가 부족합니다. 사진 크기나 개수를 줄여 주세요.";}
  }
  if(dropDone && !dialogOpen && !captureReview && !textFilterOpen && !countingDown && !boothActive){
    ArrayList<File> batch=null;
    synchronized(dropLock){
      dropDone=false;
      if(!pendingDrops.isEmpty()){
        batch=new ArrayList<File>(pendingDrops);
        pendingDrops.clear();
      }
    }
    if(batch!=null && !batch.isEmpty()) processDroppedBatch(batch);
  }
  if(outputDone){
    outputDone=false;dialogOpen=false;File f=outputChoice;
    if(f==null){pendingSave=null;message="저장을 취소했습니다.";return;}
    try {
      String path=f.getAbsolutePath(), low=path.toLowerCase(java.util.Locale.ROOT);
      String ext=saveJpg?"jpg":"png";
      if(!low.endsWith("."+ext) && !(saveJpg&&low.endsWith(".jpeg"))) {
        // 다른 확장자를 입력해도 실제 인코딩과 확장자가 다르지 않게 교체한다.
        if(low.endsWith(".png")||low.endsWith(".jpg")||low.endsWith(".jpeg"))path=path.substring(0,path.lastIndexOf('.'));
        path+="."+ext;
      }
      File target=new File(path);
      // 확장자 보정 후 생긴 경로도 덮어쓰기 확인에 포함한다.
      if(target.exists()){
        int answer=javax.swing.JOptionPane.showConfirmDialog(null,"기존 파일을 덮어쓸까요?\n"+path,"저장 확인",javax.swing.JOptionPane.YES_NO_OPTION);
        if(answer!=javax.swing.JOptionPane.YES_OPTION){message="덮어쓰기를 취소했습니다.";pendingSave=null;return;}
      }
      writeResult(pendingSave,target,saveJpg);message="저장 완료: "+path;
    }catch(Exception ex){message="저장 실패: "+ex.getMessage();}
    finally{pendingSave=null;}
  }
  if(captionDone){
    captionDone=false;dialogOpen=false;
    if(captionConfirmed){
      collageTitle=pendingTitle;
      collageSub=pendingSub;
      dirty=true;
      message="스탬프 문구를 변경했습니다: "+currentStampSummary();
    } else {
      message="문구 입력을 취소했습니다.";
    }
  }
}

void openCaptionDialog(){
  if(dialogOpen)return;
  dialogOpen=true;
  final String curTitle=collageTitle, curSub=collageSub;
  javax.swing.SwingUtilities.invokeLater(new Runnable(){
    public void run(){
      try{
        javax.swing.JPanel panel=new javax.swing.JPanel(new java.awt.GridLayout(0,1,4,4));
        javax.swing.JTextField tfTitle=new javax.swing.JTextField(curTitle,22);
        javax.swing.JTextField tfSub=new javax.swing.JTextField(curSub,22);
        panel.add(new javax.swing.JLabel("메인 문구 (비워두면 보조 문구/날짜만 표시):"));
        panel.add(tfTitle);
        panel.add(new javax.swing.JLabel("보조 문구 (비워두면 PHOTO BOOTH / FOUR CUTS 자동 표시):"));
        panel.add(tfSub);
        int res=javax.swing.JOptionPane.showConfirmDialog(null,panel,"네 컷 스탬프 문구 편집",javax.swing.JOptionPane.OK_CANCEL_OPTION,javax.swing.JOptionPane.PLAIN_MESSAGE);
        if(res==javax.swing.JOptionPane.OK_OPTION){
          String t=tfTitle.getText()==null?"":tfTitle.getText().trim();
          String s=tfSub.getText()==null?"":tfSub.getText().trim();
          if(t.length()>36)t=t.substring(0,36);
          if(s.length()>36)s=s.substring(0,36);
          pendingTitle=t; pendingSub=s; captionConfirmed=true;
        } else {
          captionConfirmed=false;
        }
      }catch(Exception ex){
        captionConfirmed=false;
      }finally{
        captionDone=true;
      }
    }
  });
}
void beginSave(boolean jpg){
  if(selected<0)return;
  try{
    // 대화상자를 열기 전에 결과를 확정해서 사진/설정 변경에 영향받지 않는다.
    pendingSave=collageMode>0?makeCollage(true):renderImage(photos.get(selected).original,currentEdit(),0,false);
    saveJpg=jpg;dialogOpen=true;
    selectOutput("결과 이미지 저장 위치", "saveChosen",new File(sketchPath("studio_result."+(jpg?"jpg":"png"))));
  }catch(Exception ex){dialogOpen=false;message="저장 준비 실패: "+ex.getMessage();}
  catch(OutOfMemoryError ex){dialogOpen=false;pendingSave=null;message="저장 메모리가 부족합니다. 다른 앱을 닫거나 사진 크기를 줄여 주세요.";}
}
void writeResult(PImage img,File target,boolean jpg) throws Exception {
  img.loadPixels();BufferedImage out=new BufferedImage(img.width,img.height,jpg?BufferedImage.TYPE_INT_RGB:BufferedImage.TYPE_INT_ARGB);
  for(int y=0;y<img.height;y++)for(int x=0;x<img.width;x++){
    int c=img.pixels[y*img.width+x];
    if(jpg){float a=((c>>>24)&255)/255.0f;c=0xff000000|(round(lerp(255,(c>>16)&255,a))<<16)|(round(lerp(255,(c>>8)&255,a))<<8)|round(lerp(255,c&255,a));}
    out.setRGB(x,y,c);
  }
  File tmp=File.createTempFile("studio-", ".tmp",target.getAbsoluteFile().getParentFile());
  try{
    if(!ImageIO.write(out,jpg?"jpg":"png",tmp))throw new Exception("이미지 인코더를 찾을 수 없습니다.");
    Files.move(tmp.toPath(),target.toPath(),StandardCopyOption.REPLACE_EXISTING);
  }finally{if(tmp.exists())tmp.delete();}
}
void startCamera(){
  beginCameraTask(false);
}
void beginCameraTask(boolean listOnly){
  // 네이티브 호출이 걸려 있는 동안 새 스레드를 계속 만들지 않는다.
  if(cameraTask!=null && cameraTask.worker!=null && cameraTask.worker.isAlive()){
    message="이전 카메라 작업이 아직 응답하지 않습니다. 사진 편집은 가능하며, 재연결은 앱 재실행 후 시도하세요.";return;
  }
  stopCamera();
  if(!listOnly){cropping=draggingCrop=false;collageMode=0;compare=false;live=true;preview=null;videoBuffer.clear();lastRecordedSource=null;}
  cameraTask=new CameraTask(listOnly,devices.clone(),deviceIndex);
  cameraTask.worker=new Thread(cameraTask,"Studio-camera");
  cameraTask.worker.setDaemon(true); // 응답 없는 드라이버 때문에 작업 스레드가 앱 종료를 막지 않도록 한다.
  dirty=true;message=listOnly?"카메라 목록 검색 중…":"카메라 연결 중… (최대 10초, 연결 취소 가능)";
  cameraTask.worker.start();
}
void pollCamera(){
  CameraTask task=cameraTask;
  if(task==null || !task.active)return;
  if(task.found!=null){devices=task.found;deviceIndex=constrain(deviceIndex,0,max(0,devices.length-1));}
  if(task.latest!=null && task.latest!=rawFrame && live){rawFrame=task.latest;dirty=true;}
  if(task.failure!=null){
    String error=task.failure;stopCamera();dirty=true;
    message="웹캠 실패: "+error+" 사진 불러오기는 계속 사용할 수 있습니다.";return;
  }
  if(task.listOnly && task.done){
    task.active=false;message=devices.length==0?"연결된 카메라가 없습니다.":"카메라: "+devices[deviceIndex];return;
  }
  if(System.nanoTime()-task.lastActivity>10000000000L){
    String stage=task.stage;stopCamera();dirty=true;
    message="웹캠 시간 초과 ("+stage+"). 카메라 권한/다른 앱 점유를 확인하세요. 사진 편집은 가능합니다.";
  }
}
void stopCamera(){
  cancelBooth(null);
  cancelCountdown(false);
  if(live)freezeVideoClip();
  live=false;rawFrame=null;
  // draw()에서 stop/dispose를 호출하면 종료 시에도 화면이 멈출 수 있다.
  // 플래그만 전달하고 Capture 생성·읽기·해제는 모두 같은 작업 스레드가 맡는다.
  if(cameraTask!=null)cameraTask.active=false;
}

class CameraTask implements Runnable {
  final boolean listOnly;
  final String[] knownDevices;
  final int choice;
  volatile boolean active=true,done=false;
  volatile String[] found;
  volatile String failure,stage="장치 검색";
  volatile PImage latest;
  volatile long lastActivity=System.nanoTime();
  Thread worker;
  CameraTask(boolean only,String[] names,int index){listOnly=only;knownDevices=names;choice=index;}
  public void run(){
    Capture capture=null;
    try{
      found=knownDevices.length>0 && !listOnly?knownDevices:Capture.list();
      if(!active)return;
      if(found.length==0){failure="카메라를 찾지 못했습니다.";return;}
      if(listOnly)return;
      stage="장치 열기";
      capture=new Capture(MyFilterStudio.this,found[constrain(choice,0,found.length-1)]);
      if(!active)return;
      stage="캡처 시작";capture.start();
      while(active){
        stage="프레임 대기";
        if(capture.available()){
          stage="프레임 읽기";capture.read();
          if(capture.width>0 && capture.height>0){
            // get()으로 독립 복사한 프레임만 전달하여 읽기와 필터 처리의 충돌을 막는다.
            latest=capture.get();lastActivity=System.nanoTime();
          }
        }
        Thread.sleep(12);
      }
    }catch(Throwable ex){
      println("[웹캠] "+stage+": "+ex);ex.printStackTrace();
      failure=stage+" / "+ex.getClass().getSimpleName();
    }finally{
      if(capture!=null){
        try{capture.stop();}catch(Throwable ex){println("[웹캠 종료] "+ex);}
        try{capture.dispose();}catch(Throwable ex){println("[웹캠 해제] "+ex);}
      }
      done=true;
    }
  }
}
void exit(){stopCamera();stopStudioSound();super.exit();}

void loadPresets() {
  for (int i = 0; i < presets.length; i++) presets[i] = null;
  File f = new File(sketchPath("presets.json"));
  if (!f.exists()) return;
  try {
    JSONArray arr = loadJSONArray(f.getAbsolutePath());
    if (arr == null) return;
    for (int i = 0; i < min(arr.size(), presets.length); i++) {
      if (arr.isNull(i)) continue;
      JSONObject obj = arr.getJSONObject(i);
      if (obj == null) continue;
      Edit e = new Edit();
      e.filter = constrain(obj.getInt("filter", 0), 0, filterNames.length - 1);
      e.brightness = constrain(obj.getFloat("brightness", 0), -100, 100);
      e.contrast = constrain(obj.getFloat("contrast", 1), 0.2f, 2.5f);
      e.saturation = constrain(obj.getFloat("saturation", 1), 0, 2);
      e.strength = constrain(obj.getFloat("strength", 1), 0, 1);
      e.pixel = constrain(obj.getFloat("pixel", 1.5f), 0.3f, 5);
      String lbl = obj.getString("label", filterNames[e.filter]);
      presets[i] = new Preset(lbl, e);
    }
  } catch (Exception ex) {
    println("[프리셋 로드 실패] " + ex);
  }
}

void savePresetsToDisk() {
  try {
    JSONArray arr = new JSONArray();
    for (int i = 0; i < presets.length; i++) {
      if (presets[i] == null) {
        arr.setJSONObject(i, null);
      } else {
        Edit e = presets[i].edit;
        JSONObject obj = new JSONObject();
        obj.setString("label", presets[i].label);
        obj.setInt("filter", e.filter);
        obj.setFloat("brightness", e.brightness);
        obj.setFloat("contrast", e.contrast);
        obj.setFloat("saturation", e.saturation);
        obj.setFloat("strength", e.strength);
        obj.setFloat("pixel", e.pixel);
        arr.setJSONObject(i, obj);
      }
    }
    saveJSONArray(arr, sketchPath("presets.json"));
  } catch (Exception ex) {
    message = "프리셋 파일 저장 실패: " + ex.getMessage();
  }
}

boolean hasSupportedImageExt(String name) {
  if (name == null) return false;
  String n = name.toLowerCase(java.util.Locale.ROOT);
  return n.endsWith(".jpg") || n.endsWith(".jpeg") || n.endsWith(".png");
}

void enqueueDroppedFiles(java.util.List<?> items) {
  if (items == null || items.isEmpty()) return;
  synchronized (dropLock) {
    for (Object obj : items) {
      if (obj instanceof File) pendingDrops.add((File) obj);
    }
    if (!pendingDrops.isEmpty()) dropDone = true;
  }
}

void processDroppedBatch(ArrayList<File> rawBatch) {
  final int MAX_DROP = 40;
  ArrayList<File> candidates = new ArrayList<File>();
  int skipped = 0, capped = 0;
  for (File item : rawBatch) {
    if (item == null || !item.exists()) { skipped++; continue; }
    if (item.isDirectory()) {
      File[] children = item.listFiles();
      if (children != null) {
        java.util.Arrays.sort(children, new java.util.Comparator<File>() {
          public int compare(File a, File b) { return a.getName().compareToIgnoreCase(b.getName()); }
        });
        for (File ch : children) {
          if (ch.isFile() && hasSupportedImageExt(ch.getName())) {
            if (candidates.size() < MAX_DROP) candidates.add(ch);
            else capped++;
          }
        }
      }
    } else if (item.isFile()) {
      if (hasSupportedImageExt(item.getName())) {
        if (candidates.size() < MAX_DROP) candidates.add(item);
        else capped++;
      } else {
        skipped++;
      }
    }
  }
  if (candidates.isEmpty()) {
    message = "드롭 불러오기 실패: JPG 또는 PNG 이미지 파일(또는 사진 폴더)을 드롭해 주세요.";
    return;
  }
  int added = 0, lastW = 0, lastH = 0;
  String lastName = "";
  boolean oom = false;
  for (File f : candidates) {
    try {
      PImage img = loadImage(f.getAbsolutePath());
      if (img == null || img.width <= 0 || img.height <= 0) { skipped++; continue; }
      photos.add(new Photo(img, f.getName()));
      added++;
      lastName = f.getName();
      lastW = img.width;
      lastH = img.height;
    } catch (Exception ex) {
      skipped++;
    } catch (OutOfMemoryError ex) {
      oom = true;
      break;
    }
  }
  if (added > 0) {
    cancelBooth(null);
    stopCamera();
    selected = photos.size() - 1;
    listOffset = max(0, selected - 4);
    cropping = draggingCrop = compare = draggingSplit = false;
    changed();
    String extra = "";
    if (skipped > 0) extra += " · 제외 " + skipped + "개";
    if (capped > 0) extra += " · 최대 " + MAX_DROP + "장 제한";
    if (oom) extra += " · 메모리 부족으로 일부만 추가됨";
    if (added == 1) {
      message = "드롭하여 추가됨: " + lastName + " (" + lastW + " × " + lastH + ")" + extra;
    } else {
      message = "드래그 앤 드롭으로 사진 " + added + "장을 추가했습니다. (현재: " + lastName + ")" + extra;
    }
  } else if (oom) {
    message = "메모리가 부족합니다. 사진 크기나 개수를 줄여 주세요.";
  } else {
    message = "드롭 불러오기 실패: 유효한 JPG / PNG 이미지를 읽을 수 없습니다.";
  }
}

void setupDropTarget() {
  try {
    Object nat = getSurface().getNative();
    if (!(nat instanceof Component)) return;
    Component comp = (Component) nat;
    new DropTarget(comp, DnDConstants.ACTION_COPY_OR_MOVE, new DropTargetAdapter() {
      public void dragEnter(DropTargetDragEvent dtde) {
        if (!dialogOpen && !captureReview && !textFilterOpen && !countingDown && !boothActive && dtde.isDataFlavorSupported(DataFlavor.javaFileListFlavor)) {
          dragHover = true;
          dtde.acceptDrag(DnDConstants.ACTION_COPY);
        } else {
          dragHover = false;
          dtde.rejectDrag();
        }
      }
      public void dragOver(DropTargetDragEvent dtde) {
        if (!dialogOpen && !captureReview && !textFilterOpen && !countingDown && !boothActive && dtde.isDataFlavorSupported(DataFlavor.javaFileListFlavor)) {
          dragHover = true;
          dtde.acceptDrag(DnDConstants.ACTION_COPY);
        } else {
          dragHover = false;
          dtde.rejectDrag();
        }
      }
      public void dragExit(DropTargetEvent dte) {
        dragHover = false;
      }
      public void drop(DropTargetDropEvent dtde) {
        dragHover = false;
        if (dialogOpen || captureReview || textFilterOpen || countingDown || boothActive || !dtde.isDataFlavorSupported(DataFlavor.javaFileListFlavor)) {
          dtde.rejectDrop();
          return;
        }
        try {
          dtde.acceptDrop(DnDConstants.ACTION_COPY);
          Transferable tr = dtde.getTransferable();
          Object data = tr.getTransferData(DataFlavor.javaFileListFlavor);
          if (data instanceof java.util.List<?>) {
            enqueueDroppedFiles((java.util.List<?>) data);
          }
          dtde.dropComplete(true);
        } catch (Exception ex) {
          try { dtde.dropComplete(false); } catch (Exception ignored) {}
        }
      }
    }, true);
  } catch (Throwable ex) {
    println("[드래그앤드롭 초기화 생략] " + ex);
  }
}
