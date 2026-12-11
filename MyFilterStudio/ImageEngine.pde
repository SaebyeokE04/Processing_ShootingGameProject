// 출력 좌표를 원본 좌표로 역변환한다. 원본 pixels[]는 절대로 수정하지 않는다.
// 자르기는 회전/반전 이후의 화면에 대한 0~1 정규화 좌표로 저장한다.
PImage renderImage(PImage src, Edit e, int limit, boolean uncropped) {
  src.loadPixels();
  if(e.exposureImage!=null)e.exposureImage.loadPixels();
  int ow=e.turns%2==0?src.width:src.height, oh=e.turns%2==0?src.height:src.width;
  float cx=uncropped?0:e.cx, cy=uncropped?0:e.cy, cw=uncropped?1:e.cw, ch=uncropped?1:e.ch;
  int fullW=max(1,round(ow*cw)), fullH=max(1,round(oh*ch));
  float scale=limit<=0?1:min(1,limit/(float)max(fullW,fullH));
  int w=max(1,round(fullW*scale)),h=max(1,round(fullH*scale));
  PImage out=createImage(w,h,ARGB);out.loadPixels();
  for(int y=0;y<h;y++)for(int x=0;x<w;x++){
    float u=cx+(x+0.5f)/w*cw, v=cy+(y+0.5f)/h*ch;
    int base=sample(src,e,u,v);
    float br=(base>>16)&255,bg=(base>>8)&255,bb=base&255;
    float r=br,g=bg,b=bb;
    if(e.filter==1){r=g=b=luma(base);}
    if(e.filter==2){r=br*0.393f+bg*0.769f+bb*0.189f;g=br*0.349f+bg*0.686f+bb*0.168f;b=br*0.272f+bg*0.534f+bb*0.131f;}
    if(e.filter==3){
      // 위치 해시: 프레임마다 random()을 쓰지 않아 저장과 미리보기의 입자 패턴이 같다.
      int nx=(int)(u*ow+0.001f), ny=(int)(v*oh+0.001f);
      int hash=nx*374761393+ny*668265263+e.seed; hash=(hash^(hash>>>13))*1274126177;hash^=hash>>>16;
      float grain=((hash&65535)/65535.0f-0.5f)*22;
      float dx=(u-0.5f)*2,dy=(v-0.5f)*2;
      float vignette=1-0.30f*constrain((dx*dx+dy*dy)/2,0,1);
      r=(br*1.08f+9+grain)*vignette;g=(bg*1.01f+3+grain)*vignette;b=(bb*0.9f+grain)*vignette;
    }
    if(e.filter==4){
      // 블록 중심을 샘플링하고 채널을 6단계로 양자화한다. 픽셀 크기는 원본 폭에 대한 비율.
      float step=e.pixel/100, stepY=step*ow/oh;
      int c=sample(src,e,(floor(u/step)+0.5f)*step,(floor(v/stepY)+0.5f)*stepY);
      r=quant((c>>16)&255,6);g=quant((c>>8)&255,6);b=quant(c&255,6);
    }
    if(e.filter==5){
      // Sobel 3×3 기울기로 밝기가 급변하는 경계를 찾는다.
      float du=1.0f/600, dv=du*ow/oh;
      float a=luma(sample(src,e,u-du,v-dv)),c=luma(sample(src,e,u+du,v-dv));
      float d=luma(sample(src,e,u-du,v)),f=luma(sample(src,e,u+du,v));
      float gg=luma(sample(src,e,u-du,v+dv)),hh=luma(sample(src,e,u,v+dv)),ii=luma(sample(src,e,u+du,v+dv));
      float top=luma(sample(src,e,u,v-dv));
      float gx=-a+c-2*d+2*f-gg+ii,gy=-a-2*top-c+gg+2*hh+ii;
      float edge=1-constrain((sqrt(gx*gx+gy*gy)-40)/160,0,0.92f);
      r=quant(br,5)*edge;g=quant(bg,5)*edge;b=quant(bb,5)*edge;
    }
    if(e.filter==6){
      // 색수차 (RGB Shift): R은 왼쪽, B는 오른쪽으로 어긋나게 샘플링한다.
      float shift=0.004f+0.014f*e.strength;
      int cr=sample(src,e,constrain(u-shift,0,1),v);
      int cb=sample(src,e,constrain(u+shift,0,1),v);
      r=(cr>>16)&255; g=bg; b=cb&255;
    }
    if(e.filter==7){
      // 하프톤 (45° 회전 망점): 블록 중심 어두운 정도(1-Y)에 비례해 원형 잉크 반지름을 계산한다.
      float step=e.pixel/100.0f;
      float cell=max(2.0f,ow*step);
      float px=u*ow, py=v*oh;
      float k=0.70710678f;
      float rx=(px+py)*k, ry=(-px+py)*k;
      float cxCell=(floor(rx/cell)+0.5f)*cell, cyCell=(floor(ry/cell)+0.5f)*cell;
      float u0=constrain(((cxCell-cyCell)*k)/ow,0,1);
      float v0=constrain(((cxCell+cyCell)*k)/oh,0,1);
      int c0=sample(src,e,u0,v0);
      float cr0=(c0>>16)&255, cg0=(c0>>8)&255, cb0=c0&255;
      float lum=luma(c0)/255.0f;
      float t=constrain((0.97f-lum)/0.97f,0,1);
      float ink=0;
      if(t>0){
        float dx=(rx-cxCell)/cell, dy=(ry-cyCell)/cell;
        float dist=sqrt(dx*dx+dy*dy);
        float aa=constrain(1.1f/max(1.5f,w*step),0.02f,0.35f);
        float radius=sqrt(t)*(0.72f+aa*0.5f);
        ink=constrain((radius-dist)/aa+0.5f,0,1)*min(1.0f,t*8.0f);
      }
      float ir=22+cr0*0.24f, ig=25+cg0*0.22f, ib=36+cb0*0.26f;
      r=lerp(247,ir,ink); g=lerp(243,ig,ink); b=lerp(234,ib,ink);
    }
    if(e.filter==8){
      // 듀오톤: 밝기 S-커브를 인디고(암부) → 코랄(중간톤) → 웜골드(명부)로 매핑한다.
      float t=constrain(luma(base)/255.0f,0,1);
      t=t*t*(3-2*t);
      if(t<0.5f){
        float k=t*2.0f;
        r=lerp(24,214,k); g=lerp(20,76,k); b=lerp(78,136,k);
      } else {
        float k=(t-0.5f)*2.0f;
        r=lerp(214,255,k); g=lerp(76,232,k); b=lerp(136,178,k);
      }
    }
    if(e.filter==9){
      // 쿨톤: 적색을 줄이고 청색과 녹색을 더해 차가운 조명처럼 만든다.
      r=br*.91f;g=bg*1.02f+3;b=bb*1.10f+12;
    }
    if(e.filter==10){r=br*1.10f+12;g=bg*1.03f+4;b=bb*.89f;}
    if(e.filter==11){
      // 파스텔: 채도를 낮춘 뒤 흰색을 섞어 밝고 부드러운 색상으로 만든다.
      float gray=luma(base);r=lerp(lerp(gray,br,.68f),255,.18f);
      g=lerp(lerp(gray,bg,.68f),249,.18f);b=lerp(lerp(gray,bb,.68f),252,.18f);
    }
    if(e.filter==12){
      // 빈티지: 검정의 바닥을 올리고 채도를 줄여 바랜 인화지 느낌을 낸다.
      float gray=luma(base);r=lerp(gray,br,.78f)*.86f+29;
      g=lerp(gray,bg,.78f)*.84f+23;b=lerp(gray,bb,.78f)*.77f+24;
    }
    if(e.filter==13){
      // 틸앤오렌지: 어두운 픽셀에는 청록, 밝은 픽셀에는 주황색을 섞는다.
      float t=luma(base)/255.0f;t=t*t*(3-2*t);
      r=lerp(br,lerp(12,255,t),.38f);g=lerp(bg,lerp(103,174,t),.38f);b=lerp(bb,lerp(119,91,t),.38f);
    }
    if(e.filter==14){
      // 하이콘트라스트: smoothstep S-커브로 중간 밝기의 대비를 높인다.
      float rr=br/255.0f,gg=bg/255.0f,bl=bb/255.0f;
      r=rr*rr*(3-2*rr)*255;g=gg*gg*(3-2*gg)*255;b=bl*bl*(3-2*bl)*255;
    }
    if(e.filter==15){r=255-br;g=255-bg;b=255-bb;}
    if(e.filter==16){r=quant(br,4);g=quant(bg,4);b=quant(bb,4);}
    if(e.filter==17){
      // 엠보스: 좌상단과 우하단의 밝기 차이에 회색 128을 더해 양각을 표현한다.
      // 간격은 정규화 좌표이므로 미리보기와 고해상도 출력에서 같은 크기의 효과가 난다.
      float du=1.0f/600,dv=du*ow/oh;
      float relief=128+(luma(sample(src,e,u+du,v+dv))-luma(sample(src,e,u-du,v-dv)))*1.6f;
      r=g=b=relief;
    }
    if(e.filter==GENERATED_FILTER && e.generatedRecipe!=null && e.strength>0){
      GeneratedRecipe p=e.generatedRecipe;
      // 3×3 RGB 행렬은 다른 채널의 색을 섞어 기존 번호 필터에 없는 새로운 색감을 만든다.
      r=p.tone(p.matrix[0]*br+p.matrix[1]*bg+p.matrix[2]*bb+p.offset[0]*255);
      g=p.tone(p.matrix[3]*br+p.matrix[4]*bg+p.matrix[5]*bb+p.offset[1]*255);
      b=p.tone(p.matrix[6]*br+p.matrix[7]*bg+p.matrix[8]*bb+p.offset[2]*255);
      r=(r-127.5f)*p.contrast+127.5f;g=(g-127.5f)*p.contrast+127.5f;b=(b-127.5f)*p.contrast+127.5f;
      float gray=.2126f*r+.7152f*g+.0722f*b,t=constrain(gray/255,0,1);
      r=lerp(gray,r,p.saturation);g=lerp(gray,g,p.saturation);b=lerp(gray,b,p.saturation);
      r=lerp(r,lerp((p.shadows>>16)&255,(p.highlights>>16)&255,t),p.tint);
      g=lerp(g,lerp((p.shadows>>8)&255,(p.highlights>>8)&255,t),p.tint);
      b=lerp(b,lerp(p.shadows&255,p.highlights&255,t),p.tint);
      int hash=(int)(u*ow+.001f)*374761393+(int)(v*oh+.001f)*668265263+e.seed;hash=(hash^(hash>>>13))*1274126177;hash^=hash>>>16;
      float grain=((hash&65535)/65535.0f-.5f)*p.grain;
      float dx=(u-.5f)*2,dy=(v-.5f)*2,shade=1-p.vignette*constrain((dx*dx+dy*dy)/2,0,1);
      r=(r+grain)*shade;g=(g+grain)*shade;b=(b+grain)*shade;
    }
    // 강도는 원본과 필터 결과의 선형 보간. 그 다음 밝기/대비/채도를 적용한다.
    r=lerp(br,constrain(r,0,255),e.strength);g=lerp(bg,constrain(g,0,255),e.strength);b=lerp(bb,constrain(b,0,255),e.strength);
    float gray=0.2126f*r+0.7152f*g+0.0722f*b;
    r=(lerp(gray,r,e.saturation)-127.5f)*e.contrast+127.5f+e.brightness;
    g=(lerp(gray,g,e.saturation)-127.5f)*e.contrast+127.5f+e.brightness;
    b=(lerp(gray,b,e.saturation)-127.5f)*e.contrast+127.5f+e.brightness;
    out.pixels[y*w+x]=(base&0xff000000)|(round(constrain(r,0,255))<<16)|(round(constrain(g,0,255))<<8)|round(constrain(b,0,255));
  }
  drawFaceStickers(out,src,e,uncropped);
  if(e.dateStamp && !uncropped) stampRetroFilmDate(out);
  out.updatePixels();return out;
}

