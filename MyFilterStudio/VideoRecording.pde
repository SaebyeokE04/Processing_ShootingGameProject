// CH17의 연속 프레임 → 움직이는 GIF. 화면 전체 대신 필터 결과만 프레임으로 보관한다.
// 메모리는 JPEG 압축으로 아끼고, 최종 출력은 Java 기본 ImageIO로 GIF를 작성한다.
final int VIDEO_SAMPLE_FPS=8, VIDEO_WIDTH=640, VIDEO_HEIGHT=480;
final long VIDEO_WINDOW_MS=10000;
boolean recordVideo=true;
final int videoSpeed=4; // 미리보기와 저장은 모두 4배속 고정
ArrayList<RecordedFrame> videoBuffer=new ArrayList<RecordedFrame>();
PImage lastRecordedSource;
VideoClip latestVideoClip, pendingVideoClip;
// 첫 컷은 직전 기록, 다음 컷은 직전 셔터 이후만 수집한다. 경계 프레임의 JPEG 바이트는 공유한다.
CaptureSession boothSession;
ArrayList<RecordedFrame> boothVideoFrames=new ArrayList<RecordedFrame>();
long boothVideoStarted;
final long BOOTH_VIDEO_MAX_MS=60000;
GifPlayback boothReplay;
int boothReplayCut=0;
int pendingVideoSpeed;
volatile boolean videoBusy=false,videoFolderDone=false;
volatile File videoFolderChoice;
volatile String videoExportResult;

