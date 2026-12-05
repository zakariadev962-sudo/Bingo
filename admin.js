(() => {
const ADMIN_NAME = "/@D0R00R0";
const $ = id => document.getElementById(id);
const DB_NAME = "ZakariaMGCourseFiles";
let db;
function openDB(){
 return new Promise((resolve,reject)=>{
  const req=indexedDB.open(DB_NAME,1);
  req.onupgradeneeded=()=>req.result.createObjectStore("files");
  req.onsuccess=()=>{db=req.result;resolve(db)};
  req.onerror=()=>reject(req.error);
 });
}
function filePut(key,file){return new Promise((resolve,reject)=>{const tx=db.transaction("files","readwrite");tx.objectStore("files").put(file,key);tx.oncomplete=resolve;tx.onerror=()=>reject(tx.error);});}
function fileGet(key){return new Promise((resolve,reject)=>{const r=db.transaction("files").objectStore("files").get(key);r.onsuccess=()=>resolve(r.result);r.onerror=()=>reject(r.error);});}
function fileDelete(key){return new Promise(resolve=>{const tx=db.transaction("files","readwrite");tx.objectStore("files").delete(key);tx.oncomplete=resolve;});}
const readCourses=()=>JSON.parse(localStorage.getItem("zmg_courses")||"[]");
const saveCourses=x=>localStorage.setItem("zmg_courses",JSON.stringify(x));
function showSite(name){
 $("authScreen").style.display="none";$("siteContent").style.display="block";
 let greeting=document.getElementById("visitorGreeting");
 if(!greeting){greeting=document.createElement("div");greeting.id="visitorGreeting";greeting.style.cssText="position:fixed;bottom:18px;right:18px;z-index:40;background:#111713;border:1px solid #39f28b66;border-radius:30px;padding:7px 14px;font-size:12px;color:#39f28b";document.body.append(greeting);}
 greeting.textContent="مرحباً، "+name;
 if(name===ADMIN_NAME){const b=document.createElement("button");b.className="admin-launch";b.textContent="⚙ لوحة الإدارة";b.onclick=()=>openAdmin();document.body.append(b);}
 renderExtraCourses();
}
$("authForm").addEventListener("submit",e=>{
 e.preventDefault();const name=$("visitorName").value.trim();
 if(name.length<1){$("authError").textContent="اكتب اسم المستخدم أولاً.";return;}
 sessionStorage.setItem("zmg_user",name);showSite(name);
});
function openAdmin(){ $("adminPanel").style.display="block";renderManager(); }
$("closeAdmin").onclick=()=>{$("adminPanel").style.display="none";};
$("logoutSite").onclick=()=>{sessionStorage.removeItem("zmg_user");location.reload();};
$("addCourseForm").addEventListener("submit",async e=>{
 e.preventDefault();
 try{
  const id="c_"+Date.now(), image=$("newCourseImage").files[0], lesson=$("newCourseFile").files[0];
  if(image)await filePut(id+"_image",image);
  if(lesson)await filePut(id+"_file",lesson);
  const courses=readCourses();
  courses.push({id,title:$("newCourseTitle").value.trim(),tag:$("newCourseTag").value.trim()||"COURSE",desc:$("newCourseDesc").value.trim(),price:$("newCoursePrice").value.trim(),hasImage:!!image,hasFile:!!lesson});
  saveCourses(courses);e.target.reset();renderManager();renderExtraCourses();alert("تمت إضافة الدورة على هذا المتصفح.");
 }catch(err){alert("تعذر حفظ الملفات. قد تكون مساحة المتصفح غير كافية.");}
});
async function renderManager(){
 const root=$("manageCourses");root.replaceChildren();
 const courses=readCourses();
 if(!courses.length){root.textContent="لم تضف دورات بعد.";return;}
 for(const c of courses){
  const row=document.createElement("div");row.className="admin-row";
  const info=document.createElement("span");info.textContent=c.title+" — "+(c.price||"");
  const del=document.createElement("button");del.className="delete";del.textContent="حذف";
  del.onclick=async()=>{if(confirm("هل تريد حذف هذه الدورة؟")){await fileDelete(c.id+"_image");await fileDelete(c.id+"_file");saveCourses(readCourses().filter(x=>x.id!==c.id));renderManager();renderExtraCourses();}};
  row.append(info,del);root.append(row);
 }
}
async function renderExtraCourses(){
 const host=document.querySelector("#courses .cards");if(!host)return;
 host.querySelectorAll("[data-extra-course]").forEach(x=>x.remove());
 for(const c of readCourses()){
  const card=document.createElement("article");card.className="card";card.dataset.extraCourse="1";
  if(c.hasImage){const f=await fileGet(c.id+"_image");if(f){const img=document.createElement("img");img.className="extra-course-media";img.alt=c.title;img.src=URL.createObjectURL(f);card.append(img);}}
  const body=document.createElement("div");body.className="card-body";
  const tag=document.createElement("span");tag.className="tag";tag.textContent=c.tag;
  const h=document.createElement("h3");h.textContent=c.title;
  const p=document.createElement("p");p.textContent=c.desc;
  const price=document.createElement("div");price.className="price";price.textContent=c.price;
  body.append(tag,h,p,price);
  if(c.hasFile){const f=await fileGet(c.id+"_file");if(f){const url=URL.createObjectURL(f);const a=document.createElement("a");a.className="btn primary";a.href=url;a.target="_blank";a.rel="noopener";a.textContent=f.type.startsWith("video/")?"مشاهدة / فتح الدرس":"فتح ملف الدورة";body.append(a);}}
  card.append(body);host.append(card);
 }
}
openDB().then(()=>{
 const saved=sessionStorage.getItem("zmg_user");
 if(saved)showSite(saved);
}).catch(()=>{const saved=sessionStorage.getItem("zmg_user");if(saved)showSite(saved);});
})();