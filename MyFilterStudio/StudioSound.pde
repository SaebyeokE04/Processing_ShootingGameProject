boolean soundEnabled=true,musicWanted=true;
float soundVolume=0.35f;
StudioSound studioSound;
volatile File musicChoice;
volatile boolean musicChoiceDone=false;

void startStudioSound(){
  if(studioSound!=null && studioSound.thread!=null && studioSound.thread.isAlive())return;
  studioSound=new StudioSound(dataPath("countdown.wav"),dataPath("shutter.wav"),dataPath("studio_bgm.wav"));
  studioSound.thread=new Thread(studioSound,"Studio-audio");studioSound.thread.setDaemon(true);studioSound.thread.start();
}
void stopStudioSound(){if(studioSound!=null)studioSound.running=false;}
void playStudioCue(String cue){if(studioSound!=null && soundEnabled && soundVolume>0 && studioSound.ready)studioSound.cues.offer(cue);}
void musicChosen(File file){musicChoice=file;musicChoiceDone=true;}
void pollStudioSound(){
  if(studioSound!=null){
    studioSound.master.level=soundEnabled?soundVolume:0;
    studioSound.wantMusic=captureReview && musicWanted && soundEnabled && soundVolume>0;
    if(studioSound.notice!=null){message=studioSound.notice;studioSound.notice=null;}
  }
  if(musicChoiceDone){
    musicChoiceDone=false;dialogOpen=false;File file=musicChoice;
    if(file==null){message="음악 선택을 취소했습니다.";return;}
    String name=file.getName().toLowerCase(java.util.Locale.ROOT);
    if(!name.endsWith(".wav") && !name.endsWith(".mp3") && !name.endsWith(".aif") && !name.endsWith(".aiff")){message="WAV, MP3, AIFF 음악을 선택하세요.";return;}
    if(studioSound==null || !studioSound.ready){message="사운드가 준비되지 않았습니다. 상태 안내를 확인하세요.";return;}
    studioSound.newMusic=file.getAbsolutePath();message="음악을 불러오는 중입니다…";
  }
}
void soundAction(String id){
  if(id.equals("soundtoggle")){soundEnabled=!soundEnabled;if(studioSound!=null){studioSound.master.level=soundEnabled?soundVolume:0;if(!soundEnabled){studioSound.wantMusic=false;studioSound.cues.clear();}}}
  else if(id.equals("soundmusic"))musicWanted=!musicWanted;
  else if(id.equals("sounddown"))soundVolume=constrain(soundVolume-0.1f,0,1);
  else if(id.equals("soundup"))soundVolume=constrain(soundVolume+0.1f,0,1);
  else if(id.equals("soundload") && !dialogOpen){dialogOpen=true;try{selectInput("미리보기 배경음악 선택 (MP3/WAV/AIFF)","musicChosen");}catch(Exception ex){dialogOpen=false;message="음악 선택 실패: "+ex.getMessage();}}
}
String soundStatus(){
  if(studioSound==null)return "사운드 준비 전";
  if(studioSound.failure!=null)return "사운드 사용 불가 · 사진 편집 가능";
  if(!studioSound.ready)return "사운드 준비 중…";
  if(!soundEnabled || soundVolume==0)return "소리 꺼짐";
  return studioSound.playing?"음악 재생 중":"음악 일시정지";
}
void drawMainSoundControls(){
  button("soundtoggle",soundEnabled?"소리 ON":"소리 OFF",330,63,90,24,soundEnabled,true);
  button("sounddown","-",428,63,28,24,false,true);
  fill(192,208,220);textSize(11);textAlign(CENTER,CENTER);text(round(soundVolume*100)+"%",484,75);textAlign(LEFT,BASELINE);
  button("soundup","+",512,63,28,24,false,true);
  fill(142,159,180);textSize(11);text(soundStatus(),552,80);
}
void drawReviewSoundControls(){
  fill(13,19,29);noStroke();rect(208,580,784,50,6);
  float[] left=studioSound==null?null:studioSound.waveLeft;
  float[] right=studioSound==null?null:studioSound.waveRight;
  boolean active=studioSound!=null && studioSound.playing && soundEnabled && soundVolume>0;
  drawAudioWave(left,active,236,592,744,18,color(82,214,181));
  drawAudioWave(right,active,236,615,744,18,color(103,167,239));
  fill(133,157,178);textSize(10);text("L",218,597);text("R",218,620);
  button("soundtoggle",soundEnabled?"소리 ON":"소리 OFF",208,640,112,32,soundEnabled,true);
  boolean ready=studioSound!=null && studioSound.ready;
  button("soundmusic",musicWanted?"음악 일시정지":"음악 재생",330,640,112,32,musicWanted,ready);
  button("soundload","음악 선택",452,640,112,32,false,ready && !dialogOpen);
  button("sounddown","-",574,640,32,32,false,true);
  fill(190,209,221);textSize(12);textAlign(CENTER,CENTER);text("음량 "+round(soundVolume*100)+"%",651,656);textAlign(LEFT,BASELINE);
  button("soundup","+",698,640,32,32,false,true);
  fill(150,175,191);textSize(11);text(soundStatus(),748,660);
}
void drawAudioWave(float[] values,boolean active,float x,float y,float w,float amplitude,int c){
  stroke(c);strokeWeight(1);noFill();
  // CH15: 오디오 버퍼의 -1~1 값을 화면 좌표로 바꿔 인접 샘플을 선으로 연결한다.
  int n=values==null?128:values.length;
  for(int i=0;i<n-1;i++){
    float a=active&&values!=null?values[i]:0,b=active&&values!=null?values[i+1]:0;
    line(x+i*w/(n-1),y+constrain(a*3,-1,1)*amplitude/2,x+(i+1)*w/(n-1),y+constrain(b*3,-1,1)*amplitude/2);
  }
  noStroke();
}

