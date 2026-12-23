// Run from toeic_app after building tool/image_web_probe.dart into build/image_probe.
// Uses a temporary, isolated Chrome profile and no real user login/session.
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const {spawn} = require('node:child_process');
const assert = require('node:assert/strict');
const delay = ms => new Promise(resolve=>setTimeout(resolve,ms));
const imageUrl = process.argv[2];
if (!imageUrl?.startsWith('http://localhost:3000/uploads/')) throw new Error('Pass a local backend uploads image URL');

(async()=>{
  const root = path.resolve('build/image_probe');
  const profile = fs.mkdtempSync(path.resolve('build/image-profile-'));
  const mime = {'.html':'text/html','.js':'text/javascript','.json':'application/json','.wasm':'application/wasm','.png':'image/png','.ttf':'font/ttf','.otf':'font/otf'};
  const server = http.createServer((req,res)=>{
    const relative = decodeURIComponent(new URL(req.url,'http://localhost').pathname);
    const file = path.resolve(root,relative === '/' ? 'index.html' : '.'+relative);
    if(!file.startsWith(root+path.sep) || !fs.existsSync(file) || !fs.statSync(file).isFile()){res.writeHead(404);res.end();return;}
    res.setHeader('Content-Type',mime[path.extname(file)] || 'application/octet-stream');
    fs.createReadStream(file).pipe(res);
  });
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  const chrome = spawn(process.env.CHROME_EXECUTABLE || 'C:/Program Files/Google/Chrome/Application/chrome.exe',[
    '--headless=new','--no-first-run','--no-default-browser-check','--disable-background-networking',
    '--remote-debugging-port=0',`--user-data-dir=${profile}`,'about:blank',
  ],{windowsHide:true,stdio:'ignore'});
  let socket;
  try {
    const portFile=path.join(profile,'DevToolsActivePort');
    for(let n=0;n<100&&!fs.existsSync(portFile);n++) await delay(100);
    const port=fs.readFileSync(portFile,'utf8').split('\n')[0];
    const tabs=await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
    socket=new WebSocket(tabs.find(tab=>tab.type==='page').webSocketDebuggerUrl);
    await new Promise((resolve,reject)=>{socket.addEventListener('open',resolve,{once:true});socket.addEventListener('error',reject,{once:true});});
    let sequence=0;const pending=new Map(),errors=[];
    socket.addEventListener('message',event=>{
      const message=JSON.parse(event.data);
      if(message.id){const p=pending.get(message.id);pending.delete(message.id);message.error?p?.reject(message.error):p?.resolve(message.result);}
      else if(message.method==='Runtime.exceptionThrown')errors.push(message.params.exceptionDetails.exception?.description || message.params.exceptionDetails.text);
    });
    const send=(method,params={})=>new Promise((resolve,reject)=>{const id=++sequence;pending.set(id,{resolve,reject});socket.send(JSON.stringify({id,method,params}));});
    await send('Runtime.enable');await send('Page.enable');
    await send('Page.navigate',{url:`http://127.0.0.1:${server.address().port}/?image=${encodeURIComponent(imageUrl)}`});
    const expression=`(()=>{function images(root){return [...root.querySelectorAll('img'),...[...root.querySelectorAll('*')].flatMap(e=>e.shadowRoot?images(e.shadowRoot):[])];}return images(document).map(i=>({src:i.src,width:i.naturalWidth,height:i.naturalHeight,complete:i.complete}));})()`;
    let images=[];
    for(let n=0;n<100;n++){
      images=(await send('Runtime.evaluate',{expression,returnByValue:true})).result.value || [];
      if(images.some(image=>image.src===imageUrl&&image.complete&&image.width>0))break;
      await delay(300);
    }
    const displayed=images.find(image=>image.src===imageUrl&&image.complete&&image.width>0);
    assert.ok(displayed,`Image not decoded in Flutter Web: ${JSON.stringify({images,errors})}`);
    const screenshot=await send('Page.captureScreenshot',{format:'png'});
    fs.writeFileSync(path.resolve('build/part1-image-web.png'),Buffer.from(screenshot.data,'base64'));
    console.log(JSON.stringify({status:'PASS',image:displayed,errors,screenshot:'build/part1-image-web.png'}));
  } finally {
    socket?.close();chrome.kill();server.closeAllConnections();await new Promise(resolve=>server.close(resolve));
  }
})().catch(error=>{console.error(error);process.exitCode=1;});
