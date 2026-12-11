// CH16: atan2로 마우스 각도를 구하고 270도 범위를 0~1 값으로 대응한다.
ArrayList<Knob> knobs=new ArrayList<Knob>();
Knob activeKnob;
String lastKnobId="";int lastKnobMs=-1000;
Edit lastKnobTarget,lastKnobBefore;int lastKnobUndoSize=0;
float lastKnobX,lastKnobY;
class Knob{
  String id,label;float x,y,r,value,lo,hi;boolean enabled;
  Knob(String i,String l,float v,float a,float b,float xx,float yy,float rr,boolean on){id=i;label=l;value=v;lo=a;hi=b;x=xx;y=yy;r=rr;enabled=on;}
  boolean hit(float mx,float my){return dist(mx,my,x,y)<=r+6;}
  void display(){
    float a=PI*.75f+constrain((value-lo)/(hi-lo),0,1)*PI*1.5f;
    noFill();stroke(66,77,95);strokeWeight(5);arc(x,y,r*2,r*2,PI*.75f,PI*2.25f);
    stroke(enabled?uiAccent():0xff566278);arc(x,y,r*2,r*2,PI*.75f,max(PI*.75f+.001f,a));
    noStroke();fill(27,35,49);ellipse(x,y,r*1.66f,r*1.66f);
    stroke(enabled?uiAccent():0xff6d7c95);strokeWeight(3);line(x+cos(a)*r*.66f,y+sin(a)*r*.66f,x+cos(a)*r*.84f,y+sin(a)*r*.84f);noStroke();
    fill(enabled?0xffedf0f6:0xff7e8ca3);textAlign(CENTER,CENTER);textSize(r>=28?13:11);text(round((value-lo)/(hi-lo)*100)+"%",x,y-1);
    textSize(11);text(label,x,y+r+17);textAlign(LEFT,BASELINE);
  }
}
void uiKnob(String id,String label,float value,float lo,float hi,float x,float y,float r,boolean enabled){Knob k=new Knob(id,label,value,lo,hi,x,y,r,enabled && studioActionAllowed(id));knobs.add(k);k.display();}
void setKnob(Knob k){
  if(dist(mx,my,k.x,k.y)<k.r*.25f)return;
  float a=atan2(my-k.y,mx-k.x);if(a<PI*.75f)a+=TWO_PI;
  float t=(a-PI*.75f)/(PI*1.5f);if(t>1)t=a>PI*2.5f?0:1;
  applyControlValue(k.id,lerp(k.lo,k.hi,constrain(t,0,1)));
}
boolean pressKnob(){
  for(Knob k:knobs)if(k.enabled && k.hit(mx,my)){
    if(k.id.equals(lastKnobId) && currentEdit()==lastKnobTarget && millis()-lastKnobMs<350 && dist(mx,my,lastKnobX,lastKnobY)<12){
      if(!k.id.equals("soundvolume"))while(currentUndo().size()>lastKnobUndoSize)currentUndo().remove(currentUndo().size()-1);
      applyControlValue(k.id,k.id.equals("soundvolume")?.35f:k.id.equals("exposureopacity")?.45f:1);
      if(!k.id.equals("soundvolume") && !lastKnobBefore.sameAs(currentEdit()))pushUndoSnapshot(lastKnobBefore);
      lastKnobId="";activeKnob=null;sliderBefore=null;return true;
    }
    lastKnobId=k.id;lastKnobMs=millis();lastKnobX=mx;lastKnobY=my;lastKnobTarget=currentEdit();lastKnobBefore=currentEdit().copy();lastKnobUndoSize=currentUndo().size();sliderBefore=currentEdit().copy();activeKnob=k;setKnob(k);return true;
  }
  return false;
}
void drawSoundPulse(float x,float y,float radius){
  float level=studioSound==null?0:studioSound.rmsLevel;
  boolean playing=studioSound!=null && studioSound.playing && soundEnabled && soundVolume>0;
  if(!playing)level=0;
  noFill();stroke(66,78,98);strokeWeight(1);ellipse(x,y,radius*2,radius*2);
  noStroke();fill(playing?uiAccent():0xff627189);float size=radius*(.65f+constrain(level,0,1)*1.2f);ellipse(x,y,size,size);
}
