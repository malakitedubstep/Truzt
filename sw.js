/* Truzt offline helper: keeps the app, its pictures and the Bible text on the phone,
   and quietly fetches updates in the background. */
const CACHE="truzt-v24";
const SHELL=["./","index.html","manifest.json","images/logo.jpg","images/cross.jpg","images/mountains.jpg","images/bg-cross.jpg"];
self.addEventListener("install",e=>{e.waitUntil(caches.open(CACHE).then(c=>c.addAll(SHELL)).then(()=>self.skipWaiting()))});
self.addEventListener("activate",e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim()))});
self.addEventListener("fetch",e=>{
  const r=e.request,u=new URL(r.url);
  if(r.method!=="GET")return;
  /* never cache sign-in or database traffic */
  if(/supabase\.co$/.test(u.hostname))return;
  const cacheable=u.origin===location.origin||/(^|\.)unpkg\.com$|cdn\.jsdelivr\.net$|fonts\.(googleapis|gstatic)\.com$/.test(u.hostname);
  if(!cacheable)return;
  e.respondWith(caches.open(CACHE).then(async c=>{
    const hit=await c.match(r);
    const net=fetch(r).then(res=>{if(res&&(res.ok||res.type==="opaque"))c.put(r,res.clone());return res}).catch(()=>hit);
    return hit||net;
  }));
});
