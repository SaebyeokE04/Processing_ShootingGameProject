// API 키는 이번 프로세스의 메모리에만 둔다. 파일·소스·로그·프리셋에 쓰지 않는다.
private char[] studioSessionKey=new char[0];
private int studioKeyProvider=-1;
int studioKeyDialogProvider=AI_OPENAI;
volatile boolean studioKeyDialogDone=false;
volatile char[] studioKeyChoice;
volatile String studioKeyDialogError;
boolean studioKeyDialogOpen=false;
synchronized boolean studioKeyReady(){return studioSessionKey.length>0 && studioKeyProvider==studioProvider;}
synchronized String studioApiKey()throws Exception{return studioApiKey(studioProvider);}
synchronized String studioApiKey(int provider)throws Exception{
  if(studioSessionKey.length==0 || studioKeyProvider!=provider || studioProvider!=provider)throw new Exception("앱의 AI 생성 탭에서 API 키를 등록하세요.");
  // HTTP 헤더를 만드는 동안만 문자열 사본을 사용한다. 디스크에는 저장하지 않는다.
  return new String(studioSessionKey);
}
synchronized void clearStudioApiKey(){java.util.Arrays.fill(studioSessionKey,'\0');studioSessionKey=new char[0];studioKeyProvider=-1;char[] pending=studioKeyChoice;studioKeyChoice=null;if(pending!=null)java.util.Arrays.fill(pending,'\0');}
synchronized void setStudioApiKey(char[] input)throws Exception{
  String valid=validatedFilterAPIKey(input==null?null:new String(input));
  clearStudioApiKey();studioSessionKey=valid.toCharArray();studioKeyProvider=studioProvider;
}
void openStudioKeyDialog(){
  if(dialogOpen)return;stopGeneratedAgent("키 등록 후 다시 시작하세요.");dialogOpen=true;studioKeyDialogOpen=true;studioKeyDialogProvider=studioProvider;
  final String service=providerName(studioKeyDialogProvider);
  java.awt.EventQueue.invokeLater(new Runnable(){public void run(){
    javax.swing.JPasswordField field=new javax.swing.JPasswordField(30);char[] entered=null;
    try{
      javax.swing.JPanel panel=new javax.swing.JPanel(new java.awt.BorderLayout(0,8));
      panel.add(new javax.swing.JLabel("<html>"+service+" API 키 · 이번 실행 동안만 사용<br>종료하면 삭제되며 파일에 저장하지 않습니다.</html>"),java.awt.BorderLayout.NORTH);
      panel.add(field,java.awt.BorderLayout.CENTER);
      int result=javax.swing.JOptionPane.showConfirmDialog(null,panel,"이번 실행의 API 키 등록",javax.swing.JOptionPane.OK_CANCEL_OPTION,javax.swing.JOptionPane.PLAIN_MESSAGE);
      if(result==javax.swing.JOptionPane.OK_OPTION){entered=field.getPassword();studioKeyChoice=entered.clone();}
      else studioKeyChoice=null;
    }catch(Exception ex){studioKeyDialogError="키 입력 창을 열지 못했습니다.";}
    finally{if(entered!=null)java.util.Arrays.fill(entered,'\0');field.setText("");studioKeyDialogDone=true;}
  }});
}
void pollStudioKeyDialog(){
  if(!studioKeyDialogDone)return;
  studioKeyDialogDone=false;studioKeyDialogOpen=false;dialogOpen=false;
  char[] value=studioKeyChoice;studioKeyChoice=null;
  try{
    if(studioKeyDialogError!=null){agentNotice=studioKeyDialogError;studioKeyDialogError=null;return;}
    if(value==null){agentNotice="키 입력을 취소했습니다. 기존 등록 상태를 유지합니다.";return;}
    if(studioKeyDialogProvider!=studioProvider){agentNotice="서비스가 바뀌어 입력한 키를 등록하지 않았습니다.";return;}
    setStudioApiKey(value);agentPhase="키 등록됨";agentNotice="선택한 서비스에 이번 실행용 키를 등록했습니다. 반복 또는 한 번 생성을 시작하세요.";
  }catch(Exception ex){agentNotice="키 형식을 확인하세요. 공백·줄바꿈 없이 입력하세요.";}
  finally{if(value!=null)java.util.Arrays.fill(value,'\0');}
}
