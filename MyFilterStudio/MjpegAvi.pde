// AVI는 RIFF 안에 헤더(hdrl), JPEG 프레임(movi), 위치표(idx1)를 담는다.
// Microsoft AVI RIFF 규격: https://learn.microsoft.com/en-us/windows/win32/directshow/avi-riff-file-reference
// Java의 기본 JPEG 인코더를 사용하므로 FFmpeg나 추가 Processing 라이브러리가 필요 없다.
void writeMjpegAvi(File file,ArrayList<RecordedFrame> frames,int fps) throws Exception{
  if(frames.isEmpty() || fps<=0)throw new java.io.IOException("동영상 프레임/FPS가 올바르지 않습니다.");
  int maxSize=0;for(RecordedFrame frame:frames)maxSize=max(maxSize,frame.jpeg.length);
  try(java.io.RandomAccessFile out=new java.io.RandomAccessFile(file,"rw")){
    out.setLength(0);
    aviFour(out,"RIFF");aviInt(out,0);aviFour(out,"AVI ");
    long hdrl=aviList(out,"hdrl");
    aviFour(out,"avih");aviInt(out,56);
    aviInt(out,round(1000000.0f/fps));aviInt(out,maxSize*fps);aviInt(out,0);aviInt(out,0x10);
    aviInt(out,frames.size());aviInt(out,0);aviInt(out,1);aviInt(out,maxSize);
    aviInt(out,VIDEO_WIDTH);aviInt(out,VIDEO_HEIGHT);for(int i=0;i<4;i++)aviInt(out,0);
    long strl=aviList(out,"strl");
    aviFour(out,"strh");aviInt(out,56);aviFour(out,"vids");aviFour(out,"MJPG");
    aviInt(out,0);aviShort(out,0);aviShort(out,0);aviInt(out,0);
    aviInt(out,1);aviInt(out,fps);aviInt(out,0);aviInt(out,frames.size());
    aviInt(out,maxSize);aviInt(out,-1);aviInt(out,0);
    aviShort(out,0);aviShort(out,0);aviShort(out,VIDEO_WIDTH);aviShort(out,VIDEO_HEIGHT);
    aviFour(out,"strf");aviInt(out,40);aviInt(out,40);aviInt(out,VIDEO_WIDTH);aviInt(out,VIDEO_HEIGHT);
    aviShort(out,1);aviShort(out,24);aviFour(out,"MJPG");aviInt(out,VIDEO_WIDTH*VIDEO_HEIGHT*3);
    aviInt(out,0);aviInt(out,0);aviInt(out,0);aviInt(out,0);
    aviEndList(out,strl);aviEndList(out,hdrl);
    long movi=aviList(out,"movi"),moviBase=movi+4;
    int[] offsets=new int[frames.size()];
    for(int i=0;i<frames.size();i++){
      byte[] jpeg=frames.get(i).jpeg;offsets[i]=(int)(out.getFilePointer()-moviBase);
      aviFour(out,"00dc");aviInt(out,jpeg.length);out.write(jpeg);
      if((jpeg.length&1)==1)out.write(0); // RIFF 청크의 끝은 짝수 바이트 경계에 맞춘다.
    }
    aviEndList(out,movi);
    aviFour(out,"idx1");aviInt(out,frames.size()*16);
    for(int i=0;i<frames.size();i++){aviFour(out,"00dc");aviInt(out,0x10);aviInt(out,offsets[i]);aviInt(out,frames.get(i).jpeg.length);}
    long end=out.getFilePointer();out.seek(4);aviInt(out,(int)(end-8));
  }
}
void aviFour(java.io.RandomAccessFile out,String s)throws Exception{out.write(s.getBytes(java.nio.charset.StandardCharsets.US_ASCII));}
void aviInt(java.io.RandomAccessFile out,int v)throws Exception{out.write(v&255);out.write((v>>>8)&255);out.write((v>>>16)&255);out.write((v>>>24)&255);}
void aviShort(java.io.RandomAccessFile out,int v)throws Exception{out.write(v&255);out.write((v>>>8)&255);}
long aviList(java.io.RandomAccessFile out,String type)throws Exception{aviFour(out,"LIST");long position=out.getFilePointer();aviInt(out,0);aviFour(out,type);return position;}
void aviEndList(java.io.RandomAccessFile out,long position)throws Exception{long end=out.getFilePointer();out.seek(position);aviInt(out,(int)(end-position-4));out.seek(end);}