final int[] SEG7_MASKS = {119, 36, 93, 109, 46, 107, 123, 37, 127, 111};

float segDist(float px, float py, float x1, float y1, float x2, float y2) {
  float vx = x2 - x1, vy = y2 - y1;
  float len2 = vx * vx + vy * vy;
  float t = len2 < 1e-5f ? 0 : constrain(((px - x1) * vx + (py - y1) * vy) / len2, 0, 1);
  float dx = px - (x1 + t * vx), dy = py - (y1 + t * vy);
  return sqrt(dx * dx + dy * dy);
}

void stampRetroFilmDate(PImage img) {
  int w = img.width, h = img.height;
  if (w < 16 || h < 16) return;
  String ds = "'" + nf(year() % 100, 2) + " " + nf(month(), 2) + " " + nf(day(), 2);
  float dh = max(7.0f, min(w, h) * 0.036f);
  float dw = dh * 0.56f;
  float th = max(1.2f, dh * 0.135f);
  float chGap = dw * 0.34f;
  float totalW = 0;
  for (int i = 0; i < ds.length(); i++) {
    char c = ds.charAt(i);
    totalW += (c == ' ' ? dw * 0.52f : c == '\'' ? dw * 0.32f : dw);
    if (i < ds.length() - 1) totalW += chGap;
  }
  float padX = max(4.0f, w * 0.045f), padY = max(4.0f, h * 0.045f);
  float curX = max(2.0f, w - padX - totalW);
  float topY = max(2.0f, h - padY - dh);
  float glowR = th * 1.9f;
  float[] sx1 = new float[7], sy1 = new float[7], sx2 = new float[7], sy2 = new float[7];
  for (int i = 0; i < ds.length(); i++) {
    char c = ds.charAt(i);
    float cw = (c == ' ' ? dw * 0.52f : c == '\'' ? dw * 0.32f : dw);
    if (c != ' ') {
      int segCount = 0;
      float ins = th * 0.55f, jGap = th * 0.28f;
      if (c == '\'') {
        sx1[0] = curX + cw * 0.55f; sy1[0] = topY + ins;
        sx2[0] = curX + cw * 0.42f; sy2[0] = topY + dh * 0.34f;
        segCount = 1;
      } else if (c >= '0' && c <= '9') {
        int mask = SEG7_MASKS[c - '0'];
        float xL = curX + ins, xR = curX + cw - ins;
        float yT = topY + ins, yM = topY + dh * 0.5f, yB = topY + dh - ins;
        float[][] coords = {
          {xL + jGap, yT, xR - jGap, yT},
          {xL, yT + jGap, xL, yM - jGap},
          {xR, yT + jGap, xR, yM - jGap},
          {xL + jGap, yM, xR - jGap, yM},
          {xL, yM + jGap, xL, yB - jGap},
          {xR, yM + jGap, xR, yB - jGap},
          {xL + jGap, yB, xR - jGap, yB}
        };
        for (int b = 0; b < 7; b++) {
          if ((mask & (1 << b)) != 0) {
            sx1[segCount] = coords[b][0]; sy1[segCount] = coords[b][1];
            sx2[segCount] = coords[b][2]; sy2[segCount] = coords[b][3];
            segCount++;
          }
        }
      }
      if (segCount > 0) {
        int bx0 = max(0, floor(curX - glowR - dh * 0.14f));
        int bx1 = min(w - 1, ceil(curX + cw + glowR + dh * 0.14f));
        int by0 = max(0, floor(topY - glowR));
        int by1 = min(h - 1, ceil(topY + dh + glowR));
        for (int py = by0; py <= by1; py++) {
          float skew = -0.10f * ((py + 0.5f) - (topY + dh * 0.5f));
          for (int px = bx0; px <= bx1; px++) {
            float ux = (px + 0.5f) - skew, uy = py + 0.5f;
            float md = 1e9f;
            for (int s = 0; s < segCount; s++) {
              float d = segDist(ux, uy, sx1[s], sy1[s], sx2[s], sy2[s]);
              if (d < md) md = d;
            }
            if (md < glowR) {
              int idx = py * w + px;
              int orig = img.pixels[idx];
              float pr = (orig >> 16) & 255, pg = (orig >> 8) & 255, pb = orig & 255;
              float glow = constrain(1.0f - md / glowR, 0, 1);
              glow = glow * glow * 0.46f;
              pr = lerp(pr, 238, glow); pg = lerp(pg, 66, glow); pb = lerp(pb, 16, glow);
              float core = constrain((th * 0.52f - md) / max(0.65f, th * 0.28f) + 0.5f, 0, 1);
              if (core > 0) {
                pr = lerp(pr, 255, core); pg = lerp(pg, 172, core); pb = lerp(pb, 46, core);
              }
              img.pixels[idx] = (orig & 0xff000000) | (round(pr) << 16) | (round(pg) << 8) | round(pb);
            }
          }
        }
      }
    }
    curX += cw + chGap;
  }
}
float quant(float v,int n){return round(v/255*(n-1))*255.0f/(n-1);}
float luma(int c){return 0.2126f*((c>>16)&255)+0.7152f*((c>>8)&255)+0.0722f*(c&255);}
int sample(PImage src,Edit e,float u,float v){
  if(e.flip)u=1-u;
  float a=u,b=v;
  if(e.turns==1){a=v;b=1-u;}
  else if(e.turns==2){a=1-u;b=1-v;}
  else if(e.turns==3){a=1-v;b=u;}
  int x=constrain((int)(a*src.width+0.001f),0,src.width-1),y=constrain((int)(b*src.height+0.001f),0,src.height-1);
  int base=src.pixels[y*src.width+x];
  return e.exposureImage==null || e.exposureOpacity<=0?base:mixExposure(base,exposureSample(src,e,e.flip?1-u:u,v),e.exposureOpacity,e.exposureMode);
}

