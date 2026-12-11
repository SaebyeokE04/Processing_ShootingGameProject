// CH14: OpenCV Haar 분류기로 얼굴 위치를 찾는다. 사람의 신원을 식별하는 기능은 아니다.
FaceWorker faceWorker;
long faceEpoch=0,lastFaceRequest=-10000;
PImage lastFaceFrame;
Photo lastFacePhoto;
Edit lastFaceEdit;
String faceNotice="스티커를 선택하면 얼굴을 찾습니다.";
boolean faceNativeLoaded=false;

class FaceBox{
  final float x,y,w,h;
  FaceBox(float xx,float yy,float ww,float hh){x=xx;y=yy;w=ww;h=hh;}
}
class FaceJob{
  final PImage source;final Photo photo;final Edit edit;final long epoch,requested;
  FaceJob(PImage s,Photo p,Edit e){source=s;photo=p;edit=e;epoch=faceEpoch;requested=videoNow();}
}
class FaceResult{
  final FaceJob job;final FaceBox[] boxes;
  FaceResult(FaceJob j,FaceBox[] b){job=j;boxes=b;}
}
void pollFaceTracking(){
  if(faceWorker!=null && faceWorker.result!=null){
    FaceResult r=faceWorker.result;faceWorker.result=null;
    if(r.job.photo==null){
      if(live && faceEpoch==r.job.epoch && videoNow()-r.job.requested<1000){cameraEdit.faces=r.boxes;dirty=true;}
    }else if(photos.contains(r.job.photo) && r.job.photo.edit==r.job.edit){
      r.job.edit.faces=r.boxes;r.job.photo.renderedThumb=null;
      if(!live && selected>=0 && photos.get(selected)==r.job.photo)dirty=true;
      if(captureReview && reviewPhotos.contains(r.job.photo))refreshReviewStill();
    }
    faceNotice=r.boxes.length==0?"얼굴을 찾지 못했습니다. 정면 사진을 사용해 주세요.":"얼굴 "+r.boxes.length+"개를 찾았습니다.";
    filterTileEdit=null;
  }
  if(faceWorker!=null && faceWorker.failure!=null){faceNotice=faceWorker.failure;return;}
  if(captureReview || textFilterOpen || cropping || collageMode>0)return;
  if(live){
    if(cameraEdit.sticker==0 || rawFrame==null)return;
    long now=videoNow();
    if(now-lastFaceRequest<200 || lastFaceFrame==rawFrame)return;
    lastFaceFrame=rawFrame;lastFaceRequest=now;queueFaceJob(new FaceJob(rawFrame,null,cameraEdit));
  }else if(selected>=0){
    Photo p=photos.get(selected);
    if(p.edit.sticker>0 && p.edit.faces==null && (lastFacePhoto!=p || lastFaceEdit!=p.edit)){
      lastFacePhoto=p;lastFaceEdit=p.edit;queueFaceJob(new FaceJob(p.original,p,p.edit));
    }
  }
}
void queueFaceJob(FaceJob job){
  if(faceWorker==null){faceWorker=new FaceWorker();faceWorker.thread=new Thread(faceWorker,"Studio-face-detection");faceWorker.thread.setDaemon(true);faceWorker.thread.start();}
  if(job.photo!=null)faceWorker.photoJobs.offer(job);
  else synchronized(faceWorker){faceWorker.pending=job;}
  faceNotice="얼굴 위치를 찾고 있습니다…";
}
void resetCameraFaces(){faceEpoch++;lastFaceFrame=null;lastFaceRequest=-10000;cameraEdit.faces=null;}
void stopFaceTracking(){if(faceWorker!=null){faceWorker.running=false;faceWorker.photoJobs.clear();faceWorker.pending=null;faceWorker.result=null;}}

