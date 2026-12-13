"use strict";

const main = document.querySelector("#main");
const dialog = document.querySelector("#dialog");
const groupLabel = document.querySelector("#group");
const colors = ["#52755e","#ad6452","#54748b","#8b6b9b","#a17637","#437e7b"];
const seed = () => ({
  members: [{id:"me",name:"自分",icon:"自",color:colors[0]}],
  groups: [{id:"home",name:"わたしたち",members:["me"]}],
  events: [], posts: [], group:"home"
});
const db = new Promise((resolve,reject) => {
  const request = indexedDB.open("hour",1);
  request.onupgradeneeded = () => request.result.createObjectStore("state");
  request.onsuccess = () => resolve(request.result);
  request.onerror = () => reject(request.error);
});
async function load() {
  const connection = await db;
  return new Promise((resolve,reject) => {
    const request = connection.transaction("state").objectStore("state").get("hour");
    request.onsuccess = () => resolve(request.result ?? seed());
    request.onerror = () => reject(request.error);
  });
}
async function update(change) {
  const connection = await db;
  state = await new Promise((resolve,reject) => {
    const tx = connection.transaction("state","readwrite");
    const store = tx.objectStore("state");
    const request = store.get("hour");
    let next;
    request.onsuccess = () => {
      next = request.result ?? seed();
      try { change(next); store.put(next,"hour"); }
      catch (error) { reject(error); tx.abort(); }
    };
    tx.oncomplete = () => resolve(next);
    tx.onabort = () => reject(tx.error ?? new Error("保存できませんでした"));
  });
}
const esc = value => String(value ?? "").replace(/[&<>"']/g,c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const pad = number => String(number).padStart(2,"0");
const id = () => crypto.randomUUID();
const dayKey = d => [d.getFullYear(),pad(d.getMonth()+1),pad(d.getDate())].join("-");
const fromKey = key => new Date(key+"T00:00:00");
const today = () => dayKey(new Date());
const shift = (key, days) => { const d = fromKey(key); d.setDate(d.getDate()+days); return dayKey(d); };
const weekdays = ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"];
const weekday = key => weekdays[fromKey(key).getDay()];
const short = key => {
  const date = fromKey(key);
  return (date.getMonth()+1)+"/"+date.getDate();
};
const dateText = key => short(key)+" ("+weekday(key)+")";
const monthText = key => {
  const date = fromKey(key);
  return date.getFullYear()+"/"+(date.getMonth()+1);
};
const weekStart = key => shift(key,-((fromKey(key).getDay()+6)%7));

// Cabinet Office published calendar for 2026–2027, including statutory holidays.
const holidays = new Map([
  ["01-01","元日"],["02-11","建国記念の日"],["02-23","天皇誕生日"],
  ["04-29","昭和の日"],["05-03","憲法記念日"],["05-04","みどりの日"],
  ["05-05","こどもの日"],["08-11","山の日"],["09-23","秋分の日"],
  ["11-03","文化の日"],["11-23","勤労感謝の日"]
].flatMap(([date,name])=>[2026,2027].map(year=>[year+"-"+date,name])).concat([
  ["2026-01-12","成人の日"],["2026-03-20","春分の日"],["2026-05-06","振替休日"],
  ["2026-07-20","海の日"],["2026-09-21","敬老の日"],["2026-09-22","国民の休日"],
  ["2026-10-12","スポーツの日"],["2027-01-11","成人の日"],["2027-03-21","春分の日"],
  ["2027-03-22","振替休日"],["2027-07-19","海の日"],["2027-09-20","敬老の日"],
  ["2027-10-11","スポーツの日"]
]));
function dayTone(key) {
  const day = fromKey(key).getDay();
  if (!holidays.has(key) && day!==0 && day!==6) return "";
  if (state.holidayTheme) return "theme-date";
  return holidays.has(key)||day===0 ? "red-date" : "blue-date";
}

const palette = ["#41834e","#c45078","#347db0","#c66a24","#8057ad","#b28b18","#238a83","#936147","#ad66a1","#596fc1","#d35449","#687078"];
const repeats = ["繰り返さない","毎日","毎週","隔週","毎月","毎年","カスタム"].map((name,id)=>({id:String(id),name}));
const units = ["日","週","月","年"].map(name=>({id:name,name}));
const initialTags = ["家族","","お出かけ","","","","","","","仕事","","その他"];
const tagName = i => (state.tags ?? initialTags)[i]?.trim() || "";
const tagColorNames = ["赤","オレンジ","黄","緑","青緑","青","紫","ピンク"];
const tagColorGroups = [
  {name:"鮮やか",colors:["#e3323c","#f47421","#e4b300","#28a745","#009c98","#2475ef","#884ae8","#e63788"]},
  {name:"やわらか",colors:["#ff9b9c","#ffc192","#f8df80","#9bdaa5","#87d9d2","#91bdfa","#c6a5f4","#f5a8ce"]},
  {name:"深め",colors:["#a51c32","#a84c15","#846400","#1b653a","#00635e","#1b459b","#552c8b","#992053"]}
];
const tagColors = tagColorGroups.flatMap(group=>group.colors);
const tagColor = index => {
  const chosen=state.tagColors?.[index];
  return /^#[0-9a-f]{6}$/i.test(chosen)?chosen:palette[index];
};
const eventColor = row => (owner(row)&&tagName(row.tag)&&tagColor(row.tag)) || color(row.member);
const dayNumber = key => Date.parse(key)/86400000;
function occurs(row,key) {
  if (key<row.date) return false;
  if (key===row.date) return true;
  const rule = row.repeat;
  if (!rule || !rule.kind || rule.kind==="0") return false;
  const [unit,interval] = ({1:["日",1],2:["週",1],3:["週",2],4:["月",1],5:["年",1]})[rule.kind] ?? [rule.unit,rule.interval];
  const days = dayNumber(key)-dayNumber(row.date);
  if (unit==="日" || unit==="週") return days%(interval*(unit==="週"?7:1))===0;
  const base = fromKey(row.date), date = fromKey(key);
  const months = (date.getFullYear()-base.getFullYear())*12+date.getMonth()-base.getMonth();
  return date.getDate()===base.getDate() && months%(interval*(unit==="年"?12:1))===0;
}
function eventSegments(rows,first,last) {
  const result = [];
  for (let date=first;date<=last;date=shift(date,1)) {
    for (const row of rows) {
      const duration = dayNumber(row.endDate||row.date)-dayNumber(row.date);
      const earliest = date<(row.endDate||row.date) ? row.date : shift(date,-duration);
      if (!row.repeat || row.repeat.kind==="0") {
        if (date>=row.date && date<=(row.endDate||row.date)) add(row,row.date,date,duration);
        continue;
      }
      for (let occurrence=earliest;occurrence<=date;occurrence=shift(occurrence,1)) {
        if (occurs(row,occurrence)) add(row,occurrence,date,duration);
      }
    }
  }
  function add(row,occurrence,date,duration) {
    const occurrenceEnd = shift(occurrence,duration);
    const start = date===occurrence ? row.start : "00:00";
    const end = date===occurrenceEnd ? row.end : "24:00";
    if (row.allDay || end>start) result.push({...row,date,occurrence,occurrenceEnd,start,end});
  }
  return result.sort(sorter);
}
const moveMonth = (key, amount) => {
  const date = fromKey(key);
  date.setDate(1);
  date.setMonth(date.getMonth()+amount);
  return dayKey(date);
};
const minute = time => Number(time.slice(0,2))*60+Number(time.slice(3));
const options = (items, selected) => items.map(({id,name}) => `<option value="${esc(id)}" ${id===selected?"selected":""}>${esc(name)}</option>`).join("");
const btn = (action,label,data="",cls="") => `<button type="button" class="${cls}" data-action="${action}" data-id="${esc(data)}">${label}</button>`;
let state, page="calendar", mode="month", selected=today(), viewer="me";
let toastTimer, timelineDate, pickerMonth, pickerDate;
const photos = new Map();
const currentGroup = () => state.groups.find(g=>g.id===state.group) ?? state.groups[0];
const person = member => state.members.find(m=>m.id===member) ?? state.members[0];
const isMemberColor = value => /^#[a-f0-9]{6}$/i.test(value);
const color = member => {
  const assigned = currentGroup().memberColors?.[member];
  const fallback = person(member).color;
  return isMemberColor(assigned) ? assigned : isMemberColor(fallback) ? fallback : colors[0];
};
const owner = row => row.member===viewer;
const hidden = row => row.visibility==="busy" && !owner(row);
const title = row => {
  if (hidden(row)) return person(row.member).name+"の予定";
  const icon=tagName(row.tag)?tagIcon(row.tag):"";
  return icon?icon+" "+row.title:row.title;
};
const sorter = (a,b) => (a.date+a.start).localeCompare(b.date+b.start);
const events = () => {
  const group = currentGroup();
  return state.events.filter(row=>owner(row) || (
    row.groups.includes(group.id) && group.members.includes(row.member)
  )).sort(sorter);
};
const groupPosts = () => state.posts.filter(row=>row.group===currentGroup().id);
const avatar = member => `<span class="avatar" style="--color:${color(member)}">${esc(person(member).icon)}</span>`;
const dot = member => `<i class="dot" style="--color:${color(member)}"></i>`;
const selectedButton = (action,label,key,active) => `<button type="button" data-action="${action}" data-id="${key}" class="${active?"active":""}" aria-pressed="${active}">${label}</button>`;
function toast(message) {
  const status = document.querySelector("#toast");
  status.textContent = message;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(()=>status.textContent="",2400);
}
function eventRow(row) {
  return `<button type="button" class="entry" data-action="event-detail" data-id="${row.id}" data-occurrence="${row.occurrence??row.date}"><i class="dot" style="--color:${eventColor(row)}"></i>${row.allDay?"":`<time>${row.start}</time>`}<strong>${esc(title(row))}</strong></button>`;
}
function coloredDate(key) {
  return `<span class="${dayTone(key)}">${short(key)}</span> (${weekday(key)})`;
}
const groupMilestones = () => (state.milestones ?? []).filter(row=>row.group===currentGroup().id);
const milestoneMark = row => row.kind==="birthday"?`<svg aria-hidden="true" viewBox="0 0 24 24" width="1.15em" height="1.15em" style="vertical-align:-.16em" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="m4 20 3.5-12L16 16.5 4 20Z M6 14l4 4 M12 7c0-2 1-3 2-4 M17 10c2 0 3-1 4-2 M17 5l1-1 M20 13h1 M9 4V3"/></svg>`:"♡";
function milestoneOccurrences(rows,date) {
  const [year,month,day] = date.split("-").map(Number);
  return rows.filter(row=>{
    if (date<row.date) return false;
    if (!row.annual) return date===row.date;
    const [,startMonth,startDay] = row.date.split("-").map(Number);
    const lastDay = new Date(year,month,0).getDate();
    return month===startMonth && day===Math.min(startDay,lastDay);
  });
}
function milestoneLabel(row,date) {
  const [year,month] = date.split("-").map(Number);
  const [startYear,startMonth] = row.date.split("-").map(Number);
  if (row.kind==="birthday") return row.name+"（"+(year-startYear)+"歳）";
  if (row.count==="days") return row.name+"（"+(dayNumber(date)-dayNumber(row.date)+1)+"日目）";
  const months = (year-startYear)*12+month-startMonth;
  return row.name+"（"+Math.floor(months/12)+"年"+months%12+"ヶ月目）";
}
function milestoneButton(row,date,style="") {
  return btn("milestone-edit",`<span aria-hidden="true">${milestoneMark(row)}</span> ${esc(milestoneLabel(row,date))}`,row.id,"milestone-event "+style);
}
const isMultiDay = row => row.occurrenceEnd > row.occurrence;
function eventBands(rows,first,last) {
  const spans = new Map();
  for (const row of rows) {
    if (!isMultiDay(row) || row.date<first || row.date>last) continue;
    const key = row.id+"|"+row.occurrence;
    const span = spans.get(key);
    if (span) span.last = row.date;
    else spans.set(key,{row,first:row.date,last:row.date});
  }
  const lanes = [];
  const bands = [...spans.values()].sort((a,b)=>a.first.localeCompare(b.first)||b.last.localeCompare(a.last)).map(span=>{
    let lane = lanes.findIndex(end=>end<span.first);
    if (lane===-1) lane=lanes.length;
    lanes[lane]=span.last;
    return {...span,lane};
  });
  return {bands,lanes:lanes.length};
}
function bandClasses(span) {
  return [span.first>span.row.occurrence?"continues-from":"",span.last<span.row.occurrenceEnd?"continues-to":""].join(" ");
}
function yearOverview(year) {
  const milestones=groupMilestones();
  const months=Array.from({length:12},(_,index)=>{
    const month=index+1;
    const first=new Date(year,index,1);
    const count=new Date(year,month,0).getDate();
    const days=Array.from({length:first.getDay()},()=>"<span></span>");
    let marks=0;
    for (let day=1;day<=count;day++) {
      const date=dayKey(new Date(year,index,day));
      const marked=milestoneOccurrences(milestones,date).length>0;
      if (marked) marks++;
      days.push(`<span class="${dayTone(date)}" style="${marked?"text-decoration:underline;font-weight:700":""}">${day}</span>`);
    }
    const active=selected.slice(0,7)===dayKey(first).slice(0,7);
    return `<button type="button" class="${active?"primary":"outline"}" data-action="year-month" data-id="${dayKey(first)}" aria-label="${year}年${month}月、誕生日・記念日のある日 ${marks}日" style="padding:8px 4px;min-width:0;display:grid;gap:6px;align-content:start"><strong>${month}月</strong><span aria-hidden="true" style="display:grid;grid-template-columns:repeat(7,minmax(0,1fr));font-size:clamp(8px,2.4vw,12px);line-height:1.45">${days.join("")}</span></button>`;
  });
  modal("年間一覧",`<div class="form">
    <div class="row">${year>1000?btn("open-year","‹ 前年",year-1,"outline"):"<span></span>"}<strong>${year}年</strong>${year<9999?btn("open-year","翌年 ›",year+1,"outline"):"<span></span>"}</div>
    <div style="display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:6px">${months.join("")}</div>
    <small class="quiet">下線のある日：誕生日・記念日</small>
    <div>${btn("month-jump","年月を選ぶ","","outline")}</div>
  </div>`);
}
function goToMonth(date) {
  selected=date;
  dialog.close();
  render();
  main.querySelector('[data-action="month-jump"]')?.focus({preventScroll:true});
}
function monthGrid(anchor, active, rows, picker=false, milestones=[]) {
  const d = fromKey(anchor);
  const month = d.getMonth();
  d.setDate(1);
  const start = shift(dayKey(d),-d.getDay());
  const last = new Date(d.getFullYear(),month+1,0).getDate();
  const byDay = new Map();
  for (const row of rows) {
    if (!byDay.has(row.date)) byDay.set(row.date,[]);
    byDay.get(row.date).push(row);
  }
  const weekCount = Math.ceil((last+d.getDay())/7);
  const weeks = Array.from({length:weekCount},(_,index)=>{
    const first = shift(start,index*7);
    return {first,layout:picker?{bands:[],lanes:0}:eventBands(rows,first,shift(first,6))};
  });
  const bandLanes = weeks.reduce((total,{layout})=>total+layout.lanes,0);
  return `<div class="week">${weekdays.map(item=>`<span>${item}</span>`).join("")}</div><div class="month${picker?"":" calendar-month"}" style="--week-count:${weekCount};--band-lanes:${bandLanes}">${weeks.map(({first,layout})=>{
    const cells = Array.from({length:7},(_,i)=>{
    const key = shift(first,i);
    const entries = byDay.get(key) ?? [];
    const tone = dayTone(key);
    const special = milestoneOccurrences(milestones,key);
    const marks = picker ? (entries.length ? '<span class="mark" style="--color:var(--green)"></span>' : '') : entries.filter(row=>!isMultiDay(row)).slice(0,3).map(row=>`<span class="mark" style="--color:${eventColor(row)}"></span>`).join("");
    return `<button class="day ${fromKey(key).getMonth()!==month?"out":""} ${key===active?"selected":""} ${key===today()?"today":""}" type="button" style="grid-column:${i+1}" data-action="${picker?"pick-date":"day"}" data-id="${key}" aria-pressed="${key===active}" aria-label="${dateText(key)}、${picker?"記録":"予定"}${entries.length}件${special.length?"、記念日・誕生日"+special.length+"件":""}" ${picker&&key>today()?"disabled":""}><span class="date ${tone}">${fromKey(key).getDate()}</span><span class="marks">${special.length?`<span class="milestone-mark" aria-hidden="true">${milestoneMark(special[0])}</span>`:""}${marks}</span></button>`;
    }).join("");
    const bands = layout.bands.map(span=>{
      const col = dayNumber(span.first)-dayNumber(first)+1;
      const width = dayNumber(span.last)-dayNumber(span.first)+1;
      return `<span class="month-band ${bandClasses(span)}" aria-hidden="true" style="grid-column:${col}/span ${width};--lane:${span.lane};--color:${eventColor(span.row)}"></span>`;
    }).join("");
    return `<div class="month-week" style="--bands:${layout.lanes}">${cells}${bands}</div>`;
  }).join("")}</div>`;
}
function timeGrid(rows,milestones) {
  const count = mode==="week" ? 7 : 1;
  const start = count===7 ? weekStart(selected) : selected;
  const days = Array.from({length:count},(_,i)=>shift(start,i));
  const weekly = count===7 ? eventBands(rows,start,days[6]) : {bands:[],lanes:0};
  const allDay = rows.some(row=>row.allDay && days.includes(row.date) && (count===1||!isMultiDay(row))) || days.some(key=>milestoneOccurrences(milestones,key).length);
  const bandHeader = weekly.bands.length?`<div class="week-bands time-top" style="--days:7"><span class="week-band-label">連日</span>${weekly.bands.map(span=>{
    const col = dayNumber(span.first)-dayNumber(start)+2;
    const width = dayNumber(span.last)-dayNumber(span.first)+1;
    return `<button type="button" class="all-day-block weekly-band ${bandClasses(span)}" data-action="event-detail" data-id="${esc(span.row.id)}" data-occurrence="${span.row.occurrence}" style="grid-column:${col}/span ${width};grid-row:${span.lane+1};--color:${eventColor(span.row)}" title="${esc(title(span.row))}">${esc(title(span.row))}</button>`;
  }).join("")}</div>`:"";
  const heading = count===7 || allDay ? `<div class="time-top" style="--days:${count}"><span aria-hidden="true"></span>${days.map(key=>`<div>${count===7?`<span>${weekday(key)}</span><strong class="${dayTone(key)}" aria-label="${short(key)}">${fromKey(key).getDate()}</strong>`:""}${milestoneOccurrences(milestones,key).map(row=>milestoneButton(row,key,"all-day-block")).join("")}${rows.filter(row=>row.date===key&&row.allDay&&(count===1||!isMultiDay(row))).map(row=>`<button type="button" class="all-day-block" data-action="event-detail" data-id="${row.id}" data-occurrence="${row.occurrence}" style="--color:${eventColor(row)}" title="${esc(title(row))}">${esc(title(row))}</button>`).join("")}</div>`).join("")}</div>` : "";
  return `${heading}${bandHeader}<div class="hour-scroll" tabindex="0" aria-label="時間軸" style="--days:${count}"><div class="time-axis"><div class="ruler">${Array.from({length:24},(_,i)=>`<span style="top:calc(${i} * var(--hour))">${pad(i)}:00</span>`).join("")}</div>${days.map(key=>{
    const daily = rows.filter(row=>row.date===key&&!row.allDay);
    const columns = [];
    let cluster = [];
    const layout = [];
    function finish() {
      for (const event of cluster) layout.push({...event,width:100/columns.length});
      cluster = [];
      columns.length = 0;
    }
    for (const row of daily) {
      const start = minute(row.start);
      if (columns.length && columns.every(end=>end<=start)) finish();
      let lane = columns.findIndex(end=>end<=start);
      if (lane<0) lane = columns.length;
      columns[lane] = minute(row.end);
      cluster.push({row,lane,start});
    }
    finish();
    return `<div class="lane" data-date="${key}">${layout.map(({row,lane,start,width})=>`<button type="button" class="block" data-action="event-detail" data-id="${row.id}" data-occurrence="${row.occurrence??row.date}" style="--color:${eventColor(row)};top:${start/14.4}%;height:${(minute(row.end)-start)/14.4}%;left:${lane*width}%;width:${width}%" aria-label="${esc(row.start+" "+title(row))}">${count===1?row.start+" ":""}${esc(title(row))}</button>`).join("")}</div>`;
  }).join("")}</div><div class="day-end">24:00</div></div>`;
}
function calendar() {
  const monday = weekStart(selected);
  const sunday = shift(monday,6);
  const first = mode==="week" ? monday : mode==="month" ? moveMonth(selected,0) : selected;
  const last = mode==="week" ? sunday : mode==="month" ? shift(moveMonth(selected,1),-1) : selected;
  const rows = eventSegments(events(),mode==="month"?shift(first,-6):first,mode==="month"?shift(last,6):last);
  const shown = rows.filter(row=>row.date===selected);
  const milestones = groupMilestones();
  const special = milestoneOccurrences(milestones,selected);
  const period = mode==="month"?monthText(selected):mode==="day"?dateText(selected):short(monday)+"–"+short(sunday);
  return `<div class="seg controls" role="group" aria-label="表示期間">${[["day","日"],["month","月"],["week","週"]].map(([key,label])=>selectedButton("mode",label,key,mode===key)).join("")}</div>
    <section class="panel"><div class="month-head period"><button data-action="move" data-id="-1" aria-label="前の期間">‹</button><h2>${mode==="month"?'<button type="button" data-action="month-jump" aria-label="年月を選ぶ" style="font:inherit;width:auto;padding-inline:12px">'+period+' ▾</button>':mode==="day"?coloredDate(selected):period}</h2><button data-action="move" data-id="1" aria-label="次の期間">›</button></div>
    ${mode==="month"?monthGrid(selected,selected,rows,false,milestones):timeGrid(rows,milestones)}</section>
    ${mode!=="month"?"":`<section class="agenda"><div class="section-head"><h2>${coloredDate(selected)}</h2></div>${special.map(row=>milestoneButton(row,selected)).join("")}${shown.length||special.length?shown.map(row=>eventRow(row)).join(""):'<p class="quiet">予定はありません。</p>'}</section>`}`;
}
function visibleMemoryPhotos(entries) {
  const members = new Set();
  const ids = new Set();
  for (const row of entries) {
    if (ids.size===2) break;
    if (!row.photo || members.has(row.member)) continue;
    members.add(row.member);
    ids.add(row.id);
  }
  return ids;
}
function saveMemoryRecord(posts,record,hasNewPhoto,removePhoto,confirmation) {
  const old = posts.find(item=>item.id===record.id);
  if (old && (old.member!==record.member || old.group!==record.group)) throw new Error("この記録は編集できません。");
  const photo = hasNewPhoto?record.photo:removePhoto?null:old?.photo??null;
  if (!photo && !record.text) throw new Error("写真かテキストを追加してください。");
  const samePhotoSlot = Boolean(old?.photo && old.date===record.date);
  let replacement;
  if (photo && (hasNewPhoto || !samePhotoSlot)) {
    const otherPhotos = posts.filter(row=>row.id!==record.id && row.group===record.group && row.date===record.date && row.photo);
    if (!samePhotoSlot) {
      replacement = otherPhotos.filter(row=>row.member===record.member)
        .sort((a,b)=>b.created.localeCompare(a.created))[0];
      if (!replacement && visibleMemoryPhotos(otherPhotos).size>=2) throw new Error("この日は写真が2枚あります。「選んだ写真を取り消す」を押すと、ひとことだけ保存できます。");
    } else if (hasNewPhoto) replacement = old;

    if (replacement) {
      const signature = [replacement.id,replacement.photoRevision??replacement.created,record.date].join("|");
      if (confirmation!==signature) {
        const error = new Error("この日の自分の写真を入れ替えます。下の確認にチェックして保存してください。");
        error.photoReplacement = signature;
        throw error;
      }
    }
  }
  if (replacement && replacement!==old) {
    if (replacement.text) put(posts,{...replacement,photo:null,photoRevision:null});
    else posts.splice(posts.indexOf(replacement),1);
  }
  const photoRevision = photo?(hasNewPhoto?id():old?.photoRevision??null):null;
  put(posts,{...record,created:old?.created??record.created,photo,photoRevision});
}
function timeline() {
  const posts = groupPosts().filter(row=>!timelineDate||row.date<=timelineDate)
    .sort((a,b)=>b.date.localeCompare(a.date)||b.created.localeCompare(a.created));
  const days = new Map();
  for (const row of posts) {
    if (!days.has(row.date)) days.set(row.date,[]);
    days.get(row.date).push(row);
  }
  return `<div class="timeline-tools"><div class="row page-actions">${btn("open-picker","日付を選ぶ","","outline")}</div>
    ${timelineDate?`<div class="row"><span class="meta">${dateText(timelineDate)} 以前</span>${btn("latest","最新へ戻る")}</div>`:""}</div>
    <div class="journal memory-${state.memoryLayout==="compact"?"compact":"alternate"}">${days.size?[...days].map(([date,entries],index)=>{
      const photoIds = visibleMemoryPhotos(entries);
      return `<section class="journal-day${photoIds.size?" has-photos":""}${index%2?" photo-right":""}">
      <div class="journal-entries">${entries.map((row,entryIndex)=>{
        const showPhoto = photoIds.has(row.id);
        const caption = `${entryIndex===0?`<strong class="memory-date">${dateText(date)}</strong>`:""}${row.text?`<span class="memory-text">${esc(row.text)}</span>`:""}<span class="meta">${avatar(row.member)}<strong>${esc(person(row.member).name)}</strong></span>`;
        return `<article class="post${showPhoto?" has-photo":""}">
          ${showPhoto?btn("memory-photo",`<img draggable="false" src="${photoUrl(row)}" alt="思い出の写真">`,row.id,"memory-photo"):""}
          ${btn("read-post",caption,row.id,"memory-caption memory-edit")}
        </article>`;
      }).join("")}</div></section>`;
    }).join(""):`<p class="quiet">${timelineDate?"この日以前の記録はありません。":"記録はありません。"}</p>`}</div>`;
}
function datePicker(focusAction,focusKey) {
  const nextMonth = moveMonth(pickerMonth,1);
  modal("日付を選ぶ",`<div class="picker"><div class="month-head period"><button data-action="picker-month" data-id="-1" aria-label="前の月">‹</button><h3>${monthText(pickerMonth)}</h3><button data-action="picker-month" data-id="1" aria-label="次の月" ${nextMonth>today()?"disabled":""}>›</button></div>
    ${monthGrid(pickerMonth,pickerDate,groupPosts(),true)}
    <p class="quiet">● 記録がある日</p>
    ${pickerDate?btn("jump-date",dateText(pickerDate)+"の記録へ",pickerDate,"primary"):''}
    </div>`);
  dialog.classList.add("date-picker");
  if (focusAction) {
    const control = dialog.querySelector(`[data-action="${focusAction}"][data-id="${focusKey}"]`);
    (control&&!control.disabled ? control : dialog.querySelector(".modal-head button")).focus({preventScroll:true});
  }
}
function photoKey(row) {
  return JSON.stringify([row.id,row.photoRevision??row.created]);
}
function photoUrl(row) {
  const key = photoKey(row);
  if (!photos.has(key)) photos.set(key,URL.createObjectURL(row.photo));
  return photos.get(key);
}
function render() {
  applyAppIcon();
  applyAppearance(state.themeIndex,state.darkMode);
  const savedPhotos = new Set(state.posts.filter(row=>row.photo).map(photoKey));
  for (const [key,url] of photos) {
    if (savedPhotos.has(key)) continue;
    URL.revokeObjectURL(url);
    photos.delete(key);
  }
  const group = currentGroup();
  const count = group.members.length;
  groupLabel.closest("header").hidden=page==="settings";
  groupLabel.innerHTML = `<span class="group-name">${esc(group.name)}</span><span class="group-avatars" role="group" aria-label="グループのメンバー">${group.members.slice(0,3).map(member=>`<button class="member-avatar-button" type="button" data-action="member-profile" data-id="${esc(member)}" aria-label="${esc(person(member).name)}の情報">${avatar(member)}</button>`).join("")}${count>3?btn("member-profiles",`<span class="avatar extra">＋${count-3}</span>`,"","member-avatar-button"):""}</span>`;
  const scrollTop = main.querySelector(".hour-scroll")?.scrollTop;
  main.classList.toggle("day-view",page==="calendar"&&mode!=="month");
  main.innerHTML = page==="settings" ? settingsContent() : `${viewer!=="me"?`<div class="row legend"><span>${esc(person(viewer).name)}の表示プレビュー</span>${btn("reset-viewer","自分に戻る","","outline")}</div>`:""}${page==="calendar"?calendar():timeline()}`;
  for (const name of ["calendar","timeline","settings"]) {
    const button = document.querySelector(`nav [data-action="${name}"]`);
    if (name===page) button.setAttribute("aria-current","page");
    else button.removeAttribute("aria-current");
  }
  const navigation = document.querySelector("nav");
  navigation.querySelector(".nav-action")?.remove();
  if (viewer==="me" && page!=="settings") {
    navigation.insertAdjacentHTML("beforeend",page==="calendar"
      ? btn("new-event","＋ 予定を追加","","primary nav-action")
      : btn("new-post","＋ 記録を追加","","primary nav-action"));
  }
  const hourScroll = main.querySelector(".hour-scroll");
  if (hourScroll) hourScroll.scrollTop = scrollTop??7*52;
}
dialog.addEventListener("close",()=>{
  if (state) applyAppearance(state.themeIndex,state.darkMode);
});
function modal(label,body) {
  dialog.classList.remove("date-picker");
  dialog.innerHTML = `<div class="row modal-head"><h2 id="modal-title" tabindex="-1" autofocus>${label}</h2><button type="button" class="modal-close" data-action="close" aria-label="閉じる">×</button></div>${body}`;
  dialog.setAttribute("aria-labelledby","modal-title");
  if (!dialog.open) dialog.showModal();
  dialog.querySelector("#modal-title").focus({preventScroll:true});
  dialog.scrollTop = 0;
}
const errorLine = '<p class="error" role="alert"></p>';
const themes = [
  ["フォレスト","#31483a","#a5cdb0"],["ローズ","#a03458","#f3a2bf"],
  ["ブルー","#245c97","#9ac8ff"],["オレンジ","#9a4819","#ffba8a"],
  ["パープル","#684098","#d7b5ff"],["マスタード","#775910","#ead080"],
  ["ティール","#176c62","#92e0d2"],["ブラウン","#754c36","#dfb49d"],
  ["ライラック","#774577","#ecc0ed"],["インディゴ","#4854a0","#b3bfff"],
  ["レッド","#a53436","#ffa9a6"],["スレート","#4f5d6c","#bfcddc"]
];
const fonts = [
  ["Noto Sans JP","Noto Sans JP"],
  ["BIZ UDPGothic","BIZ UDPゴシック"],
  ["M PLUS 1p","M PLUS 1p"],
  ["Zen Kaku Gothic New","Zen Kaku Gothic New"],
  ["M PLUS Rounded 1c","M PLUS Rounded 1c"],
  ["Zen Maru Gothic","Zen Maru Gothic"],
  ["Kosugi Maru","Kosugi Maru"],
  ["Noto Serif JP","Noto Serif JP","serif"],
  ["Shippori Mincho","Shippori Mincho","serif"],
  ["Kaisei Decol","Kaisei Decol","serif"]
];
const selectedFont = () => fonts.find(([family])=>family===state.font) ?? fonts[0];
const fontStack = ([family,,type]) => type==="serif"
  ? `"${family}", "Hiragino Mincho ProN", "Yu Mincho", serif`
  : `"${family}", system-ui, "Hiragino Sans", sans-serif`;
function applyAppearance(index=0,dark=false,font=selectedFont()) {
  const root = document.documentElement;
  const theme = themes[index] ?? themes[0];
  root.dataset.scheme=dark?"dark":"light";
  root.style.setProperty("--ui-font",fontStack(font));
  root.style.setProperty("--green",theme[dark?2:1]);
  document.querySelector('meta[name="theme-color"]').content=getComputedStyle(root).getPropertyValue("--paper").trim();
}
const defaultIconColors = {background:"#8aa570",left:"#255435",right:"#a7be90"};
const iconFields = [["background","背景色"],["left","左の丸の色"],["right","右の丸の色"]];
function iconColors() {
  return Object.fromEntries(iconFields.map(([key])=>{
    const value = state.iconColors?.[key] ?? "";
    return [key,/^#[0-9a-f]{6}$/i.test(value)?value:defaultIconColors[key]];
  }));
}
function iconImage(colors,size=128) {
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = size;
  const ctx = canvas.getContext("2d");
  ctx.scale(size/128,size/128);
  const rounded = (x,y,w,h,r,fill)=>{
    ctx.beginPath();
    ctx.roundRect(x,y,w,h,r);
    ctx.fillStyle = fill;
    ctx.fill();
  };
  const dot = (x,fill)=>{
    ctx.beginPath();
    ctx.arc(x,91,7.5,0,2*Math.PI);
    ctx.fillStyle = fill;
    ctx.fill();
  };
  rounded(0,0,128,128,26,colors.background);
  rounded(22,29,84,80,12,"#fffdf7");
  ctx.fillStyle = colors.background;
  ctx.fillRect(22,46,84,3);
  for (const x of [40,82]) {
    rounded(x-2,20,14,19,7,colors.background);
    rounded(x,18,10,19,5,"#fffdf7");
  }
  ctx.fillStyle = "#122c19";
  ctx.font = "700 40px system-ui, sans-serif";
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.fillText("12",64,68);
  dot(69,colors.right);
  dot(59,colors.left);
  return canvas.toDataURL("image/png");
}
function applyAppIcon() {
  const link = document.querySelector("#app-icon");
  const colors = iconColors();
  const key = Object.values(colors).join("");
  if (link.dataset.colors===key) return;
  link.href = iconImage(colors,64);
  link.dataset.colors = key;
}
function updateIconPreview(form) {
  const colors = Object.fromEntries(iconFields.map(([key])=>[key,form.elements[key].value]));
  form.querySelector(".icon-preview img").src = iconImage(colors);
}
function appIconSettings() {
  const colors = iconColors();
  modal("アプリアイコン",`<form class="form" data-form="app-icon">
    <div class="icon-preview"><img src="${iconImage(colors)}" alt="アプリアイコンのプレビュー" width="96" height="96"></div>
    <div class="settings-card">${iconFields.map(([key,label])=>`<label class="icon-color-row"><span>${label}</span><input type="color" name="${key}" value="${colors[key]}"></label>`).join("")}</div>
    <div class="row">${btn("reset-icon","標準に戻す","","outline")}<button class="primary">保存</button></div>${errorLine}
  </form>`);
}
function appearanceSettings(section) {
  const selected = Number(state.themeIndex)||0;
  modal(section==="font"?"フォント":"カラーテーマ",`<form class="form" data-form="appearance">
    ${section==="font"?`<fieldset class="font-options"><legend>フォントを選ぶ</legend>
      ${fonts.map(font=>`<label class="check"><input type="radio" name="font" value="${esc(font[0])}" ${selectedFont()[0]===font[0]?"checked":""}>
        <span class="font-option-text"><strong>${font[1]}</strong><span class="font-example" style="font-family:${esc(fontStack(font))}">12/12 (Sat)　09:00　一緒にランチ</span></span>
      </label>`).join("")}</fieldset>`:`
    <div class="appearance-preview" aria-label="外観のプレビュー">
      <div class="panel"><div class="period"><h2>12/2026</h2></div><div class="week"><span>Mon</span><span>Tue</span><span>Wed</span><span>Thu</span><span>Fri</span><span>Sat</span><span>Sun</span></div><div class="month">${[7,8,9,10,11,12,13].map(day=>`<span class="day${day===11?" selected":""}"><span class="date">${day}</span></span>`).join("")}</div></div>
      <div class="entry"><i class="dot"></i><time>12:00</time><strong>一緒にランチ</strong></div>
    </div>
    <label>カラーテーマ<input type="range" name="accent" min="0" max="11" step="1" value="${selected}" aria-valuetext="${themes[selected][0]}"></label>
    <div class="theme-swatches" aria-hidden="true">${themes.map(([,color])=>`<span style="--swatch:${color}"></span>`).join("")}</div>
    <output name="themeName" class="theme-sample">${themes[selected][0]}</output>`}
    ${errorLine}<button class="primary">保存</button></form>`);
}
const icons = {
  calendar:'<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M7 3v4m10-4v4M3 10h18"/>',
  clock:'<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
  repeat:'<path d="M20 8H7a4 4 0 0 0-4 4m13-8 4 4-4 4M4 16h13a4 4 0 0 0 4-4M8 12l-4 4 4 4"/>',
  pin:'<path d="M20 10c0 5-8 11-8 11S4 15 4 10a8 8 0 0 1 16 0Z"/><circle cx="12" cy="10" r="2.5"/>',
  tag:'<path d="M3 4h8l10 10-7 7L3 10Z"/><circle cx="7.5" cy="8" r="1"/>',
  share:'<circle cx="9" cy="7" r="3"/><path d="M3 20v-2a6 6 0 0 1 12 0v2M17 4a3 3 0 0 1 0 6m1 4a5 5 0 0 1 3 4v2"/>',
  note:'<rect x="5" y="3" width="15" height="18" rx="2"/><path d="M3 8h4m-4 8h4m3-7h6m-6 5h6"/>'
};
function fieldLabel(text,icon) {
  return icon ? `<span class="field-label"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">${icons[icon]}</svg>${text}</span>` : text;
}
function dateField(label,value,max="",name="date",icon="") {
  return `<label>${fieldLabel(label,icon)}${dateControl(label,value,max,name)}</label>`;
}
function dateControl(label,value,max,name,fullYear=false) {
  return `<span class="date-field">
    <span class="date-display" aria-hidden="true">${fullYear?esc(value.replaceAll("-","/")):dateText(value)}</span><span aria-hidden="true">▦</span>
    <input aria-label="${label}" type="date" name="${name}" required ${fullYear?'data-full-year min="0001-01-01"':""} value="${esc(value)}" ${max?`max="${max}"`:""}>
  </span>`;
}
function eventBoundary(label,date,dateName,time,timeName,allDay) {
  return `<div class="event-boundary">${fieldLabel(label,"clock")}
    <div class="datetime-box">
      ${dateControl(label+"日付",date,"",dateName)}
      <span class="time-only" ${allDay?"hidden":""}><input type="hidden" name="${timeName}" ${allDay?"disabled":""} value="${esc(time)}"><button type="button" class="time-trigger" data-action="time-edit" data-id="${timeName}" aria-label="${label}時刻 ${esc(time)}" aria-expanded="false">${esc(time)}</button></span>
    </div>
  </div>`;
}
dialog.addEventListener("input",event=>{
  const form = event.target.form;
  if (form?.dataset.form==="app-icon") updateIconPreview(form);
  if (form?.dataset.form==="appearance") {
    const accent = form.elements.accent;
    const index = Number(accent?.value ?? state.themeIndex ?? 0);
    if (accent) {
      const label = themes[index][0];
      accent.setAttribute("aria-valuetext",label);
      form.elements.themeName.value = label;
    }
    const font = fonts.find(([family])=>family===form.elements.font?.value) ?? selectedFont();
    applyAppearance(index,state.darkMode,font);
  }
  const field = event.target.closest(".date-field input");
  if (field) field.parentElement.querySelector(".date-display").textContent = field.value ? (field.hasAttribute("data-full-year")?field.value.replaceAll("-","/"):dateText(field.value)) : "日付を選ぶ";
});
function holidaySettings() {
  modal("休日の色",`<form class="form" data-form="holiday-color">
    <div class="holiday-preview"><strong>プレビュー</strong><div class="week">${["Mon","Tue","Wed","Thu","Fri","Sat","Sun"].map((day,i)=>`<span>${day}<strong data-preview-day="${i}">${[28,29,30,31,1,2,3][i]}</strong></span>`).join("")}</div></div>
    <label class="check"><input type="radio" name="theme" value="1" ${state.holidayTheme?"checked":""}>テーマカラーに合わせる</label>
    <label class="check"><input type="radio" name="theme" value="0" ${state.holidayTheme?"":"checked"}>土曜を青、日曜・祝日を赤にする</label>
    ${errorLine}<button class="primary">保存</button></form>`);
  previewHolidayColors(state.holidayTheme);
}
function previewHolidayColors(theme) {
  for (const [day,standard] of [[4,"red-date"],[5,"blue-date"],[6,"red-date"]]) {
    dialog.querySelector(`[data-preview-day="${day}"]`).className=theme?"theme-date":standard;
  }
}

let placeResults = [];
function applyPlace(place,focus=true) {
  const form = dialog.querySelector('[data-form="event"]');
  form.elements.place.value=place?JSON.stringify(place):"";
  const button=form.querySelector('[data-action="place-toggle"]');
  button.textContent=place?.name||"場所を追加";
  button.classList.toggle("is-empty",!place);
  button.setAttribute("aria-expanded","false");
  form.querySelector('[data-action="place-clear"]').hidden=!place;
  form.querySelector(".place-search").hidden=true;
  if (focus) button.focus();
}
async function searchPlaces() {
  const form = dialog.querySelector('[data-form="event"]');
  const results = form.querySelector("[data-place-results]");
  const query = form.elements.query.value.trim();
  const button=form.querySelector('[data-action="place-search"]');
  if (button.disabled) return;
  if (!query) { results.textContent="施設名または住所を入力してください。"; return; }
  button.disabled=true;
  results.textContent="検索中…";
  placeResults=[];
  const params = new URLSearchParams({q:query,limit:"6"});
  try {
    const response=await fetch("https://photon.komoot.io/api/?"+params,{signal:AbortSignal.timeout(12000)});
    if (!response.ok) throw new Error("場所検索サービスに接続できませんでした。");
    const body=await response.json();
    if (!form.isConnected || !dialog.open) return;
    placeResults=(body.features||[]).flatMap(feature=>{
      const [lon,lat]=feature.geometry?.coordinates||[];
      if (!Number.isFinite(lat)||!Number.isFinite(lon)) return [];
      const p=feature.properties||{};
      const address=[...new Set([p.state,p.city,p.district,p.street,p.housenumber].filter(Boolean))].join(" ");
      return [{name:p.name||address||"名称なし",address,lat,lon}];
    });
    results.innerHTML=placeResults.length ? placeResults.map((place,i)=>btn("place-select",`<strong>${esc(place.name)}</strong><small>${esc(place.address)}</small>`,i,"outline place-result")).join("") : "候補が見つかりませんでした。";
  } catch (error) {
    results.textContent=error.name==="TimeoutError"?"場所検索がタイムアウトしました。":error.message;
  } finally {
    button.disabled=false;
  }
}
main.addEventListener("change",async event=>{
  const control = event.target;
  if (!control.matches('[data-setting="dark"]')) return;
  control.disabled = true;
  try {
    await update(next=>{next.darkMode=control.checked;});
    const restoreFocus = document.activeElement===control || document.activeElement===document.body;
    render();
    if (restoreFocus) main.querySelector('[data-setting="dark"]')?.focus();
  } catch {
    if (control.isConnected) {
      control.checked = Boolean(state.darkMode);
      main.querySelector(".error").textContent = "設定を保存できませんでした。";
    }
  } finally {
    control.disabled = false;
  }
});
function hourAfter(date,time) {
  const [hour,minute] = time.split(":").map(Number);
  const nextHour = hour+1;
  return {date:nextHour===24?shift(date,1):date,time:pad(nextHour%24)+":"+pad(minute)};
}
function updateEventEnd(form) {
  const {date,start,endDate,end} = form.elements;
  const next = hourAfter(date.value,start.value);
  endDate.value = next.date;
  setEventTime(end,next.time);
  endDate.dispatchEvent(new Event("input",{bubbles:true}));
}
function setEventTime(input,value) {
  input.value = value;
  const button = input.nextElementSibling;
  const label = input.name==="start"?"開始時刻":"終了時刻";
  button.textContent = value;
  button.setAttribute("aria-label",label+" "+value);
}
function closeTimeEditor(form) {
  const editor = form.querySelector(".time-editor");
  if (!editor) return;
  const trigger = form.elements[editor.dataset.field].nextElementSibling;
  trigger.setAttribute("aria-expanded","false");
  editor.remove();
  return trigger;
}
function openTimeEditor(form,field) {
  closeTimeEditor(form);
  const input = form.elements[field];
  const [hour,minute] = input.value.split(":");
  const choices = (total,chosen)=>Array.from({length:total},(_,i)=>`<option ${pad(i)===chosen?"selected":""}>${pad(i)}</option>`).join("");
  const label = field==="start"?"開始時刻":"終了時刻";
  const panel = document.createElement("div");
  panel.className = "time-editor";
  panel.dataset.field = field;
  panel.setAttribute("role","group");
  panel.setAttribute("aria-label",label+"を選ぶ");
  panel.innerHTML = `<div class="fields"><label>時<select data-hour>${choices(24,hour)}</select></label><label>分<select data-minute>${choices(60,minute)}</select></label></div>
    <div class="row">${btn("time-cancel","戻る","","outline")}<button type="button" class="primary" data-action="time-confirm" aria-label="${label}を確定">✓ 確定</button></div>`;
  input.closest(".event-boundary").append(panel);
  input.nextElementSibling.setAttribute("aria-expanded","true");
  panel.querySelector("select").focus();
}
function confirmEventTime(form) {
  const panel = form.querySelector(".time-editor");
  const field = panel.dataset.field;
  const value = panel.querySelector("[data-hour]").value+":"+panel.querySelector("[data-minute]").value;
  setEventTime(form.elements[field],value);
  if (field==="start" && form.elements.date.value) {
    updateEventEnd(form);
    openTimeEditor(form,"end");
  } else {
    closeTimeEditor(form)?.focus();
  }
}
dialog.addEventListener("change",event=>{
  const field=event.target;
  const form=field.form;
  if (form?.dataset.form==="holiday-color" && field.name==="theme") previewHolidayColors(field.value==="1");
  if (form?.dataset.form==="milestone" && field.name==="kind") form.querySelector("[data-milestone-count]").hidden=field.value==="birthday";
  if (form?.dataset.form==="post" && ["date","photo","removePhoto"].includes(field.name)) {
    form.querySelector("[data-photo-replace]").hidden=true;
    form.elements.replacePhoto.checked=false;
    delete form.dataset.photoReplacement;
    form.querySelector("[data-clear-photo]").hidden=!form.elements.photo.files.length;
    form.querySelector(".error").textContent="";
  }
  if (form?.dataset.form!=="event") return;
  if (field.name==="allDay") {
    closeTimeEditor(form);
    for (const label of form.querySelectorAll(".time-only")) {
      label.hidden=field.checked;
      const input=label.querySelector("input");
      input.disabled=field.checked;
    }
  }
  if (field.name==="repeat") form.querySelector("[data-custom]").hidden=field.value!=="6";
  const {date,start,endDate,end,allDay} = form.elements;
  if (field===date && date.value) {
    if (!allDay.checked && start.value &&
      (date.value>endDate.value || (date.value===endDate.value && start.value>=end.value))) {
      updateEventEnd(form);
    } else if (date.value>endDate.value) {
      endDate.value=date.value;
      endDate.dispatchEvent(new Event("input",{bubbles:true}));
    }
  }
});
dialog.addEventListener("keydown",event=>{
  if (event.key==="Enter" && !event.isComposing && event.keyCode!==229 && event.target.matches('[data-form="event"] input[name="title"]')) {
    event.preventDefault();
    event.target.blur();
    return;
  }
  if (event.key==="Enter" && event.target.matches('.place-search input[type="search"]')) {
    event.preventDefault();
    if (!dialog.querySelector('[data-action="place-search"]').disabled) searchPlaces();
  }
});
function parseQuickEvent(input, defaultDate, baseDate=today()) {
  let rest = input.trim().replace(/[０-９／：＠～]/g, char=>char.normalize("NFKC"));
  let date = defaultDate;
  const placeMatch=rest.match(/(?:^|\s)@(?:"([^"]+)"|「([^」]+)」|([^\s@]+))/);
  const place=(placeMatch?.[1]??placeMatch?.[2]??placeMatch?.[3]??"").trim();
  const removeMatch = match => (rest.slice(0,match.index)+" "+rest.slice(match.index+match[0].length)).trim();
  if (placeMatch) rest=removeMatch(placeMatch);
  const dateMatch = rest.match(/(?:^|\s)(明後日|明日|今日|[日月火水木金土]曜(?:日)?|(?:\d{4}\/)?\d{1,2}\/\d{1,2}(?![\d/]))\s*/);
  if (dateMatch) {
    const token = dateMatch[1];
    const relative = ["今日","明日","明後日"].indexOf(token);
    if (relative>=0) date=shift(baseDate,relative);
    else if (token.includes("曜")) {
      const offset=("日月火水木金土".indexOf(token[0])-fromKey(baseDate).getDay()+7)%7;
      date=shift(baseDate,offset);
    } else {
      const parts=token.split("/").map(Number);
      const [year,month,day]=parts.length===3?parts:[fromKey(defaultDate).getFullYear(),...parts];
      const candidate=new Date(year,month-1,day);
      if (candidate.getFullYear()!==year || candidate.getMonth()!==month-1 || candidate.getDate()!==day) throw new Error("日付を確認してください。");
      date=dayKey(candidate);
    }
    rest=removeMatch(dateMatch);
  }
  const allDayMatch=rest.match(/(?:^|\s)終日(?=\s|$)/);
  const allDay=Boolean(allDayMatch);
  if (allDay) rest=removeMatch(allDayMatch);
  const rangeSeparator=/^\s*(?:から|[-－−‐‑‒–—―ー~～〜])\s*/;
  const timePattern=/^(?:(午前|午後)\s*)?(\d{1,2})\s*(?:時(?:\s*(?:(\d{1,2})\s*分|(半)))?|:\s*(\d{2}))(?![\d:])/;
  const bareHour=/^(?:(午前|午後)\s*)?(\d{1,2})(?![\d:])/;
  const readTime = match => {
    const period=match[1],hour=Number(match[2]);
    const minute=Number(match[3]??match[5]??(match[4]?30:0));
    if (hour>(period?12:23) || minute>59) throw new Error("時刻を確認してください。");
    const clockHour=period?hour%12+(period==="午後"?12:0):hour;
    return pad(clockHour)+":"+pad(minute);
  };
  let start="09:00";
  let endDate=date;
  let end="10:00";
  let titlePrefix="";
  if (!allDay) {
    const clockStart=new RegExp("(?:^|\\s)(?="+timePattern.source.slice(1)+"|"+bareHour.source.slice(1)+"\\s*(?:から|[-－−‐‑‒–—―ー~～〜]))");
    const boundary=rest.match(clockStart);
    if (boundary) {
      titlePrefix=rest.slice(0,boundary.index);
      rest=rest.slice(boundary.index+boundary[0].length);
    }
  }
  const shorthand=rest.match(bareHour);
  const startMatch=!allDay && (rest.match(timePattern) ??
    (shorthand && rangeSeparator.test(rest.slice(shorthand[0].length)) ? shorthand : null));
  if (startMatch) {
    start=readTime(startMatch);
    rest=rest.slice(startMatch[0].length).trimStart();
    const separator=rest.match(rangeSeparator);
    if (separator) {
      rest=rest.slice(separator[0].length);
      const endMatch=rest.match(timePattern);
      if (!endMatch) throw new Error("終了時刻を入力してください。");
      end=readTime(endMatch);
      if (end<=start) throw new Error("終了時刻は開始より後にしてください。日をまたぐ場合は詳細で指定できます。");
      rest=rest.slice(endMatch[0].length);
    } else {
      const next=hourAfter(date,start);
      endDate=next.date;
      end=next.time;
    }
  } else if (!allDay) {
    throw new Error("開始時刻または「終日」を入力してください。");
  }
  const title=[titlePrefix.trim(),rest.trim()].filter(Boolean).join(" ");
  if (!title || title.length>100) throw new Error("予定名を100文字以内で入力してください。");
  return {title,date,endDate,start,end,allDay,place};
}
const tagIcon = index => state.tagIcons?.[index] ?? "";
const tagLabel = index => [tagIcon(index),tagName(index)].filter(Boolean).join(" ");
const tagEmojiSegmenter = new Intl.Segmenter("ja",{granularity:"grapheme"});
function isTagIcon(value) {
  return !value || ([...tagEmojiSegmenter.segment(value)].length===1 &&
    /[\p{Extended_Pictographic}\p{Regional_Indicator}\u20e3]/u.test(value));
}
function eventTags() {
  return palette.flatMap((_,i)=>{
    const name=tagName(i);
    return name?[{id:String(i),name:tagLabel(i)}]:[];
  });
}
function quickEventForm(slot) {
  const tags=eventTags();
  modal("予定を追加",`<form class="form" data-form="quick-event" data-date="${slot?.date??selected}" data-start="${slot?.start??""}">
    <input name="quickEvent" aria-label="かんたん入力" maxlength="180" placeholder="例：土曜 10時 公園でピクニック" required>
    ${tags.length ? `<label>${fieldLabel("タグ","tag")}<select name="tag">${options([{id:"",name:"なし"},...tags],"")}</select></label>` : ""}
    <p data-quick-preview class="preline" aria-live="polite" hidden></p>
    ${errorLine}
    <div class="row">${btn("quick-detail","詳細入力","","outline")}<button class="primary" disabled>保存</button></div>
  </form>`);
}
function quickDraft(form) {
  const draft=parseQuickEvent(form.elements.quickEvent.value,form.dataset.date);
  return {...draft,tag:form.elements.tag?.value??"",place:draft.place?{name:draft.place,address:""}:null};
}
function updateQuickPreview(form) {
  const preview=form.querySelector("[data-quick-preview]");
  const save=form.querySelector(".primary");
  save.disabled=true;
  preview.hidden=!form.elements.quickEvent.value.trim();
  if (preview.hidden) return;
  try {
    const draft=quickDraft(form);
    const date=dateText(draft.date)+(draft.endDate!==draft.date?" – "+dateText(draft.endDate):"");
    preview.textContent=[draft.title,date+" · "+(draft.allDay?"終日":draft.start+"–"+draft.end),draft.place?.name].filter(Boolean).join("\n");
    save.disabled=false;
  } catch (error) {
    preview.textContent=error.message;
  }
}
for (const type of ["input","compositionend"]) {
  dialog.addEventListener(type,event=>{
    if (event.target.name==="quickEvent" && !event.isComposing) updateQuickPreview(event.target.form);
  });
}
function eventForm(row,slot,draft) {
  const values=row??draft;
  const legacyPrivate = row && !row.groups.length;
  const date = values?.date??slot?.date??selected;
  const slotEnd = slot && hourAfter(date,slot.start);
  const repeat = row?.repeat ?? {kind:"0",interval:1,unit:"週"};
  const place = values?.place;
  const tags = eventTags();
  modal(row?"予定を編集":"予定を追加",`<form class="form" data-form="event" data-id="${row?.id??""}">
    <label>予定名<input name="title" required maxlength="100" enterkeyhint="done" value="${esc(values?.title)}"></label>
    <label class="check"><input name="allDay" type="checkbox" ${values?.allDay?"checked":""}>${fieldLabel("終日","calendar")}</label>
    ${eventBoundary("開始",date,"date",(values?.allDay?null:values?.start)??slot?.start??"09:00","start",values?.allDay)}
    ${eventBoundary("終了",values?.endDate??slotEnd?.date??date,"endDate",(values?.allDay?null:values?.end)??slotEnd?.time??"10:00","end",values?.allDay)}
    <label>${fieldLabel("繰り返し","repeat")}<select name="repeat">${options(repeats,repeat.kind)}</select></label>
    <div class="fields" data-custom ${repeat.kind==="6"?"":"hidden"}><label>間隔<input type="number" name="interval" min="1" max="999" value="${repeat.interval}"></label><label>単位<select name="unit">${options(units,repeat.unit)}</select></label></div>
    <div class="place-field">${fieldLabel("場所","pin")}<input type="hidden" name="place" value="${esc(place?JSON.stringify(place):"")}"><div class="row"><button type="button" data-action="place-toggle" class="place-trigger ${place?"":"is-empty"}" aria-expanded="false" aria-controls="event-place-search">${esc(place?.name||"場所を追加")}</button><button type="button" data-action="place-clear" class="place-clear" aria-label="場所を削除" ${place?"":"hidden"}>×</button></div>
    <div id="event-place-search" class="place-search form" hidden><input aria-label="場所を検索" name="query" type="search" maxlength="150"><div class="row">${btn("place-search","検索","","outline")}</div><div data-place-results aria-live="polite"></div><small><a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noopener">© OpenStreetMap contributors</a></small></div></div>
    ${tags.length ? `<label>${fieldLabel("タグ","tag")}<select name="tag">${options([{id:"",name:"なし"},...tags],values?.tag??"")}</select></label>` : ""}
    <div><label class="check"><input name="details" type="checkbox" ${row?.visibility==="detail"&&!legacyPrivate?"checked":""}>${fieldLabel("詳細を共有","share")}</label>
    <p class="meta">${legacyPrivate?`この予定は自分だけに表示されています。チェックすると「${esc(currentGroup().name)}」に詳細を共有します。`:"チェックなしの場合は、相手に名前と予定がある時間帯だけが表示されます。"}</p></div>
    <label>${fieldLabel("メモ","note")}<textarea name="note" maxlength="3000" rows="2">${esc(row?.note)}</textarea></label>${errorLine}
    <div class="row">${row?btn("confirm-event","削除",row.id,"danger"):"<span></span>"}<button class="primary">保存</button></div></form>`);
}
function memoryDetail(row) {
  const editable=viewer==="me" && owner(row);
  modal(dateText(row.date),`<article class="form">
    ${row.photo?`<img class="memory-diary-photo" src="${photoUrl(row)}" alt="思い出の写真">`:""}
    ${row.text?`<p class="preline">${esc(row.text)}</p>`:""}
    <div class="row"><span class="meta">${avatar(row.member)}${esc(person(row.member).name)}</span> ${editable?btn("edit-post","編集",row.id,"outline"):""}</div>
  </article>`);
}
function postForm(row) {
  modal(row?"記録を編集":"記録を追加",`<form class="form" data-form="post" data-id="${row?.id??""}">
    <p class="meta">共有先 · ${esc(state.groups.find(g=>g.id===(row?.group??currentGroup().id))?.name)}</p>
    ${dateField("出来事の日付",row?.date??timelineDate??today(),today())}
    <label>写真<input type="file" name="photo" accept="image/*"></label>
    <p class="meta">写真は同じ日・同じグループで2枚まで、1人1枚までです。</p>
    <label class="check" data-photo-replace hidden><input type="checkbox" name="replacePhoto">この日の自分の写真を入れ替える</label>
    <div data-clear-photo hidden>${btn("clear-post-photo","選んだ写真を取り消す","","outline")}</div>
    ${row?.photo?'<label class="check"><input type="checkbox" name="removePhoto">保存済みの写真を外す</label>':""}
    <label>ひとこと<textarea name="text" maxlength="5000" rows="4" placeholder="今日の出来事や、残しておきたい思い出">${esc(row?.text)}</textarea></label>
    ${errorLine}<div class="row">${row?btn("confirm-post","削除",row.id,"danger"):"<span></span>"}<button class="primary">保存</button></div></form>`);
}
const integrations = [
  ["Google カレンダー","OAuthの読み取り権限と差分同期APIで、選択したカレンダーの追加・変更・削除を取得可能。継続同期にはサーバー側の認証管理が必要。","https://developers.google.com/workspace/calendar/api/guides/sync"],
  ["Apple カレンダー","iOS版では端末の許可を得てEventKitで読み取り可能。Webでの非公開iCloudカレンダーの継続同期は追加検証が必要。","https://developer.apple.com/documentation/eventkit/accessing-calendar-using-eventkit-and-eventkitui"],
  ["シンプルカレンダー","KomorebiのiOS版はiCloudやGoogleなど連携先のカレンダーに保存。保存先をhourに接続する方式が候補。","https://simpleapps-calendar-ios.komorebi-studio.com/hc/ja/articles/900004674406"],
  ["TimeTree","公開Connect App APIは2023年12月に終了。直接自動同期に使える公式の公開経路は確認できていない。","https://timetreeapp.com/intl/en/newsroom/2023-12-14/connect-app-api-202312"],
  ["Lifebear","公式の外部連携はiOSカレンダーまたはGoogle経由。それらに保存された予定は元のカレンダー経由が候補。Lifebear固有の予定を直接取得する公開APIは確認できていない。","https://support.lifebear.com/hc/ja/articles/360052273713"]
];
function settingsRow(action,label,value="") {
  return btn(action,`<span>${label}</span><span class="settings-value">${value}<span aria-hidden="true">›</span></span>`,"","settings-row");
}
function settings() {
  const switching = page!=="settings";
  page = "settings";
  if (dialog.open) dialog.close();
  render();
  if (switching) window.scrollTo(0,0);
}
function milestoneSettings() {
  const rows = groupMilestones().slice().sort((a,b)=>a.date.slice(5).localeCompare(b.date.slice(5)));
  modal("記念日・誕生日",`<div class="form">
    <p class="meta">${esc(currentGroup().name)}</p>
    ${rows.length?`<div class="settings-card">${rows.map(row=>btn("milestone-edit",`<span>${milestoneMark(row)} ${esc(row.name)}</span><span class="settings-value">${short(row.date)} ›</span>`,row.id,"settings-row")).join("")}</div>`:'<p>登録はありません。</p>'}
    ${btn("milestone-add","＋ 追加","","primary")}
  </div>`);
}
function milestoneForm(row) {
  const birthday = row?.kind==="birthday";
  modal(row?"記念日・誕生日を編集":"記念日・誕生日を追加",`
    <form class="form" data-form="milestone" data-id="${row?.id??""}">
      <label>種類<select name="kind"><option value="anniversary">記念日</option><option value="birthday" ${birthday?"selected":""}>誕生日</option></select></label>
      <label>名前<input name="name" required maxlength="60" value="${esc(row?.name)}"></label>
      <label>起点の日付・生年月日${dateControl("起点の日付・生年月日",row?.date??today(),"9999-12-31","date",true)}</label>
      <label class="check"><input type="checkbox" name="annual" ${row?.annual===false?"":"checked"}>毎年繰り返す</label>
      <label data-milestone-count ${birthday?"hidden":""}>経過の表示<select name="count"><option value="days">日数（〜日目）</option><option value="months" ${row?.count==="months"?"selected":""}>年・月（〜年〜ヶ月目）</option></select></label>
      <p class="meta">2/29を毎年繰り返す場合、うるう年以外は2/28に表示します。</p>
      <div class="row">${row?btn("milestone-remove","削除",row.id,"danger"):"<span></span>"}<button class="primary">保存</button></div>
      ${errorLine}
    </form>`);
}
function memoryLayoutSettings() {
  modal("表示レイアウト",`<form class="form" data-form="memory-layout">
    <fieldset class="font-options"><legend>memoryの写真一覧</legend>
      <label class="check"><input type="radio" name="layout" value="alternate" ${state.memoryLayout==="compact"?"":"checked"}><span>左右交互（標準）</span></label>
      <label class="check"><input type="radio" name="layout" value="compact" ${state.memoryLayout==="compact"?"checked":""}><span>コンパクト一覧</span></label>
    </fieldset>
    ${errorLine}<button class="primary">保存</button></form>`);
}
const plannedSettings = [
  {id:"account",label:"アカウント",description:"自分のアカウントを作成し、別の端末でも同じアカウントで使えるようになります。"},
  {id:"invite",label:"メンバーを招待",description:"招待リンクを送り、相手がグループに参加できるようになります。"},
  {id:"sync",label:"端末間の同期",description:"所属グループの予定とmemoryを、メンバーそれぞれの端末で見られるようになります。"},
  {id:"photo-backup",label:"写真のバックアップ",description:"memoryに登録した写真をバックアップできるようになります。"},
  {id:"restore",label:"機種変更時の復元",description:"新しい端末で同じアカウントにサインインすると、保存済みの記録と写真を復元できるようになります。"},
  {id:"apple-calendar",label:"Appleカレンダー",description:"選んだカレンダーから予定の時間枠を取り込み、グループで共有できるようになります。"},
  {id:"widget",label:"ウィジェット",description:"iPhoneのホーム画面で、今日の予定と次の記念日を確認できるようになります。"}
];
function plannedSettingsRows(...ids) {
  return ids.map(id=>{
    const item=plannedSettings.find(item=>item.id===id);
    return settingsRow("planned-"+item.id,item.label,"対応予定");
  }).join("");
}
function plannedSettingsContent(item) {
  modal(item.label,`<div class="form"><p class="meta">iOS版で対応予定</p><p>${esc(item.description)}</p></div>`);
}
function settingsContent() {
  const group = currentGroup();
  const [,fontName] = selectedFont();
  const theme = themes[state.themeIndex] ?? themes[0];
  const tags = palette.filter((_,i)=>tagName(i)).length;
  return `<h1 class="settings-title">設定</h1><div class="settings-list">
    <section aria-labelledby="settings-appearance"><h3 id="settings-appearance">外観</h3><div class="settings-card">
      ${settingsRow("icon-settings","アプリアイコン",'<img src="'+document.querySelector("#app-icon").href+'" alt="" width="22" height="22">')}
      ${settingsRow("font-settings","フォント",fontName)}
      ${plannedSettingsRows("widget")}
      ${settingsRow("theme-settings","カラーテーマ",`<i class="dot" style="--color:${theme[state.darkMode?2:1]}"></i>${theme[0]}`)}
      <label class="settings-row"><span>ダークモード</span><span class="settings-value">${state.darkMode?"オン":"オフ"}<input type="checkbox" data-setting="dark" ${state.darkMode?"checked":""}></span></label>
    </div><p class="error" role="alert"></p></section>
    <section aria-labelledby="settings-memory"><h3 id="settings-memory">memory</h3><div class="settings-card">
      ${settingsRow("memory-layout-settings","表示レイアウト",state.memoryLayout==="compact"?"コンパクト一覧":"左右交互")}
      ${plannedSettingsRows("photo-backup","restore")}
    </div></section>
    <section aria-labelledby="settings-calendar"><h3 id="settings-calendar">カレンダー</h3><div class="settings-card">
      ${settingsRow("milestone-settings","記念日・誕生日",groupMilestones().length+"件")}
      ${settingsRow("holiday-settings","休日の色",state.holidayTheme?"テーマカラー":"土曜は青・日祝は赤")}
      ${settingsRow("tag-settings","予定のタグ",`${tags} / 12`)}
      ${settingsRow("integration-settings","外部カレンダー連携","未接続")}
    </div></section>
    <section aria-labelledby="settings-groups"><h3 id="settings-groups">グループ</h3><div class="settings-card">
      ${settingsRow("group-settings","グループ管理",`${group.members.length}人`)}
      ${plannedSettingsRows("account","invite","sync")}
    </div></section>
    <section aria-labelledby="settings-support"><h3 id="settings-support">サポート・アプリ情報</h3><div class="settings-card">
      ${supportPages.map(({id,title})=>settingsRow("support-"+id,title,id==="sales"?"販売前の下書き":"")).join("")}
    </div></section>
    <p class="meta">予定・記録・設定はこのブラウザに保存されます。</p>
  </div>`;
}
function groupSettings() {
  const group = currentGroup();
  modal("グループ管理",`<div class="settings-section">
    ${state.groups.length>1?`<form class="form group-picker" data-form="switch-group"><label>表示するグループ<select name="group">${options(state.groups,group.id)}</select></label>${errorLine}<div><button class="outline">切り替える</button></div></form>`:""}
    <form class="form" data-form="rename-group" data-id="${group.id}"><label>グループ名<input name="name" required maxlength="40" value="${esc(group.name)}"></label>${errorLine}<div><button class="outline">名前を保存</button></div></form></div>
    <div class="settings-section"><div class="section-head"><h3>メンバー</h3>${btn("new-member","＋ 追加","","outline")}</div>
    ${group.members.map(member=>`<div class="row person"><span class="meta">${avatar(member)}${esc(person(member).name)}</span>${btn("edit-member","編集",member)}</div>`).join("")}
    <p class="quiet">このブラウザ内でメンバーを追加できます。招待と端末間共有は今後対応します。</p>
    </div>
    `);
}
const supportEmail = "hamaya.ara@gmail.com";
const supportTemplate = [
  "■ 種別（ご意見・ご要望／不具合）",
  "",
  "■ 内容",
  "",
  "■ 不具合の場合：発生した画面・操作手順・表示された内容",
  "",
  "■ 使用端末・OS・ブラウザ（分かる範囲）",
  ""
].join("\r\n");
const supportLink = `<a href="mailto:${supportEmail}?subject=${encodeURIComponent("【hour】ご意見・ご要望")}&amp;body=${encodeURIComponent(supportTemplate)}">${supportEmail}</a>`;
const subscriptionHelp = '<a href="https://support.apple.com/ja-jp/118428" target="_blank" rel="noopener">解約方法</a>';
const refundHelp = '<a href="https://support.apple.com/ja-jp/118223" target="_blank" rel="noopener">返金の申請方法</a>';
const supportPages = [
  {id:"feedback",title:"ご意見・ご要望",body:()=>`
    <p>アドレスをタップすると、端末で設定されているメールアプリが開き、宛先・件名・本文の入力項目が入ります。</p>
    <p>${supportLink}</p>
    <p>本文に必要な情報を記入して送信してください。</p>`},
  {id:"terms",title:"利用規約",body:()=>`
    <p class="meta">2026/12/12 改訂案 · 現在の無料Web版</p>
    <h3>1. 適用範囲とサービス内容</h3><p>本規約案は、予定と記録を整理するサービス「hour」の無料Web版を対象とします。本版は入力内容をブラウザに保存します。hourのアカウント登録、端末間共有、自動バックアップ、課金は提供していません。</p>
    <h3>2. 利用環境と記録</h3><p>対応するブラウザと通信環境は利用者が用意します。予定、写真、文章、設定は、利用したブラウザのサイトデータを削除したり、ブラウザ側でデータが消去されたりすると失われることがあります。</p>
    <h3>3. 登録する内容の権利</h3><p>写真や文章の著作権は、利用者その他の権利者に帰属します。利用者は、自分が利用できる権利を有する内容を登録し、第三者の写真や個人情報には必要な同意を得てください。</p>
    <h3>4. 禁止事項</h3><p>法令に違反する利用、第三者の権利やプライバシーの侵害、他人へのなりすまし、不正アクセス、サービス提供を妨げる行為を禁止します。</p>
    <h3>5. 機能の変更・停止と責任</h3><p>保守、障害対応、法令への対応などのため、機能を変更または停止する場合があります。重要な変更は、緊急時を除き事前にアプリ内等で案内します。損害に関する責任は適用される法令に従います。</p>
    <h3>6. 規約の変更</h3><p>規約を変更する場合は、適用される法令に従い、変更内容と適用日をアプリ内等で案内します。個別の同意が必要な場合は、同意を取得します。</p>
    <h3>7. 準拠法・問い合わせ</h3><p>本規約には日本法を適用します。紛争については法令が定める管轄に従います。お問い合わせは ${supportLink} をご利用ください。</p>`},
  {id:"privacy",title:"プライバシーポリシー",body:()=>`
    <p class="meta">2026/12/12 改訂案 · 現在の無料Web版</p>
    <h3>1. 適用範囲と問い合わせ窓口</h3><p>このポリシー案は、無料Web版のhourにおける情報の取り扱いを説明します。窓口は ${supportLink} です。正式版では運営者情報を確定します。</p>
    <h3>2. ブラウザ内に保存する情報</h3><p>予定、記録、写真、グループ・メンバー情報、設定は、入力内容の表示・編集のため、利用者のブラウザ内のIndexedDBに保存します。これらをhourのサーバーに保存したり、別の端末と同期したりする機能はありません。予定や記録はアプリ内から削除でき、サイトデータを消去すると端末内の保存情報を削除できます。</p>
    <h3>3. 外部サービスへの通信</h3><ul>
      <li>施設や住所を検索すると、候補を取得するために入力した検索語がPhoton（Komoot）に送られます。</li>
      <li>予定詳細で「Google マップで開く」を選ぶと、登録した場所の緯度・経度を含むリンクでGoogle Mapsを開きます。</li>
      <li>書体を表示するため、ブラウザがGoogle Fontsに接続します。</li>
      <li>サイトへのアクセスには、ホスティングとアクセス制御を提供するChatGPT Sitesが使われます。アクセス時やログイン時に同サービスが処理する情報には、サービス提供者のプライバシーポリシーが適用されます。</li>
    </ul><p>外部サービスへの接続では、IPアドレス等の通信情報が接続先に伝わることがあります。各サービスによる取り扱いは、それぞれの提供者のポリシーをご確認ください。</p>
    <h3>4. 問い合わせで受け取る情報</h3><p>メールで受け取った氏名、メールアドレス、本文や任意の添付は、問い合わせへの回答と不具合の調査に使用します。メールの受信・返信にはGmailを使用します。対応のために必要な期間、または法令上保存が必要な期間に限って保持します。</p>
    <h3>5. 第三者への提供と安全管理</h3><p>運営者が取得した個人データの第三者提供は、本人の同意がある場合や法令に基づく場合など、法令で認められる範囲で行います。個人データを取り扱う際は、漏えい、滅失その他の事故を防ぐため、法令に従い必要かつ適切な措置を講じます。</p>
    <h3>6. 開示・訂正・利用停止等の請求</h3><p>運営者が保有する個人データの開示、訂正、利用停止、消去等の請求や相談は、問い合わせ窓口へご連絡ください。本人または代理人であることを必要な範囲で確認し、法令に従って対応します。</p>
    <h3>7. 改訂</h3><p>情報の取り扱いに重要な変更があるときは、変更内容と適用日をアプリ内等で案内します。法令上同意が必要な場合は、事前に同意を取得します。</p>`},
  {id:"sales",title:"特定商取引法に基づく表記",body:()=>`
    <p class="meta">販売開始前の下書き · 現在のWeb版では課金を提供していません</p>
    <dl class="sales-details">
      <dt>販売事業者・責任者</dt><dd>販売開始前に確定</dd>
      <dt>所在地・電話番号</dt><dd>販売開始前に確定</dd>
      <dt>お問い合わせ</dt><dd>${supportLink}</dd>
      <dt>販売価格・追加費用</dt><dd>月額・年額ともに未定。販売開始前に確定</dd>
      <dt>支払方法・支払時期</dt><dd>App Storeの決済を予定。購入時と自動更新時の条件は販売開始前に確定</dd>
      <dt>提供時期・対象機能</dt><dd>販売開始前に確定</dd>
      <dt>更新・解約・返金</dt><dd>自動更新を予定。正式な提供条件は販売開始前に確定。${subscriptionHelp} ／ ${refundHelp}</dd>
    </dl>`},
  {id:"licenses",title:"ライセンス・クレジット",body:()=>`
    <p>使用しているフォントのライセンスと、場所検索サービス・地図データの出典を掲載しています。</p>
    <h3>フォント</h3><ul>${fonts.map(([family,name])=>{
      const kosugi = family==="Kosugi Maru";
      const url = kosugi?"https://github.com/googlefonts/kosugi-maru/blob/main/LICENSE.txt"
        : "https://github.com/google/fonts/blob/main/ofl/"+family.toLowerCase().replaceAll(" ","")+"/OFL.txt";
      return `<li>${name} · <a href="${url}" target="_blank" rel="noopener">${kosugi?"Apache License 2.0":"SIL Open Font License 1.1"}</a></li>`;
    }).join("")}</ul>
    <h3>場所検索</h3><p><a href="https://github.com/komoot/photon" target="_blank" rel="noopener">Photon</a>を検索サービスとして利用しています。地図データの出典は <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noopener">© OpenStreetMap contributors</a> です。</p>`}
];
function integrationSettings() {
  modal("外部カレンダー連携",`<p class="quiet">未接続</p><div class="settings-card">${plannedSettingsRows("apple-calendar")}</div><ul class="settings-section">${integrations.map(([name,description,url])=>`<li><strong>${name}</strong><br>${description} <a href="${url}" target="_blank" rel="noopener">公式情報</a></li>`).join("")}</ul>`);
}
function memberProfiles(member) {
  const members = currentGroup().members;
  if (member && !members.includes(member)) return;
  modal(member?"メンバー情報":"グループのメンバー",`<div class="member-profiles">${(member?[member]:members).map(key=>`<div class="row"><div class="meta">${avatar(key)}<strong>${esc(person(key).name)}</strong></div></div>`).join("")}</div>`);
}
function memberForm(member) {
  const available = state.members.filter(item=>!currentGroup().members.includes(item.id));
  modal(member?"メンバーを編集":"メンバーを追加",`
    ${!member && available.length?`<form class="form settings-section" data-form="attach"><label>既存のメンバー<select name="member">${options(available)}</select></label>${errorLine}<div><button class="outline">このグループに追加</button></div></form>`:""}
    <form class="form" data-form="member" data-id="${member?.id??""}"><label>名前<input name="name" required maxlength="32" value="${esc(member?.name)}"></label>
    <div class="fields"><label>アイコン（文字や絵文字）<input name="icon" maxlength="12" value="${esc(member?.icon)}" placeholder="例：☀"></label>
    <label>メンバーカラー（このグループ内）<input type="color" name="color" value="${member?color(member.id):colors[state.members.length%colors.length]}"></label></div>${errorLine}<div><button class="primary">保存</button></div></form>`);
}
function eventDetail(row,occurrence=row.date) {
  const finish = shift(occurrence,dayNumber(row.endDate||row.date)-dayNumber(row.date));
  const date = dateText(occurrence)+(finish!==occurrence?" – "+dateText(finish):"");
  const place = !hidden(row) && row.place;
  const coordinates = place && Number.isFinite(place.lat) && Number.isFinite(place.lon);
  const map = coordinates ? "https://www.google.com/maps/search/?api=1&query="+encodeURIComponent(place.lat+","+place.lon) : "";
  modal(esc(title(row)),`<div class="form"><p>${date}${row.allDay?"":" · "+row.start+"–"+row.end}</p><p class="meta">${avatar(row.member)}${esc(person(row.member).name)}</p>
    ${place?`<div><strong>場所 · ${esc(place.name)}</strong><p>${esc(place.address)}</p>${map?`<a href="${map}">Google マップで開く</a>`:""}</div>`:""}
    ${!hidden(row)&&palette[row.tag]&&tagName(row.tag)?`<p><i class="dot" style="--color:${tagColor(row.tag)}"></i>${esc(tagLabel(row.tag))}</p>`:""}
    ${!hidden(row)&&row.repeat?.kind!=="0"&&row.repeat?`<p>繰り返し · ${row.repeat.kind==="6"?row.repeat.interval+row.repeat.unit+"ごと":repeats[Number(row.repeat.kind)]?.name}</p>`:""}
    ${!hidden(row)&&row.note?`<p class="preline">${esc(row.note)}</p>`:""}${owner(row)?`<div>${btn("edit-event",row.repeat&&row.repeat.kind!=="0"?"シリーズを編集":"編集",row.id,"primary")}</div>`:""}</div>`);
}
function slotAt(position, height) {
  const start = Math.min(1410,Math.max(0,Math.floor(position/height*48)*30));
  return {start:pad(Math.floor(start/60))+":"+pad(start%60)};
}

let gridPress;
main.addEventListener("pointerdown",event=>{
  gridPress = null;
  const lane = event.target.closest(".lane[data-date]");
  if (!lane || viewer!=="me" || event.target.closest("button") || !event.isPrimary || event.button!==0) return;
  gridPress = {id:event.pointerId,lane,x:event.clientX,y:event.clientY,top:lane.getBoundingClientRect().top};
});
main.addEventListener("pointermove",event=>{
  if (gridPress?.id===event.pointerId && Math.hypot(event.clientX-gridPress.x,event.clientY-gridPress.y)>8) gridPress=null;
});
main.addEventListener("pointercancel",event=>{
  if (gridPress?.id===event.pointerId) gridPress=null;
});
main.addEventListener("click",event=>{
  const press = gridPress;
  gridPress=null;
  if (!press || event.target!==press.lane || page!=="calendar" || mode==="month" || viewer!=="me") return;
  const bounds = press.lane.getBoundingClientRect();
  if (Math.abs(bounds.top-press.top)>2 || Math.hypot(event.clientX-press.x,event.clientY-press.y)>8) return;
  quickEventForm({...slotAt(event.clientY-bounds.top,bounds.height),date:press.lane.dataset.date});
});

let photoPress;
const longPressedPhotos = new WeakSet();
function clearPhotoPress() {
  if (!photoPress) return;
  clearTimeout(photoPress.timer);
  photoPress = null;
}
function zoomMemoryPhoto(button) {
  const photo = button.querySelector("img");
  modal("思い出の写真",`<img class="memory-photo-full" src="${esc(photo.currentSrc||photo.src)}" alt="思い出の写真">`);
}
main.addEventListener("pointerdown",event=>{
  const photo = event.target.closest(".memory-photo");
  if (!photo || !event.isPrimary || event.button!==0) return;
  clearPhotoPress();
  longPressedPhotos.delete(photo);
  photoPress = {id:event.pointerId,x:event.clientX,y:event.clientY,timer:setTimeout(()=>{
    photoPress=null;
    if (!photo.isConnected) return;
    longPressedPhotos.add(photo);
    zoomMemoryPhoto(photo);
  },500)};
});
main.addEventListener("pointermove",event=>{
  if (photoPress?.id===event.pointerId && Math.hypot(event.clientX-photoPress.x,event.clientY-photoPress.y)>10) clearPhotoPress();
});
for (const type of ["pointerup","pointercancel"]) {
  document.addEventListener(type,event=>{if (photoPress?.id===event.pointerId) clearPhotoPress();});
}
main.addEventListener("contextmenu",event=>{
  if (event.target.closest(".memory-photo")) event.preventDefault();
});

document.addEventListener("click",event=>{
  const button = event.target.closest("button[data-action]");
  if (!button || !state) return;
  const {action,id:key} = button.dataset;
  const row = state.events.find(item=>item.id===key);
  const post = state.posts.find(item=>item.id===key);
  if (action.startsWith("planned-")) {
    const item=plannedSettings.find(item=>"planned-"+item.id===action);
    if (item) plannedSettingsContent(item);
    return;
  }
  const supportPage = supportPages.find(item=>"support-"+item.id===action);
  if (supportPage) {
    modal(supportPage.title,`<article class="support-content">${supportPage.body()}</article>`);
    return;
  }
  switch(action) {
    case "calendar": case "timeline": page=action; render(); window.scrollTo(0,0); break;
    case "mode": mode=key; render(); break;
    case "day": selected=key; render(); main.querySelector(`[data-action="day"][data-id="${key}"]`)?.focus(); break;
    case "open-picker":
      pickerDate=timelineDate??today();
      pickerMonth=pickerDate;
      datePicker();
      break;
    case "picker-month":
      pickerMonth=moveMonth(pickerMonth,Number(key));
      pickerDate=null;
      datePicker(action,key);
      break;
    case "pick-date":
      pickerDate=pickerMonth=key;
      datePicker(action,key);
      break;
    case "jump-date":
      timelineDate=key;
      dialog.close();
      render(); window.scrollTo(0,0);
      main.querySelector('[data-action="open-picker"]').focus({preventScroll:true});
      break;
    case "latest":
      timelineDate=null; render(); window.scrollTo(0,0);
      main.querySelector('[data-action="open-picker"]').focus({preventScroll:true});
      break;
    case "open-year": {
      const year=Number(button.form?.elements.year?.value ?? key);
      if (Number.isInteger(year) && year>=1000 && year<=9999) yearOverview(year);
      else button.form?.elements.year?.reportValidity();
      break;
    }
    case "year-month": goToMonth(key); break;
    case "month-jump": {
      const date = fromKey(selected);
      const months = Array.from({length:12}, (_, i) => ({id:i+1,name:(i+1)+"月"}));
      modal("年月を選ぶ",`<form class="form" data-form="month-jump"><label>年<input name="year" type="number" inputmode="numeric" min="1000" max="9999" required value="${date.getFullYear()}"></label><label>月<select name="month">${options(months,date.getMonth()+1)}</select></label>${errorLine}<div class="row">${btn("open-year","年間一覧",date.getFullYear(),"outline")}<button class="primary">移動</button></div></form>`);
      break;
    }
    case "move": {
      const amount = Number(key);
      if (mode==="month") {
        const day = fromKey(selected);
        day.setDate(1);
        day.setMonth(day.getMonth()+amount);
        selected = dayKey(day);
      } else selected = shift(selected,amount*(mode==="week"?7:1));
      render();
      break;
    }
    case "close": dialog.close(); break;
    case "settings": settings(); break;
    case "icon-settings": appIconSettings(); break;
    case "reset-icon": {
      const form = button.form;
      for (const [key] of iconFields) form.elements[key].value = defaultIconColors[key];
      updateIconPreview(form);
      break;
    }
    case "memory-layout-settings": memoryLayoutSettings(); break;
    case "font-settings": appearanceSettings("font"); break;
    case "theme-settings": appearanceSettings("theme"); break;
    case "group-settings": groupSettings(); break;
    case "integration-settings": integrationSettings(); break;
    case "tag-color-open": {
      const form=button.form;
      const picker=form.querySelector(".tag-color-picker");
      const previous=form.querySelector('[data-action="tag-color-open"][aria-expanded="true"]');
      if (previous) previous.setAttribute("aria-expanded","false");
      if (previous===button) {
        picker.hidden=true;
        break;
      }
      const active=form.elements["tag-color-"+key].value;
      picker.dataset.tag=key;
      picker.setAttribute("aria-label","タグ "+(Number(key)+1)+" の色を選ぶ");
      picker.innerHTML=tagColorGroups.map(({name,colors})=>`<div class="tag-palette-group" role="group" aria-label="${name}">
        <span>${name}</span><div class="tag-palette-colors">${colors.map((value,i)=>`<button type="button" class="tag-swatch" data-action="tag-color-select" data-id="${value}" aria-label="${name}・${tagColorNames[i]}" aria-pressed="${value===active}" style="--swatch:${value}"></button>`).join("")}</div></div>`).join("");
      const grid=form.querySelector(".tag-grid");
      const lastInRow=grid.querySelectorAll(".tag-setting")[Math.floor(Number(key)/2)*2+1];
      lastInRow.after(picker);
      picker.hidden=false;
      button.setAttribute("aria-expanded","true");
      (picker.querySelector('[aria-pressed="true"]')??picker.querySelector("button"))?.focus();
      break;
    }
    case "tag-color-select": {
      const picker=button.closest(".tag-color-picker");
      const form=button.form;
      const index=picker.dataset.tag;
      const trigger=form.querySelector('[data-action="tag-color-open"][data-id="'+index+'"]');
      if (!trigger || !tagColors.includes(key)) break;
      form.elements["tag-color-"+index].value=key;
      trigger.style.setProperty("--swatch",key);
      trigger.setAttribute("aria-expanded","false");
      picker.hidden=true;
      trigger.focus();
      break;
    }
    case "tag-settings":
      modal("予定のタグ",`<form class="form" data-form="tags"><div class="tag-grid">${palette.map((_,i)=>`<div class="tag-setting"><input type="hidden" name="tag-color-${i}" value="${tagColor(i)}"><button type="button" class="tag-swatch" data-action="tag-color-open" data-id="${i}" aria-label="タグ ${i+1} の色を変更" aria-controls="tag-color-picker" aria-expanded="false" style="--swatch:${tagColor(i)}"></button><input class="tag-icon-input" name="tag-icon-${i}" aria-label="色 ${i+1} の絵文字" maxlength="32" placeholder="☺" value="${esc(tagIcon(i))}"><input name="tag-${i}" aria-label="色 ${i+1} の名前" maxlength="24" placeholder="色 ${i+1}" value="${esc(tagName(i))}"></div>`).join("")}<div id="tag-color-picker" class="tag-color-picker" role="group" hidden></div></div>${errorLine}<button class="primary">保存</button></form>`);
      break;
    case "milestone-settings": milestoneSettings(); break;
    case "milestone-add": milestoneForm(); break;
    case "milestone-edit": {
      const milestone = groupMilestones().find(item=>item.id===key);
      if (milestone) milestoneForm(milestone);
      break;
    }
    case "milestone-remove":
      modal("記念日・誕生日を削除",`<form class="form" data-form="milestone-remove" data-id="${esc(key)}"><p>この項目を削除しますか？</p>${errorLine}<div class="row">${btn("milestone-edit","戻る",key,"outline")}<button class="danger outline">削除する</button></div></form>`);
      break;
    case "holiday-settings": holidaySettings(); break;
    case "place-toggle": {
      const search=dialog.querySelector(".place-search");
      search.hidden=!search.hidden;
      button.setAttribute("aria-expanded",String(!search.hidden));
      if (!search.hidden) search.querySelector('input[type="search"]').focus();
      break;
    }
    case "quick-detail": {
      const form=button.form;
      const slot={date:form.dataset.date,start:form.dataset.start||"09:00"};
      const input=form.elements.quickEvent.value.trim();
      let draft={tag:form.elements.tag?.value??""};
      if (input) {
        try { draft=quickDraft(form); }
        catch { draft.title=input.slice(0,100); }
      }
      eventForm(undefined,slot,draft);
      break;
    }
    case "time-edit": openTimeEditor(button.form,key); break;
    case "time-confirm": confirmEventTime(button.form); break;
    case "time-cancel": closeTimeEditor(button.form)?.focus(); break;
    case "place-clear": applyPlace(null); break;
    case "place-search": searchPlaces(); break;
    case "place-select": if (placeResults[key]) applyPlace(placeResults[key]); break;
    case "new-group":
      modal("グループを作成",`<form class="form" data-form="group"><label>グループ名<input name="name" required maxlength="40"></label>${errorLine}<div><button class="primary">作成</button></div></form>`);
      break;
    case "new-member": memberForm(); break;
    case "edit-member": memberForm(person(key)); break;
    case "reset-viewer": viewer="me"; render(); break;
    case "new-event": if (viewer==="me") quickEventForm(); break;
    case "edit-event": if (row && owner(row) && viewer==="me") eventForm(row); break;
    case "event-detail": if (row) eventDetail(row,button.dataset.occurrence); break;
    case "new-post": if (viewer==="me") postForm(); break;
    case "clear-post-photo": {
      const input = button.form.elements.photo;
      input.value = "";
      input.dispatchEvent(new Event("change",{bubbles:true}));
      break;
    }
    case "read-post": if (post && post.group===currentGroup().id) memoryDetail(post); break;
    case "edit-post": if (post && owner(post) && viewer==="me") postForm(post); break;
    case "memory-photo":
      if (longPressedPhotos.delete(button)) break;
      if (post && post.group===currentGroup().id) memoryDetail(post);
      break;
    case "member-profile": memberProfiles(key); break;
    case "member-profiles": memberProfiles(); break;
    case "confirm-event": case "confirm-post":
      modal("削除しますか？",`<form class="form" data-form="${action}" data-id="${key}"><p>${row?.repeat&&row.repeat.kind!=="0"?"シリーズのすべての予定を削除します。":"削除した内容は元に戻せません。"}</p>${errorLine}<div class="row">${btn(action==="confirm-event"?"edit-event":"edit-post","戻る",key,"outline")}<button class="danger outline">削除する</button></div></form>`);
      break;
  }
});
function put(list,row) {
  const index = list.findIndex(item=>item.id===row.id);
  if (index<0) list.push(row);
  else list[index]=row;
}
document.addEventListener("submit",async event=>{
  const form = event.target;
  const type = form.dataset.form;
  if (!type) return;
  event.preventDefault();
  const submit = form.querySelector("button:not([type=button])");
  if (submit.disabled) return;
  submit.disabled=true;
  const error = form.querySelector(".error");
  error.textContent="";
  const data = new FormData(form);
  const get = key => String(data.get(key)??"").trim();
  const key = form.dataset.id || id();
  const group = currentGroup().id;
  const name = get("name");
  try {
    switch(type) {
      case "milestone": {
        const date = get("date");
        if (!name || !/^\d{4}-\d{2}-\d{2}$/.test(date) || !Number.isFinite(dayNumber(date))) throw new Error("名前と日付を入力してください。");
        const kind = get("kind")==="birthday"?"birthday":"anniversary";
        await update(next=>{
          const list = next.milestones ??= [];
          if (form.dataset.id && !list.some(item=>item.id===key&&item.group===group)) throw new Error("この項目は編集できません。");
          put(list,{id:key,group,kind,name,date,annual:data.has("annual"),count:get("count")==="months"?"months":"days"});
        });
        render(); milestoneSettings(); return;
      }
      case "milestone-remove":
        await update(next=>{next.milestones=(next.milestones??[]).filter(item=>item.id!==key||item.group!==group);});
        render(); milestoneSettings(); return;
      case "app-icon":
        await update(next=>{
          next.iconColors = Object.fromEntries(iconFields.map(([key])=>[key,get(key)]));
        });
        settings(); return;
      case "memory-layout":
        await update(next=>{next.memoryLayout=get("layout")==="compact"?"compact":"alternate";});
        settings(); return;
      case "appearance":
        await update(next=>{
          if (data.has("accent")) next.themeIndex=Number(get("accent"));
          if (data.has("font") && fonts.some(([family])=>family===get("font"))) next.font=get("font");
        });
        settings(); return;
      case "tags": {
        const icons=palette.map((_,i)=>get("tag-icon-"+i));
        const invalid=icons.findIndex(icon=>!isTagIcon(icon));
        if (invalid!==-1) {
          form.elements["tag-icon-"+invalid].focus();
          throw new Error("色 "+(invalid+1)+" のアイコンは、絵文字を1つ入力してください。");
        }
        await update(next=>{
          next.tags=palette.map((_,i)=>get("tag-"+i));
          next.tagIcons=icons;
          next.tagColors=palette.map((fallback,i)=>{
            const chosen=get("tag-color-"+i);
            return tagColors.includes(chosen)?chosen:tagColor(i)??fallback;
          });
        });
        settings(); return;
      }
      case "holiday-color":
        await update(next=>{next.holidayTheme=get("theme")==="1";});
        settings(); return;
      case "quick-event":
      case "event": {
        if (type==="quick-event") {
          const draft=quickDraft(form);
          for (const field of ["title","date","endDate","start","end"]) data.set(field,draft[field]);
          if (draft.allDay) data.set("allDay","on");
          if (draft.place) data.set("place",JSON.stringify(draft.place));
          data.set("repeat","0");
          data.set("unit","週");
        }
        if (form.querySelector(".time-editor")) throw new Error("時刻を確定してから保存してください。");
        const allDay = data.has("allDay");
        const kind = get("repeat");
        const interval = Number(get("interval"));
        const row = {id:key,member:"me",title:get("title"),date:get("date"),endDate:get("endDate"),
          allDay,start:allDay?"00:00":get("start"),end:allDay?"24:00":get("end"),
          repeat:{kind,interval:kind==="6"?interval:1,unit:get("unit")},tag:get("tag"),
          place:get("place")?JSON.parse(get("place")):null,note:get("note"),groups:[group],visibility:data.has("details")?"detail":"busy"};
        if (!row.title) throw new Error("予定名を入力してください。");
        if (row.endDate<row.date || (!allDay && row.endDate===row.date && row.end<=row.start)) throw new Error("終了は開始より後にしてください。");
        if (kind==="6" && (!Number.isInteger(interval) || interval<1 || interval>999)) throw new Error("間隔は1〜999の整数で入力してください。");
        await update(next=>{
          const old = next.events.find(item=>item.id===key);
          if (old && (old.groups.length || !data.has("details"))) row.groups=old.groups;
          put(next.events,row);
        });
        selected=row.date; page="calendar";
        break;
      }
      case "post": {
        const old = state.posts.find(item=>item.id===key);
        const file = data.get("photo");
        if (file?.size>15*1024*1024) throw new Error("15 MB以下の写真を選択してください。");
        if (file?.size && !file.type.startsWith("image/")) throw new Error("画像ファイルを選択してください。");
        if (form.dataset.id && !old) throw new Error("この記録は削除されています。");
        const row = {id:key,member:"me",group:old?.group??group,date:get("date"),created:new Date().toISOString(),text:get("text"),photo:file};
        const confirmation = data.has("replacePhoto") ? form.dataset.photoReplacement : "";
        await update(next=>{
          if (form.dataset.id && !next.posts.some(item=>item.id===key)) throw new Error("この記録は削除されています。");
          saveMemoryRecord(next.posts,row,Boolean(file?.size),data.has("removePhoto"),confirmation);
        });
        page="timeline";
        timelineDate=row.date===today()?null:row.date;
        window.scrollTo(0,0);
        break;
      }
      case "group": case "rename-group":
        if (!name) throw new Error("グループ名を入力してください。");
        await update(next=>{
          if (type==="group") {
            next.groups.push({id:key,name,members:["me"]});
            next.group=key;
          } else next.groups.find(g=>g.id===key).name=name;
        });
        if (type==="group") { viewer="me"; timelineDate=null; }
        render(); groupSettings(); toast("保存しました"); return;
      case "member": case "attach":
        if (type==="member" && !name) throw new Error("名前を入力してください。");
        await update(next=>{
          const target = next.groups.find(g=>g.id===group);
          const member = type==="attach"?get("member"):key;
          if (type==="member") {
            const assigned=get("color");
            if (!isMemberColor(assigned)) throw new Error("メンバーカラーを選んでください。");
            const existing=next.members.find(item=>item.id===key);
            put(next.members,{...existing,id:key,name,icon:get("icon")||Array.from(name)[0],color:existing?.color??assigned});
            (target.memberColors ??= {})[key]=assigned;
          }
          if (!target.members.includes(member)) target.members.push(member);
        });
        render(); groupSettings(); toast("保存しました"); return;
      case "switch-group":
        await update(next=>{next.group=get("group");});
        if (!currentGroup().members.includes(viewer)) viewer="me";
        timelineDate=null;
        dialog.close(); render(); window.scrollTo(0,0);
        return;
      case "month-jump": {
        const year = Number(get("year"));
        const month = Number(get("month"));
        if (!Number.isInteger(year) || year<1000 || year>9999 || !Number.isInteger(month) || month<1 || month>12) throw new Error("有効な年月を選んでください。");
        goToMonth(dayKey(new Date(year,month-1,1)));
        return;
      }
      case "confirm-event": await update(next=>{next.events=next.events.filter(row=>row.id!==key);}); break;
      case "confirm-post": await update(next=>{next.posts=next.posts.filter(row=>row.id!==key);}); break;
    }
    dialog.close();
    render();
    toast(type.startsWith("confirm")?"削除しました":"保存しました");
  } catch (err) {
    if (err.photoReplacement) {
      form.dataset.photoReplacement=err.photoReplacement;
      form.elements.replacePhoto.checked=false;
      form.querySelector("[data-photo-replace]").hidden=false;
      form.elements.replacePhoto.focus();
    }
    error.textContent=err.message || "保存できませんでした。";
  }
  finally { submit.disabled=false; }
});
load().then(value=>{state=value;render();}).catch(()=>{
  main.innerHTML='<h1>hour</h1><p class="quiet" role="alert">ブラウザのデータ保存領域を開けませんでした。保存を許可したブラウザで再読み込みしてください。</p>';
});