long videoNow(){return System.nanoTime()/1000000L;}
void updateVideoRecording(){
  if(!live || !recordVideo || rawFrame==null || preview==null || lastRecordedSource==rawFrame)return;
  long now=videoNow();pruneVideoFrames(now);
  if(!videoBuffer.isEmpty() && now-videoBuffer.get(videoBuffer.size()-1).timeMs<1000/VIDEO_SAMPLE_FPS)return;
  try{
    byte[] jpeg=encodeVideoFrame(preview);
    RecordedFrame frame=new RecordedFrame(now,jpeg);
    videoBuffer.add(frame);lastRecordedSource=rawFrame;
    if(boothActive && boothSession!=null && now-boothVideoStarted<=BOOTH_VIDEO_MAX_MS && boothVideoFrames.size()<VIDEO_SAMPLE_FPS*60+1)boothVideoFrames.add(frame);
    while(videoBuffer.size()>VIDEO_SAMPLE_FPS*10)videoBuffer.remove(0);
  }catch(Exception ex){recordVideo=false;message="영상 기록 실패: "+ex.getMessage();}
}
class CaptureSession{VideoClip clip;final ArrayList<VideoClip> segments=new ArrayList<VideoClip>();}
void beginBoothVideo(){
  boothSession=new CaptureSession();boothVideoFrames.clear();boothVideoStarted=videoNow();
  boothReplay=null;boothReplayCut=0;
  if(recordVideo && preview!=null)try{boothVideoFrames.add(new RecordedFrame(boothVideoStarted,encodeVideoFrame(preview)));}
  catch(Exception ex){recordVideo=false;message="네 컷 GIF 기록을 시작하지 못했습니다.";}
}
VideoClip captureBoothSegment(){
  VideoClip clip=null;long now=videoNow();
  try{
    if(recordVideo && preview!=null){
      RecordedFrame boundary=new RecordedFrame(now,encodeVideoFrame(preview));
      ArrayList<RecordedFrame> frames=new ArrayList<RecordedFrame>();
      // 첫 컷만 순환 버퍼를 읽는다. 이후에는 직전 셔터에서 시작한 목록만 사용한다.
      if(boothCount==0){
        pruneVideoFrames(now);java.util.TreeMap<Long,RecordedFrame> first=new java.util.TreeMap<Long,RecordedFrame>();
        for(RecordedFrame f:videoBuffer)if(f.timeMs>=now-VIDEO_WINDOW_MS && f.timeMs<now)first.put(f.timeMs,f);
        for(RecordedFrame f:boothVideoFrames)if(f.timeMs>=now-VIDEO_WINDOW_MS && f.timeMs<now)first.put(f.timeMs,f);
        frames.addAll(first.values());
      }
      else for(RecordedFrame f:boothVideoFrames)if(f.timeMs<now)frames.add(f);
      frames.add(boundary);
      if(frames.size()>=2 && now>frames.get(0).timeMs)clip=new VideoClip(frames,now,boothCount==0?VIDEO_WINDOW_MS:BOOTH_VIDEO_MAX_MS);
      boothVideoFrames.clear();boothVideoFrames.add(boundary);boothVideoStarted=now;
    }else boothVideoFrames.clear();
  }catch(Exception ex){recordVideo=false;boothVideoFrames.clear();message="촬영 구간 GIF 기록 실패: "+ex.getMessage();}
  if(boothSession!=null)boothSession.segments.add(clip);
  boothReplay=clip==null?null:new GifPlayback(clip,videoSpeed,now);boothReplayCut=boothCount+1;
  return clip;
}
CaptureSession finishBoothVideo(){
  CaptureSession result=boothSession;
  if(result!=null && recordVideo && result.segments.size()==4){
    ArrayList<RecordedFrame> frames=new ArrayList<RecordedFrame>();boolean complete=true;
    for(VideoClip segment:result.segments){
      if(segment==null){complete=false;break;}
      // 이전 구간의 끝 시각은 다음 구간의 시작이다. 끝 경계는 다음 구간에서 한 번만 쓴다.
      for(RecordedFrame f:segment.frames)if(f.timeMs<segment.endMs && (frames.isEmpty() || f.timeMs>frames.get(frames.size()-1).timeMs))frames.add(f);
    }
    if(complete && frames.size()>=2)result.clip=new VideoClip(frames,result.segments.get(3).endMs,BOOTH_VIDEO_MAX_MS);
  }
  boothVideoFrames.clear();boothSession=null;boothReplay=null;return result;
}
void discardBoothVideo(){boothVideoFrames.clear();boothSession=null;boothReplay=null;}
void pruneVideoFrames(long now){while(!videoBuffer.isEmpty() && videoBuffer.get(0).timeMs<now-VIDEO_WINDOW_MS)videoBuffer.remove(0);}
VideoClip rollingVideoClip(){
  long now=videoNow();pruneVideoFrames(now);
  return videoBuffer.size()<2?null:new VideoClip(new ArrayList<RecordedFrame>(videoBuffer),now);
}
void freezeVideoClip(){VideoClip clip=rollingVideoClip();if(clip!=null)latestVideoClip=clip;}
VideoClip availableVideoClip(){return live && recordVideo?rollingVideoClip():latestVideoClip;}
boolean videoReady(){return availableVideoClip()!=null;}
String videoStatus(){
  VideoClip clip=availableVideoClip();
  if(videoBusy)return "연속 프레임과 GIF를 저장하고 있습니다. 사진 편집은 계속 사용할 수 있습니다.";
  if(live && recordVideo)return "● 최근 "+(clip==null?"0.0":nf(clip.durationMs()/1000.0f,1,1))+" / 10초 기록 중 · 촬영 후 GIF 저장";
  return clip==null?"웹캠을 켜면 촬영 전 최근 10초를 자동 기록합니다.":"최근 영상 "+nf(clip.durationMs()/1000.0f,1,1)+"초 → "+videoSpeed+"배속 약 "+nf(clip.durationMs()/1000.0f/videoSpeed,1,1)+"초 · 소리 없음";
}
byte[] encodeVideoFrame(PImage source) throws Exception{
  source.loadPixels();
  BufferedImage original=new BufferedImage(source.width,source.height,BufferedImage.TYPE_INT_ARGB);
  original.setRGB(0,0,source.width,source.height,source.pixels,0,source.width);
  BufferedImage canvas=new BufferedImage(VIDEO_WIDTH,VIDEO_HEIGHT,BufferedImage.TYPE_INT_RGB);
  java.awt.Graphics2D gfx=canvas.createGraphics();
  try{
    gfx.setColor(java.awt.Color.BLACK);gfx.fillRect(0,0,VIDEO_WIDTH,VIDEO_HEIGHT);
    gfx.setRenderingHint(java.awt.RenderingHints.KEY_INTERPOLATION,java.awt.RenderingHints.VALUE_INTERPOLATION_BILINEAR);
    float s=min(VIDEO_WIDTH/(float)source.width,VIDEO_HEIGHT/(float)source.height);
    int w=max(1,round(source.width*s)),h=max(1,round(source.height*s));
    gfx.drawImage(original,(VIDEO_WIDTH-w)/2,(VIDEO_HEIGHT-h)/2,w,h,null);
  }finally{gfx.dispose();}
  java.io.ByteArrayOutputStream bytes=new java.io.ByteArrayOutputStream();
  if(!ImageIO.write(canvas,"jpg",bytes))throw new java.io.IOException("JPEG 인코더가 없습니다.");
  return bytes.toByteArray();
}

void videoFolderChosen(File folder){videoFolderChoice=folder;videoFolderDone=true;}
void beginVideoExport(){
  pendingVideoClip=currentViewVideoClip();if(pendingVideoClip==null){message="선택한 촬영에 저장할 GIF 기록이 없습니다.";return;}
  pendingVideoSpeed=videoSpeed;dialogOpen=true;
  try{selectFolder("연속 프레임과 GIF를 저장할 상위 폴더 선택","videoFolderChosen");}
  catch(Exception ex){dialogOpen=false;pendingVideoClip=null;message="저장 폴더 선택 실패: "+ex.getMessage();}
}
void pollVideoExport(){
  if(videoExportResult!=null){message=videoExportResult;videoExportResult=null;}
  if(!videoFolderDone)return;
  videoFolderDone=false;dialogOpen=false;
  final File folder=videoFolderChoice;final VideoClip clip=pendingVideoClip;final int speed=pendingVideoSpeed;
  pendingVideoClip=null;
  if(folder==null){message="GIF 저장을 취소했습니다.";return;}
  if(clip==null){message="저장할 기록이 없습니다.";return;}
  videoBusy=true;message="연속 프레임을 저장하고 반복 재생 GIF로 합치는 중입니다…";
  Thread exporter=new Thread(new Runnable(){public void run(){
    try{File result=exportVideoClip(clip,folder,speed);videoExportResult="GIF 저장 완료: "+result.getAbsolutePath();}
    catch(Exception ex){videoExportResult="GIF 저장 실패: "+ex.getMessage();ex.printStackTrace();}
    finally{videoBusy=false;}
  }},"Studio-gif-export");
  exporter.setDaemon(true);exporter.start();
}