String formatCollageDate(int mode) {
  if (mode == 1) return "'" + nf(year() % 100, 2) + " " + nf(month(), 2) + " " + nf(day(), 2);
  if (mode == 2) return nf(year(), 4) + "-" + nf(month(), 2) + "-" + nf(day(), 2);
  if (mode == 3) return "";
  return nf(year(), 4) + "." + nf(month(), 2) + "." + nf(day(), 2);
}

PImage makeCollage(boolean highResolution){
  int bg = collageFilm ? filmPaper[bgIndex] : paper[bgIndex];
  int outW, outH, gap, cellW, cellH, railW = 0, topPad, footer = 0;
  if (collageStrip) {
    outW = highResolution ? 900 : 360;
    railW = collageFilm ? round(outW * 0.108f) : 0;
    gap = round((collageFilm ? max(14, margin) : margin) * outW / 900.0f);
    cellW = max(1, collageFilm ? (outW - 2 * railW) : (outW - 2 * gap));
    cellH = max(1, round(cellW * 0.68f));
    topPad = collageFilm ? max(gap, round(outW * 0.052f)) : gap;
    footer = collageStamp ? round(outW * 0.22f) : (collageFilm ? max(0, topPad - gap) : 0);
    outH = topPad + 4 * (cellH + gap) + footer;
  } else {
    outW = highResolution ? 2048 : 800;
    if (collageFilm) {
      railW = round(outW * 0.068f);
      gap = round(max(24, margin) * outW / 2048.0f);
      cellW = max(1, (outW - 2 * railW - gap) / 2);
      cellH = cellW;
      topPad = max(gap, round(outW * 0.036f));
      footer = collageStamp ? round(outW * 0.095f) : topPad;
      outH = topPad + 2 * cellH + gap + (collageStamp ? gap + footer : footer);
    } else {
      gap = round(margin * outW / 2048.0f);
      cellW = max(1, (outW - 3 * gap) / 2);
      cellH = cellW;
      topPad = gap;
      footer = collageStamp ? round(outW * 0.085f) : 0;
      outH = outW + footer;
    }
  }
  PImage out = createImage(outW, outH, RGB);
  out.loadPixels();
  java.util.Arrays.fill(out.pixels, bg);
  int[] four = {0, 1, 2, 3};
  int leftStart = collageStrip ? (collageFilm ? railW : gap) : (collageFilm ? (outW - (2 * cellW + gap)) / 2 : gap);
  int[] cellXs = new int[4], cellYs = new int[4];
  for (int k = 0; k < 4; k++) {
    Photo p = photos.get(collageMode == 1 ? selected : picks.get(k));
    Edit e = p.edit.copy();
    if (collageMode == 1) e.filter = four[k];
    int renderLimit = max(cellW, cellH);
    if (collageCover) {
      int ow = e.turns % 2 == 0 ? p.original.width : p.original.height;
      int oh = e.turns % 2 == 0 ? p.original.height : p.original.width;
      float ar = max(0.05f, (ow * e.cw) / max(1.0f, oh * e.ch));
      float cellAr = cellW / (float)max(1, cellH);
      float boost = max(ar / cellAr, cellAr / ar);
      renderLimit = min(4096, max(renderLimit, ceil(renderLimit * boost)));
    }
    PImage tile = renderImage(p.original, e, renderLimit, false);
    tile.loadPixels();
    int cellX = collageStrip ? leftStart : leftStart + (k % 2) * (cellW + gap);
    int cellY = collageStrip ? topPad + k * (cellH + gap) : topPad + (k / 2) * (cellH + gap);
    cellXs[k] = cellX; cellYs[k] = cellY;
    if (collageCover) {
      // 셀에 꽉 채우기(중앙 크롭): 비율 왜곡 없이 셀 전체를 빈틈없이 채운다.
      float sc = max(cellW / (float)tile.width, cellH / (float)tile.height);
      float offX = (tile.width - cellW / sc) * 0.5f;
      float offY = (tile.height - cellH / sc) * 0.5f;
      for (int y = 0; y < cellH; y++) {
        int sy = constrain((int)(offY + (y + 0.5f) / sc), 0, tile.height - 1);
        for (int x = 0; x < cellW; x++) {
          int sx = constrain((int)(offX + (x + 0.5f) / sc), 0, tile.width - 1);
          int c = tile.pixels[sy * tile.width + sx];
          float a = ((c >>> 24) & 255) / 255.0f;
          int r = round(lerp((bg >> 16) & 255, (c >> 16) & 255, a));
          int g = round(lerp((bg >> 8) & 255, (c >> 8) & 255, a));
          int b = round(lerp(bg & 255, c & 255, a));
          out.pixels[(cellY + y) * outW + cellX + x] = 0xff000000 | (r << 16) | (g << 8) | b;
        }
      }
    } else {
      // 셀에 비율 유지하여 맞춤: 사진을 임의로 잘라내거나 늘리지 않는다.
      float sc = min(cellW / (float)tile.width, cellH / (float)tile.height);
      int tw = max(1, round(tile.width * sc)), th = max(1, round(tile.height * sc));
      int left = cellX + (cellW - tw) / 2, top = cellY + (cellH - th) / 2;
      for (int y = 0; y < th; y++) for (int x = 0; x < tw; x++) {
        int c = tile.pixels[min(tile.height - 1, y * tile.height / th) * tile.width + min(tile.width - 1, x * tile.width / tw)];
        float a = ((c >>> 24) & 255) / 255.0f;
        int r = round(lerp((bg >> 16) & 255, (c >> 16) & 255, a));
        int g = round(lerp((bg >> 8) & 255, (c >> 8) & 255, a));
        int b = round(lerp(bg & 255, c & 255, a));
        out.pixels[(top + y) * outW + left + x] = 0xff000000 | (r << 16) | (g << 8) | b;
      }
    }
  }
  out.updatePixels();
  if (collageFilm || (collageStamp && footer > 0)) {
    PGraphics pg = createGraphics(outW, outH);
    pg.beginDraw();
    pg.image(out, 0, 0);
    if (collageFilm) {
      // 양쪽 35mm 필름 타공(스프로킷 홀) 레일 및 필름 에지 각인
      float hw = railW * 0.42f, hh = hw * 0.72f, hr = max(2, hw * 0.22f);
      float pitch = hw * 1.48f;
      int holeCount = max(1, floor((outH - pitch * 0.4f) / pitch));
      float startY = (outH - (holeCount - 1) * pitch - hh) * 0.5f;
      float lx = (railW - hw) * 0.5f, rx = outW - railW + (railW - hw) * 0.5f;
      pg.strokeWeight(max(1, outW / 900.0f));
      for (int i = 0; i < holeCount; i++) {
        float hy = startY + i * pitch;
        pg.fill(243, 239, 230);
        pg.stroke(58, 64, 76);
        pg.rect(lx, hy, hw, hh, hr);
        pg.rect(rx, hy, hw, hh, hr);
      }
      pg.noFill();
      pg.stroke(255, 34);
      pg.strokeWeight(max(1, outW / 900.0f));
      for (int k = 0; k < 4; k++) pg.rect(cellXs[k], cellYs[k], cellW, cellH);
      pg.noStroke();
      float headSize = max(8, topPad * 0.36f);
      pg.textFont(createFont(uiFontName, headSize, true));
      pg.fill(236, 174, 78, 195);
      pg.textAlign(LEFT, CENTER);
      pg.text("▶ FILM 400", leftStart, topPad * 0.5f);
      pg.textAlign(RIGHT, CENTER);
      pg.text("01A - 04A ◀", outW - leftStart, topPad * 0.5f);
    }
    if (collageStamp && footer > 0) {
      boolean darkPaper = luma(bg) < 128;
      int inkMain = collageFilm ? color(246, 214, 152) : (darkPaper ? color(236, 240, 246) : color(36, 42, 54));
      int inkSub = collageFilm ? color(202, 158, 96) : (darkPaper ? color(152, 166, 188) : color(104, 114, 130));
      int lineCol = collageFilm ? color(120, 96, 62, 170) : (darkPaper ? color(70, 82, 102) : color(188, 194, 204));
      int sidePad = collageFilm ? leftStart : gap;
      float maxTextW = max(60, outW - 2 * sidePad - 12);
      float fy = outH - footer;
      pg.stroke(lineCol);
      pg.strokeWeight(max(1, outW / 600.0f));
      pg.line(sidePad, fy + footer * 0.14f, outW - sidePad, fy + footer * 0.14f);
      pg.noStroke();
      String mainText = collageTitle == null ? "" : collageTitle.trim();
      String datePart = formatCollageDate(collageDateMode);
      String tagPart = (collageSub != null && collageSub.trim().length() > 0) ? collageSub.trim() : (collageStrip ? "PHOTO BOOTH" : "FOUR CUTS");
      String subText = datePart.length() > 0 ? (tagPart.length() > 0 ? datePart + "  ·  " + tagPart : datePart) : tagPart;
      pg.textAlign(CENTER, CENTER);
      if (mainText.length() > 0) {
        float titleSize = max(11, footer * (collageStrip ? 0.23f : 0.30f));
        pg.textFont(createFont(uiFontName, titleSize, true));
        float tw = pg.textWidth(mainText);
        if (tw > maxTextW) {
          titleSize = max(9, titleSize * (maxTextW / tw));
          pg.textFont(createFont(uiFontName, titleSize, true));
        }
        pg.fill(inkMain);
        pg.text(mainText, outW / 2.0f, fy + footer * (subText.length() > 0 ? 0.44f : 0.56f));
      }
      if (subText.length() > 0) {
        float dateSize = max(9, footer * (mainText.length() > 0 ? (collageStrip ? 0.16f : 0.21f) : (collageStrip ? 0.21f : 0.27f)));
        pg.textFont(createFont(uiFontName, dateSize, true));
        float sw = pg.textWidth(subText);
        if (sw > maxTextW) {
          dateSize = max(8, dateSize * (maxTextW / sw));
          pg.textFont(createFont(uiFontName, dateSize, true));
        }
        pg.fill(mainText.length() > 0 ? inkSub : inkMain);
        pg.text(subText, outW / 2.0f, fy + footer * (mainText.length() > 0 ? 0.75f : 0.56f));
      }
    }
    pg.endDraw();
    return pg.get();
  }
  return out;
}