class MasterSoundGain implements AudioEffect{
  volatile float level=0.35f;
  public void process(float[] mono){float v=level;for(int i=0;i<mono.length;i++)mono[i]*=v;}
  public void process(float[] left,float[] right){process(left);process(right);}
}
class StudioSound implements Runnable{
  final String beepPath,shutterPath,defaultMusicPath;
  final MasterSoundGain master=new MasterSoundGain();
  final java.util.concurrent.ConcurrentLinkedQueue<String> cues=new java.util.concurrent.ConcurrentLinkedQueue<String>();
  volatile boolean running=true,ready=false,wantMusic=false,playing=false;
  volatile String failure,notice,newMusic;
  volatile float[] waveLeft=new float[128],waveRight=new float[128];
  Thread thread;
  Minim minim;
  AudioSample beep,shutter;
  AudioPlayer music;
  StudioSound(String beepFile,String shutterFile,String musicFile){beepPath=beepFile;shutterPath=shutterFile;defaultMusicPath=musicFile;}
  public void run(){
    try{
      minim=new Minim(MyFilterStudio.this);
      beep=minim.loadSample(beepPath,512);shutter=minim.loadSample(shutterPath,512);music=minim.loadFile(defaultMusicPath,1024);
      if(beep==null || shutter==null || music==null)throw new java.io.IOException("기본 사운드 또는 출력 장치를 열 수 없습니다.");
      beep.addEffect(master);shutter.addEffect(master);music.addEffect(master);ready=true;
      while(running){
        String path=newMusic;
        if(path!=null){newMusic=null;try{
          AudioPlayer loaded=minim.loadFile(path,1024);
          if(loaded==null)throw new java.io.IOException("음악을 읽을 수 없습니다.");
          loaded.addEffect(master);AudioPlayer previous=music;music=loaded;previous.close();notice="배경음악 변경: "+new File(path).getName();
        }catch(Exception ex){notice="음악 불러오기 실패: "+ex.getMessage();}}
        if(wantMusic && master.level>0){if(!music.isPlaying())music.loop();}
        else if(music.isPlaying())music.pause();
        String cue;while((cue=cues.poll())!=null){if(master.level>0){if(cue.equals("beep"))beep.trigger();else if(cue.equals("shutter"))shutter.trigger();}}
        playing=music.isPlaying() && wantMusic && master.level>0;
        float[] l=new float[128],r=new float[128];
        if(playing)for(int i=0;i<128;i++){int index=i*(music.bufferSize()-1)/127;l[i]=music.left.get(index);r[i]=music.right.get(index);}
        waveLeft=l;waveRight=r;Thread.sleep(20);
      }
    }catch(Throwable ex){failure=ex.toString();notice="사운드 초기화/재생 실패. 사진과 GIF 편집은 계속 가능합니다.";println("[사운드] "+ex);}
    finally{
      ready=false;playing=false;
      if(minim!=null)try{minim.stop();}catch(Throwable ex){println("[사운드 종료] "+ex);}
    }
  }
}