class RecordedFrame{
  final long timeMs;final byte[] jpeg;
  RecordedFrame(long t,byte[] data){timeMs=t;jpeg=data;}
}
class VideoClip{
  final ArrayList<RecordedFrame> frames;final long endMs,maxDurationMs;
  VideoClip(ArrayList<RecordedFrame> list,long end){this(list,end,VIDEO_WINDOW_MS);}
  VideoClip(ArrayList<RecordedFrame> list,long end,long maxMs){frames=list;endMs=end;maxDurationMs=maxMs;}
  long durationMs(){return Math.max(1L,Math.min(maxDurationMs,endMs-frames.get(0).timeMs));}
  ArrayList<RecordedFrame> timeline(){
    // 실제 도착 시각을 8fps 시간 격자에 맞춘다. 느린 카메라는 이전 프레임을 유지한다.
    // 단순히 도착한 장수로 FPS를 정하면 저성능 PC에서 배속이 달라지는 문제를 피한다.
    ArrayList<RecordedFrame> result=new ArrayList<RecordedFrame>();
    int n=max(1,(int)Math.ceil(durationMs()*VIDEO_SAMPLE_FPS/1000.0));int source=0;
    long start=frames.get(0).timeMs;
    for(int i=0;i<n;i++){
      long t=start+i*1000/VIDEO_SAMPLE_FPS;
      while(source+1<frames.size() && frames.get(source+1).timeMs<=t)source++;
      result.add(frames.get(source));
    }
    return result;
  }
}

File exportVideoClip(VideoClip clip,File parent,int speed) throws Exception{
  if(speed!=1 && speed!=2 && speed!=4 && speed!=8)throw new java.io.IOException("지원하지 않는 배속입니다.");
  if(clip==null || clip.frames.size()<2)throw new java.io.IOException("기록된 프레임이 부족합니다.");
  if(!parent.isDirectory())throw new java.io.IOException("저장할 폴더를 찾을 수 없습니다.");
  String stamp=new java.text.SimpleDateFormat("yyyyMMdd_HHmmss").format(new java.util.Date());
  // 새 폴더를 만들어 기존 프레임/영상을 덮어쓰지 않는다.
  File destination=Files.createTempDirectory(parent.toPath(),"studio_gif_"+stamp+"_").toFile();
  try{
    File frameDir=new File(destination,"frames");if(!frameDir.mkdir())throw new java.io.IOException("프레임 폴더 생성 실패");
    ArrayList<RecordedFrame> timeline=clip.timeline();
    for(int i=0;i<timeline.size();i++)Files.write(new File(frameDir,String.format(java.util.Locale.ROOT,"img-%04d.jpg",i+1)).toPath(),timeline.get(i).jpeg);
    File temp=new File(destination,"gif.partial");
    int gifFrames=writeAnimatedGif(temp,timeline,VIDEO_SAMPLE_FPS*speed);
    File movie=new File(destination,"timelapse.gif");Files.move(temp.toPath(),movie.toPath());
    String info="나만의 필터 스튜디오 — 연속 프레임 GIF\n"+
      "frames/img-0001.jpg부터 번호순으로 연결합니다.\n"+
      "기록: 약 "+clip.durationMs()+"ms / 시간 격자: "+VIDEO_SAMPLE_FPS+"fps\n"+
      "원본 프레임 수: "+timeline.size()+" / GIF 프레임 수: "+gifFrames+" / 배속: "+speed+"배\n"+
      "출력: 640×480, 움직이는 GIF, 무한 반복, 소리 없음. 사진 비율 유지 및 검은 여백.\n"+
      "GIF는 256색 팔레트와 1/100초 단위 지연 시간을 사용합니다. 앱의 재생과 저장은 4배속 고정입니다.\n"+
      "프레임별 필터와 조절값은 기록 당시의 화면을 따릅니다. 이후 사진 편집은 영상에 소급 적용되지 않습니다.\n";
    Files.write(new File(destination,"GIF정보.txt").toPath(),info.getBytes(java.nio.charset.StandardCharsets.UTF_8));
    return movie;
  }catch(Exception ex){throw new java.io.IOException(ex.getMessage()+" (부분 저장 위치: "+destination.getAbsolutePath()+")",ex);}
}
