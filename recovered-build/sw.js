const name="capital-os-bee6db68a40e4440", files=["/assets/charts-Z1h-gyBd.js","/assets/database-l0sNRNKZ.js","/assets/index-CDfYpZFz.js","/assets/index-Dw-9JYzg.css","/icon-180.png","/icon-192.png","/icon-512.png","/index.html","/manifest.webmanifest"];
self.addEventListener('install',e=>e.waitUntil(caches.open(name).then(c=>c.addAll(files))));
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith('capital-os-')&&k!==name).map(k=>caches.delete(k)))).then(()=>self.clients.claim())));
self.addEventListener('fetch',e=>{const u=new URL(e.request.url);if(e.request.method!=='GET'||u.origin!==location.origin)return;
if(e.request.mode==='navigate'&&u.pathname==='/'){e.respondWith(caches.open(name).then(c=>c.match('/index.html')).then(r=>r||fetch(e.request)));return}
if(files.includes(u.pathname))e.respondWith(caches.open(name).then(c=>c.match(u.pathname)).then(r=>r||fetch(e.request)))});
