class Edit {
  GeneratedRecipe generatedRecipe;
  int filter=0, turns=0, seed=137;
  float brightness=0, contrast=1, saturation=1, strength=1, pixel=1.5f;
  boolean flip=false, dateStamp=false;
  int sticker=0,exposureMode=1;
  float stickerScale=1,exposureOpacity=.45f;
  boolean exposureCover=true;
  PImage exposureImage;
  String exposureName="";
  FaceBox[] faces;
  float cx=0,cy=0,cw=1,ch=1;
  void clearCrop(){cx=cy=0;cw=ch=1;}
  Edit copy(){
    Edit e=new Edit();e.generatedRecipe=generatedRecipe;e.filter=filter;e.turns=turns;e.seed=seed;e.brightness=brightness;e.contrast=contrast;e.saturation=saturation;e.strength=strength;e.pixel=pixel;e.flip=flip;e.dateStamp=dateStamp;e.cx=cx;e.cy=cy;e.cw=cw;e.ch=ch;e.sticker=sticker;e.stickerScale=stickerScale;e.faces=faces;e.exposureImage=exposureImage;e.exposureName=exposureName;e.exposureMode=exposureMode;e.exposureOpacity=exposureOpacity;e.exposureCover=exposureCover;return e;
  }
  boolean sameAs(Edit o){
    if(o==null)return false;
    return sameGeneratedRecipe(generatedRecipe,o.generatedRecipe) && sticker==o.sticker && abs(stickerScale-o.stickerScale)<.001f && exposureImage==o.exposureImage && exposureMode==o.exposureMode && exposureCover==o.exposureCover && abs(exposureOpacity-o.exposureOpacity)<.001f && filter==o.filter && turns==o.turns && flip==o.flip && dateStamp==o.dateStamp
      && abs(brightness-o.brightness)<0.01f && abs(contrast-o.contrast)<0.001f
      && abs(saturation-o.saturation)<0.001f && abs(strength-o.strength)<0.001f
      && abs(pixel-o.pixel)<0.001f
      && abs(cx-o.cx)<0.0001f && abs(cy-o.cy)<0.0001f
      && abs(cw-o.cw)<0.0001f && abs(ch-o.ch)<0.0001f;
  }
  boolean isUnmodified(){
    return sticker==0 && exposureImage==null && filter==0 && turns==0 && !flip && !dateStamp
      && abs(brightness)<0.01f && abs(contrast-1)<0.001f
      && abs(saturation-1)<0.001f
      && abs(cx)<0.0001f && abs(cy)<0.0001f
      && abs(cw-1)<0.0001f && abs(ch-1)<0.0001f;
  }
}
class Photo {
  PImage original,thumb,renderedThumb;
  String name;
  boolean captured=false;
  int captureOrder=0;
  VideoClip captureClip;
  CaptureSession captureSession;
  Edit edit=new Edit();
  Edit thumbEdit=null;
  ArrayList<Edit> undoStack=new ArrayList<Edit>();
  ArrayList<Edit> redoStack=new ArrayList<Edit>();
  Photo(PImage source,String title){
    original=source; name=title; thumb=source.get();
    if(max(thumb.width,thumb.height)>600){float s=600.0f/max(thumb.width,thumb.height);thumb.resize(max(1,round(thumb.width*s)),max(1,round(thumb.height*s)));}
    edit.seed=photos.size()*7919+137;
  }
  PImage liveThumb(){
    if(renderedThumb==null || thumbEdit==null || !edit.sameAs(thumbEdit)){
      renderedThumb=renderImage(original,edit,180,false);
      thumbEdit=edit.copy();
    }
    return renderedThumb;
  }
}
class Button {
  String id,label;float x,y,w,h;boolean enabled,selected;
  Button(String i,String l,float a,float b,float c,float d,boolean s,boolean e){id=i;label=l;x=a;y=b;w=c;h=d;selected=s;enabled=e;}
  boolean hit(float a,float b){return a>=x&&a<x+w&&b>=y&&b<y+h;}
  void display(){
    boolean primary=selected || id.equals("ui_save") || id.equals("ui_shutter");
    int face=!enabled?color(34,41,56):primary?uiAccent():hit(mx,my)?color(66,77,96):color(48,58,76);
    noStroke();fill(face);
    boolean shutter=label.length()==0 && w==100 && h==100;
    if(shutter){ellipse(x+w/2,y+h/2,w,h);noFill();stroke(enabled?color(255,235,220):color(71,80,97));strokeWeight(3);ellipse(x+w/2,y+h/2,w-5,h-5);noStroke();}
    else rect(x,y,w,h,8);
    fill(!enabled?color(105,119,141):primary?uiInk():color(235,237,243));textSize(h>=38?14:12);textAlign(CENTER,CENTER);text(label,x+w/2,y+h/2-1);textAlign(LEFT,BASELINE);
  }
}
void button(String id,String label,float x,float y,float w,float h,boolean selected,boolean enabled){Button b=new Button(id,label,x,y,w,h,selected,enabled && studioActionAllowed(id));buttons.add(b);b.display();}
class Slider {
  String id,label;float x=918,w=252,y,value,lo,hi;boolean enabled;
  Slider(String i,String l,float yy,float v,float loV,float hiV,boolean e){id=i;label=l;y=yy;value=v;lo=loV;hi=hiV;enabled=e;}
  boolean hit(float x,float yy){return x>=this.x&&x<=this.x+w&&yy>=y+14&&yy<=y+42;}
  boolean hitDouble(float x,float yy){if(id.equals("soundseek"))return hit(x,yy);return x>=this.x-4&&x<=this.x+w+4&&yy>=y-6&&yy<=y+42;}
}
void slider(String id,String label,float value,float lo,float hi,float y,boolean enabled){uiSlider(id,label,value,lo,hi,918,y,252,enabled);}
void uiSlider(String id,String label,float value,float lo,float hi,float x,float y,float w,boolean enabled){
  Slider s=new Slider(id,label,y,value,lo,hi,enabled && studioActionAllowed(id));s.x=x;s.w=w;sliders.add(s);
  fill(s.enabled?color(192,203,220):color(105,119,141));textSize(12);text(label,x,y+8);textAlign(RIGHT);
  text(id.equals("brightness")?str(round(value)):id.equals("soundvolume")?round(value*100)+"%":nf(value,1,2),x+w,y+8);textAlign(LEFT);
  fill(64,75,94);rect(x,y+26,w,4,2);
  float at=map(constrain(value,lo,hi),lo,hi,x,x+w);
  fill(s.enabled?uiAccent():color(89,103,125));rect(x,y+26,max(0,at-x),4,2);ellipse(at,y+28,14,14);
}
void setSlider(Slider s){
  float v=map(constrain(mx,s.x,s.x+s.w),s.x,s.x+s.w,s.lo,s.hi);applyControlValue(s.id,v);
}
void applyControlValue(String id,float v){
  if(id.equals("soundvolume")){soundVolume=constrain(v,0,1);return;}
  if(id.equals("soundseek")){requestMusicSeek(v);return;}
  Edit e=currentEdit();
  if(id.equals("brightness"))e.brightness=v;
  if(id.equals("contrast"))e.contrast=v;
  if(id.equals("saturation"))e.saturation=v;
  if(id.equals("strength"))e.strength=v;
  if(id.equals("pixel"))e.pixel=v;
  if(id.equals("stickerscale"))e.stickerScale=v;
  if(id.equals("exposureopacity"))e.exposureOpacity=v;
  changed();
}

float sliderDefaultValue(String id){
  if(id.equals("soundvolume"))return .35f;
  if(id.equals("brightness"))return 0;
  if(id.equals("pixel"))return 1.5f;
  return 1.0f;
}
void applySliderDefault(Edit e,String id){
  float d=sliderDefaultValue(id);
  if(id.equals("brightness"))e.brightness=d;
  else if(id.equals("contrast"))e.contrast=d;
  else if(id.equals("saturation"))e.saturation=d;
  else if(id.equals("strength"))e.strength=d;
  else if(id.equals("pixel"))e.pixel=d;
  else if(id.equals("stickerscale"))e.stickerScale=d;
}
