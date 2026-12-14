const http=require('http'),fs=require('fs'),path=require('path');const {chromium}=require('playwright');
// The page is the folder above; MAPLIBRE_DIR = an unpacked maplibre-gl@5.24.0 when unpkg is not reachable.
const HERE=path.join(__dirname,'..'), ML=process.env.MAPLIBRE_DIR;
async function serve(){const srv=http.createServer((q,r)=>{const f=path.join(HERE,decodeURIComponent(new URL(q.url,'http://x').pathname));if(!fs.existsSync(f)||fs.statSync(f).isDirectory()){r.writeHead(404);r.end();return;}r.end(fs.readFileSync(f));});await new Promise(o=>srv.listen(0,'127.0.0.1',o));return srv;}
async function launch(){return chromium.launch({args:['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});}
async function openPage(b,port,{w=1280,h=860,dsf=1,q='view=stockholm&lang=sv',hash=''}={}){
 const c=await b.newContext({viewport:{width:w,height:h},deviceScaleFactor:dsf,acceptDownloads:true});
 if (ML) await c.route('https://unpkg.com/maplibre-gl@5.24.0/dist/**',r=>r.fulfill({path:path.join(ML,'dist',r.request().url().split('/dist/')[1])}));
 const p=await c.newPage();p.errs=[];p.on('pageerror',e=>p.errs.push('PAGEERR '+e));p.on('console',m=>{if(m.type()==='error')p.errs.push(m.text().slice(0,200))});
 await p.goto(`http://127.0.0.1:${port}/index.html?${q}${hash}`);await p.waitForFunction(()=>window.__moveraReady===true,null,{timeout:180000});
 return p;}
async function idle(p,max=15000){await p.evaluate((max)=>new Promise(res=>{const m=window.map;let done=false;const fin=()=>{if(!done){done=true;res();}};if(m.loaded()&&!m.isMoving()){m.once('idle',fin);m.triggerRepaint();}else m.once('idle',fin);setTimeout(fin,max);}),max);}
module.exports={serve,launch,openPage,idle,HERE};
