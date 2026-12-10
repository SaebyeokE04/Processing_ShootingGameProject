// Java 기본 ImageIO의 시퀀스 쓰기로 여러 프레임을 하나의 GIF에 기록한다.
// https://docs.oracle.com/en/java/javase/22/docs/api/java.desktop/javax/imageio/metadata/doc-files/gif_metadata.html
int writeAnimatedGif(File file,ArrayList<RecordedFrame> frames,int fps) throws Exception{
  if(frames.isEmpty() || fps<=0)throw new java.io.IOException("GIF 프레임/속도가 올바르지 않습니다.");
  java.util.Iterator<javax.imageio.ImageWriter> writers=ImageIO.getImageWritersByFormatName("gif");
  if(!writers.hasNext())throw new java.io.IOException("GIF 인코더가 없습니다.");
  javax.imageio.ImageWriter writer=writers.next();
  // GIF의 지연 시간은 1/100초 단위. 매우 짧은 지연 대신 8배속에서는 프레임을 간격 샘플링한다.
  GifTiming timing=new GifTiming(frames.size(),fps);
  int stride=timing.stride,count=timing.count;
  java.awt.image.IndexColorModel palette=gifPalette();
  try(javax.imageio.stream.ImageOutputStream output=new javax.imageio.stream.FileImageOutputStream(file)){
    writer.setOutput(output);writer.prepareWriteSequence(null);
    javax.imageio.ImageWriteParam param=writer.getDefaultWriteParam();
    for(int i=0;i<count;i++){
      BufferedImage source=ImageIO.read(new java.io.ByteArrayInputStream(frames.get(i*stride).jpeg));
      if(source==null)throw new java.io.IOException("GIF에 넣을 프레임을 읽을 수 없습니다.");
      BufferedImage indexed=gifIndexedImage(source,palette);
      javax.imageio.metadata.IIOMetadata metadata=writer.getDefaultImageMetadata(javax.imageio.ImageTypeSpecifier.createFromRenderedImage(indexed),param);
      String format="javax_imageio_gif_image_1.0";
      javax.imageio.metadata.IIOMetadataNode root=(javax.imageio.metadata.IIOMetadataNode)metadata.getAsTree(format);
      setGifColorTable(root,palette);
      javax.imageio.metadata.IIOMetadataNode control=gifMetadataNode(root,"GraphicControlExtension");
      // 누적 시간을 반올림하여 프레임마다 생기는 오차가 전체 재생 시간에 쌓이지 않게 한다.
      int delay=timing.delayCs(i);
      control.setAttribute("disposalMethod","none");control.setAttribute("userInputFlag","FALSE");
      control.setAttribute("transparentColorFlag","FALSE");control.setAttribute("transparentColorIndex","0");
      control.setAttribute("delayTime",str(delay));
      if(i==0){
        javax.imageio.metadata.IIOMetadataNode extensions=gifMetadataNode(root,"ApplicationExtensions");
        javax.imageio.metadata.IIOMetadataNode loop=new javax.imageio.metadata.IIOMetadataNode("ApplicationExtension");
        loop.setAttribute("applicationID","NETSCAPE");loop.setAttribute("authenticationCode","2.0");
        loop.setUserObject(new byte[]{1,0,0});extensions.appendChild(loop); // 반복 횟수 0 = 무한 반복
      }
      metadata.setFromTree(format,root);
      writer.writeToSequence(new javax.imageio.IIOImage(indexed,null,metadata),param);
    }
    writer.endWriteSequence();return count;
  }finally{writer.dispose();}
}
void setGifColorTable(javax.imageio.metadata.IIOMetadataNode root,java.awt.image.IndexColorModel palette){
  // 기본 메타데이터의 색상표가 프레임의 인덱스 색상표와 다르면 저장 색상이 바뀐다.
  // 각 인덱스에 실제 사용하는 RGB를 명시하여 미리보기와 파일을 일치시킨다.
  javax.imageio.metadata.IIOMetadataNode table=gifMetadataNode(root,"LocalColorTable");
  table.setAttribute("sizeOfLocalColorTable","256");table.setAttribute("sortFlag","FALSE");
  while(table.hasChildNodes())table.removeChild(table.getFirstChild());
  for(int i=0;i<256;i++){
    javax.imageio.metadata.IIOMetadataNode colorEntry=new javax.imageio.metadata.IIOMetadataNode("ColorTableEntry");
    colorEntry.setAttribute("index",str(i));colorEntry.setAttribute("red",str(palette.getRed(i)));
    colorEntry.setAttribute("green",str(palette.getGreen(i)));colorEntry.setAttribute("blue",str(palette.getBlue(i)));
    table.appendChild(colorEntry);
  }
}
// 저장과 앱 미리보기가 같은 프레임 선택/시간 계산을 사용한다.
class GifTiming{
  final int stride,count,totalCs;
  GifTiming(int frames,int fps){
    if(frames<=0 || fps<=0)throw new IllegalArgumentException("GIF 프레임/속도가 올바르지 않습니다.");
    stride=max(1,(int)Math.ceil(fps/50.0));count=(frames+stride-1)/stride;
    totalCs=max(count*2,round(frames*100.0f/fps));
  }
  int endCs(int i){return round((i+1)*totalCs/(float)count);}
  int delayCs(int i){return endCs(i)-(i==0?0:endCs(i-1));}
  int frameAt(long elapsedMs){
    long position=Math.floorMod(elapsedMs,totalCs*10L);
    for(int i=0;i<count;i++)if(position<endCs(i)*10L)return i;
    return count-1;
  }
}
javax.imageio.metadata.IIOMetadataNode gifMetadataNode(javax.imageio.metadata.IIOMetadataNode root,String name){
  org.w3c.dom.NodeList found=root.getElementsByTagName(name);
  if(found.getLength()>0)return (javax.imageio.metadata.IIOMetadataNode)found.item(0);
  javax.imageio.metadata.IIOMetadataNode node=new javax.imageio.metadata.IIOMetadataNode(name);root.appendChild(node);return node;
}
java.awt.image.IndexColorModel gifPalette(){
  byte[] r=new byte[256],g=new byte[256],b=new byte[256];
  for(int i=0;i<256;i++){r[i]=(byte)round(((i>>5)&7)*255.0f/7);g[i]=(byte)round(((i>>2)&7)*255.0f/7);b[i]=(byte)((i&3)*85);}
  return new java.awt.image.IndexColorModel(8,256,r,g,b);
}
BufferedImage gifIndexedImage(BufferedImage src,java.awt.image.IndexColorModel palette){
  BufferedImage out=new BufferedImage(src.getWidth(),src.getHeight(),BufferedImage.TYPE_BYTE_INDEXED,palette);
  byte[] data=((java.awt.image.DataBufferByte)out.getRaster().getDataBuffer()).getData();
  int[] rgb=src.getRGB(0,0,src.getWidth(),src.getHeight(),null,0,src.getWidth());
  int[] bayer={0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5};
  // 모든 프레임에 같은 256색 팔레트와 고정된 디더 패턴을 사용해 색상 흔들림을 줄인다.
  for(int y=0;y<src.getHeight();y++)for(int x=0;x<src.getWidth();x++){
    int index=y*src.getWidth()+x,c=rgb[index];float d=(bayer[(y%4)*4+x%4]+0.5f)/16-0.5f;
    int r=constrain(round(((c>>16)&255)*7.0f/255+d),0,7);
    int g=constrain(round(((c>>8)&255)*7.0f/255+d),0,7);
    int b=constrain(round((c&255)*3.0f/255+d),0,3);
    data[index]=(byte)((r<<5)|(g<<2)|b);
  }
  return out;
}