class NativeFaceDetector{
  final org.opencv.objdetect.CascadeClassifier cascade;
  NativeFaceDetector() throws Exception{
    File jar=new File(gab.opencv.OpenCV.class.getProtectionDomain().getCodeSource().getLocation().toURI());
    File library=jar.getParentFile();
    // 오래된 래퍼의 java.library.path 변경 대신 절대 경로로 로드하여 Java 17에서도 실행한다.
    if(!faceNativeLoaded){
      String arch=System.getProperty("sun.arch.data.model","64");
      File nativeFile=new File(library,"windows"+arch+"/opencv_java245.dll");
      if(!nativeFile.isFile())throw new java.io.IOException("OpenCV Windows 라이브러리를 찾지 못했습니다.");
      System.load(nativeFile.getAbsolutePath());faceNativeLoaded=true;
    }
    File xml=new File(library,"cascade-files/haarcascade_frontalface_alt.xml");
    if(!xml.isFile())throw new java.io.IOException("얼굴 검출 모델 파일이 없습니다.");
    cascade=new org.opencv.objdetect.CascadeClassifier(xml.getAbsolutePath());
    if(cascade.empty())throw new java.io.IOException("얼굴 검출 모델을 읽을 수 없습니다.");
  }
  FaceBox[] detect(PImage source){
    source.loadPixels();float s=min(1,360.0f/max(source.width,source.height));
    int w=max(1,round(source.width*s)),h=max(1,round(source.height*s));byte[] pixels=new byte[w*h];
    for(int y=0;y<h;y++)for(int x=0;x<w;x++){
      int sx=min(source.width-1,(int)((x+.5f)*source.width/w)),sy=min(source.height-1,(int)((y+.5f)*source.height/h));
      pixels[y*w+x]=(byte)round(luma(source.pixels[sy*source.width+sx]));
    }
    org.opencv.core.Mat gray=new org.opencv.core.Mat(h,w,org.opencv.core.CvType.CV_8UC1);
    org.opencv.core.MatOfRect found=new org.opencv.core.MatOfRect();
    try{
      gray.put(0,0,pixels);
      cascade.detectMultiScale(gray,found,1.1,4,0,new org.opencv.core.Size(25,25),new org.opencv.core.Size());
      org.opencv.core.Rect[] rects=found.toArray();FaceBox[] boxes=new FaceBox[rects.length];
      for(int i=0;i<rects.length;i++){org.opencv.core.Rect r=rects[i];boxes[i]=new FaceBox(r.x/(float)w,r.y/(float)h,r.width/(float)w,r.height/(float)h);}
      return boxes;
    }finally{gray.release();found.release();}
  }
}
class FaceWorker implements Runnable{
  volatile boolean running=true;volatile FaceJob pending;volatile FaceResult result;volatile String failure;
  final java.util.concurrent.ConcurrentLinkedQueue<FaceJob> photoJobs=new java.util.concurrent.ConcurrentLinkedQueue<FaceJob>();
  Thread thread;
  public void run(){
    try{
      NativeFaceDetector detector=new NativeFaceDetector();
      while(running){
        if(result!=null){Thread.sleep(20);continue;}
        FaceJob job=photoJobs.poll();
        if(job==null)synchronized(this){job=pending;pending=null;}
        if(job==null){Thread.sleep(20);continue;}
        FaceBox[] boxes=detector.detect(job.source);
        if(running)result=new FaceResult(job,boxes);
      }
    }catch(Throwable ex){failure="얼굴 검출 사용 불가: OpenCV 설치를 확인하고 다시 실행하세요.";println("[얼굴 검출] "+ex);}
    finally{photoJobs.clear();pending=null;}
  }
}
float[] originalToOutput(float x,float y,Edit e,boolean uncropped,int w,int h){
  float u=x,v=y;
  if(e.turns==1){u=1-y;v=x;}else if(e.turns==2){u=1-x;v=1-y;}else if(e.turns==3){u=y;v=1-x;}
  if(e.flip)u=1-u;
  return new float[]{(u-(uncropped?0:e.cx))/(uncropped?1:e.cw)*w,(v-(uncropped?0:e.cy))/(uncropped?1:e.ch)*h};
}
void drawFaceStickers(PImage out,PImage source,Edit e,boolean uncropped){
  if(e.sticker==0 || e.faces==null || e.faces.length==0)return;
  BufferedImage canvas=new BufferedImage(out.width,out.height,BufferedImage.TYPE_INT_ARGB);
  canvas.setRGB(0,0,out.width,out.height,out.pixels,0,out.width);
  java.awt.Graphics2D g=canvas.createGraphics();
  try{
    g.setRenderingHint(java.awt.RenderingHints.KEY_ANTIALIASING,java.awt.RenderingHints.VALUE_ANTIALIAS_ON);
    float[] p=originalToOutput(0,0,e,uncropped,out.width,out.height),px=originalToOutput(1,0,e,uncropped,out.width,out.height),py=originalToOutput(0,1,e,uncropped,out.width,out.height);
    g.setTransform(new java.awt.geom.AffineTransform((px[0]-p[0])/source.width,(px[1]-p[1])/source.width,(py[0]-p[0])/source.height,(py[1]-p[1])/source.height,p[0],p[1]));
    for(FaceBox box:e.faces){
      float fw=box.w*source.width*e.stickerScale,fh=box.h*source.height*e.stickerScale;
      float x=(box.x+box.w/2)*source.width-fw/2,y=box.y*source.height;
      g.setStroke(new java.awt.BasicStroke(max(1,fw*.025f),java.awt.BasicStroke.CAP_ROUND,java.awt.BasicStroke.JOIN_ROUND));
      if(e.sticker==1){
        for(int side=0;side<2;side++){
          float xx=x+(side==0?.02f:.67f)*fw;
          java.awt.geom.Path2D ear=new java.awt.geom.Path2D.Float();ear.moveTo(xx,y+fh*.15f);ear.lineTo(xx+fw*.12f,y-fh*.30f);ear.lineTo(xx+fw*.31f,y+fh*.10f);ear.closePath();
          g.setColor(new java.awt.Color(58,45,67));g.fill(ear);g.setColor(new java.awt.Color(255,183,194));
          java.awt.geom.Path2D inner=new java.awt.geom.Path2D.Float();inner.moveTo(xx+fw*.07f,y+fh*.08f);inner.lineTo(xx+fw*.125f,y-fh*.16f);inner.lineTo(xx+fw*.22f,y+fh*.06f);inner.closePath();g.fill(inner);
        }
      }else if(e.sticker==2){
        java.awt.geom.Path2D crown=new java.awt.geom.Path2D.Float();crown.moveTo(x+fw*.08f,y+fh*.03f);crown.lineTo(x+fw*.01f,y-fh*.31f);crown.lineTo(x+fw*.30f,y-fh*.12f);crown.lineTo(x+fw*.5f,y-fh*.43f);crown.lineTo(x+fw*.70f,y-fh*.12f);crown.lineTo(x+fw*.99f,y-fh*.31f);crown.lineTo(x+fw*.92f,y+fh*.03f);crown.closePath();
        g.setColor(new java.awt.Color(255,212,100));g.fill(crown);g.setColor(new java.awt.Color(135,84,36));g.draw(crown);
        g.setColor(new java.awt.Color(246,126,141));g.fill(new java.awt.geom.Ellipse2D.Float(x+fw*.45f,y-fh*.06f,fw*.1f,fw*.1f));
      }else{
        g.setColor(new java.awt.Color(27,38,61,225));
        for(int side=0;side<2;side++)g.fill(new java.awt.geom.RoundRectangle2D.Float(x+fw*(.04f+side*.51f),y+fh*.30f,fw*.41f,fh*.25f,fw*.08f,fw*.08f));
        g.draw(new java.awt.geom.Line2D.Float(x+fw*.44f,y+fh*.36f,x+fw*.56f,y+fh*.36f));
        g.setColor(new java.awt.Color(255,255,255,175));for(int side=0;side<2;side++)g.draw(new java.awt.geom.Line2D.Float(x+fw*(.13f+side*.51f),y+fh*.34f,x+fw*(.08f+side*.51f),y+fh*.45f));
      }
    }
    canvas.getRGB(0,0,out.width,out.height,out.pixels,0,out.width);
  }finally{g.dispose();}
}
