const $=id=>document.getElementById(id)
const icons={
 receipt:'M5 3l3 2 4-2 4 2 3-2v18l-3-2-4 2-4-2-3 2z M9 9h6M9 13h4',
 wallet:'M20 8V6H5a2 2 0 0 1 0-4h12v4M3 4v14q0 2 2 2h15v-5M21 10h-5a2 2 0 0 0 0 5h5z',
 dollar:'M12 2v20M17 6H10a3 3 0 0 0 0 6h4a3 3 0 0 1 0 6H7',
 download:'M12 3v12m-5-5 5 5 5-5M4 15v5h16v-5'
}
document.querySelectorAll('i').forEach(i=>i.innerHTML='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round" aria-hidden="true"><path d="'+icons[i.dataset.icon]+'"/></svg>')
const money=n=>(n/100).toLocaleString('en-US',{style:'currency',currency:'USD'})
const date=(s,opts={year:'numeric',month:'short',day:'numeric'})=>new Date(s+'T12:00:00').toLocaleDateString('en-US',opts)
const sum=(a,k)=>a.reduce((s,r)=>s+r[k],0)
const group=(a,key)=>{
 const m=new Map()
 for(const r of a){const k=key(r); if(!m.has(k))m.set(k,[]);m.get(k).push(r)}
 return [...m]
}
const distinct=(a,key)=>[...new Set(a.map(key))].sort()
const store=r=>r.store+', '+r.state
// Group for reporting only. Keep the original label on each receipt.
const normalize=s=>s.toLowerCase().replace(/[^a-z0-9]+/g,' ').trim()
const aliases=new Map()
function alias(name,...labels){
 for(const label of [name,...labels])aliases.set(normalize(label),name)
}
alias('Milk','Whole Milk','Organic Milk','Organic Whole Milk','Whole Ultra Pasteurized Milk',
 'Whole Ultra Pasteurised Milk','Whole Ult Psi','Whole Ult Pst','Whole Ulv Pst','Whole Ult Pst Milk','Whole Mlk')
alias('Oat Milk','Organic Oat Milk','Original Oat Milk','Regular Oat Milk','Plain Oat Drink',
 'Oat Drink','Extra Creamy Oat Drink','Xtra Crmy Oat','Orig Oat Yeah')
alias('Almond Milk','Silk Almond Milk','Silk Almnd Mlk')
alias('Soy Milk','Silk Soy Milk','Silk Soymilk','Soymilk')
alias('Cilantro','Cilaniro')
alias('Organic Strawberries','Org Strwbrry','Orgnc Strwberry')
alias('Roma Tomatoes','J0matoes Roma')
alias('Green Seedless Grapes','Green Sdlss','Lg Grn Sdls')
alias('Organic Green Grapes','Org Green Grapes')
alias('Red Grapes','Grape Red','Grape Red Seedls')
alias('Kiwi','Ripe Kiwi','Ripe Kiwi Clmshl')
alias('Limes Bag','Bag of Limes')
alias('Plantains','Bananas Plantain')
alias('GoGo Applesauce','Go Soi Applsce','Go Soz Applsce','Go Sqz Applsce')
alias('Large Non-GMO Eggs','Eggs Ig Non Gmo','Eggs Lg Non Gmo')
alias('Farmhouse Butter Bread','Farmhous Btr')
alias('King Hawaiian Rolls','King Haw Roll')
alias('Just Like Mozzarella Shreds','Jst Like Mozz')
alias('Thats It Bars','Thais It Bars 513k')
alias('Beef Chuck Roast','Bf Chk Rst Bncs')
const nameOf=r=>aliases.get(normalize(r.item))||r.item.trim().replace(/\s+/g,' ')
const product=r=>nameOf(r).toLowerCase()+' · '+r.unit
const escapeHtml=s=>s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('"','&quot;')
const picker=$('product'), menu=$('matches')
let catalog=[],selection='',active=-1
function indexProducts(){
 catalog=group(rows,product).map(([key,lines])=>{
  const first=lines[0],name=nameOf(first)
  const label=name+(first.unit==='each'?'':' · '+first.unit)
  const labels=distinct(lines,r=>r.item)
  return {key,name,label,lines,labels,visits:group(lines,r=>r.id).length,
    search:normalize([label,...labels].join(' '))}
 }).sort((a,b)=>a.label.localeCompare(b.label))
 if(!catalog.some(p=>p.key===selection))selection=''
 closeMenu()
}
function matching(query){
 const q=normalize(query)
 return catalog.filter(p=>q.split(' ').every(word=>p.search.includes(word)))
  .sort((a,b)=>Number(normalize(b.name)===q)-Number(normalize(a.name)===q)||b.visits-a.visits)
}
function closeMenu(){
 menu.hidden=true
 picker.setAttribute('aria-expanded','false')
 picker.removeAttribute('aria-activedescendant')
 picker.value=catalog.find(p=>p.key===selection)?.label||''
}
function choose(key){
 selection=key
 closeMenu()
 $('metric').selectedIndex=0
 renderPlot()
}
function highlight(i){
 const options=menu.querySelectorAll('[role=option]')
 active=i
 options.forEach((el,j)=>el.setAttribute('aria-selected',j===i))
 if(options[i]){
  picker.setAttribute('aria-activedescendant',options[i].id)
  options[i].scrollIntoView({block:'nearest'})
 }else picker.removeAttribute('aria-activedescendant')
}
function openMenu(query){
 menu.replaceChildren()
 const results=query.trim()?matching(query):[{key:'',label:'All items'},...catalog]
 for(const p of results){
  const option=document.createElement('div')
  option.id='match-'+menu.childElementCount
  option.setAttribute('role','option')
  option.dataset.key=p.key
  option.textContent=p.label
  if(p.visits){
   const count=document.createElement('small')
   count.textContent=p.visits+(p.visits===1?' visit':' visits')
   option.append(count)
  }
  menu.append(option)
 }
 if(!results.length)menu.textContent='No matching items'
 menu.hidden=false
 picker.setAttribute('aria-expanded','true')
 highlight(query?0:results.findIndex(p=>p.key===selection))
}
picker.onfocus=()=>picker.select()
picker.onclick=()=>{if(menu.hidden){picker.select();openMenu('')}}
picker.oninput=()=>{
 if(!picker.value){choose('');return}
 openMenu(picker.value)
}
picker.onblur=closeMenu
menu.onmousedown=e=>e.preventDefault()
menu.onclick=e=>{
 const option=e.target.closest('[role=option]')
 if(option)choose(option.dataset.key)
}
picker.onkeydown=e=>{
 if(e.key==='Escape'){e.preventDefault();closeMenu();picker.select()}
 if(e.key==='ArrowDown'||e.key==='ArrowUp'){
  e.preventDefault()
  if(menu.hidden){openMenu('');return}
  highlight(Math.max(0,Math.min(menu.childElementCount-1,active+(e.key==='ArrowDown'?1:-1))))
 }
 if(e.key==='Enter'&&!menu.hidden&&menu.children[active]){
  e.preventDefault()
  choose(menu.children[active].dataset.key)
  picker.select()
 }
}
const units=r=>r.unit==='lb'?'lb':r.unit==='each'?'each':'unspecified unit'
const options=(id,values,label=v=>v)=>{
 const el=$(id), prev=el.value
 el.length=1
 for(const v of values)el.add(new Option(label(v),v))
 el.value=values.includes(prev)?prev:''
}
let rows=[],bills=[],period='Yearly',tab='receipts'
data.sort((a,b)=>a.date.localeCompare(b.date)||a.id-b.id)
options('store',distinct(data,store))
function refresh(){
 const scoped=data.filter(r=>!$('store').value||store(r)===$('store').value)
 options('year',distinct(scoped,r=>r.date.slice(0,4)).reverse())
 const year=$('year').value
 $('month').hidden=!year
 options('month',year?distinct(scoped.filter(r=>r.date.startsWith(year)),r=>r.date.slice(0,7)):[],m=>date(m+'-01',{month:'long'}))
 const month=$('month').value
 $('day').hidden=!month
 options('day',month?distinct(scoped.filter(r=>r.date.startsWith(month)),r=>r.date):[],d=>date(d,{day:'numeric',month:'short'}))
 rows=scoped.filter(r=>r.date.startsWith($('day').value||month||year))
 bills=group(rows,r=>r.id)
 const dates=distinct(rows,r=>r.date)
 $('range').textContent=dates.length?date(dates[0])+(dates.length>1?' – '+date(dates.at(-1)):''):'No receipts imported'
 const spent=bills.reduce((s,[,a])=>s+a[0].total,0)
 $('spent').textContent=money(spent)
 $('count').textContent=bills.length
 $('average').textContent=money(bills.length?spent/bills.length:0)
 indexProducts()
 period=month?'Daily':year?'Monthly':'Yearly'
 renderPlot();categories();records()
}
for(const id of ['store','year','month','day'])$(id).onchange=refresh
for(const b of $('period').children)b.onclick=()=>{period=b.textContent;renderPlot()}
$('metric').onchange=renderPlot

function renderPlot(){
 const selected=selection, price=selected&&$('metric').selectedIndex===0
 const entry=catalog.find(p=>p.key===selected)
 const list=entry?entry.lines:rows
 const plot=$('plot')
 $('metric').hidden=!selected
 $('title').textContent=price?'Unit price history':selected?'Item spending':'Grocery bill history'
 for(const b of $('period').children){
  b.classList.toggle('active',b.textContent===period)
  b.setAttribute('aria-pressed',b.textContent===period)
 }
 plot.replaceChildren()
 if(!list.length){$('note').textContent='';return}
 const points=group(list,r=>r.date.slice(0,{Yearly:4,Monthly:7,Daily:10}[period])).map(([key,a])=>{
   const receipts=group(a,r=>r.id)
   const value=price?a.reduce((s,r)=>s+r.price*r.qty,0)/sum(a,'qty'):selected?sum(a,'net'):receipts.reduce((s,[,b])=>s+b[0].total,0)
   const label=key.length===4?key:key.length===7?date(key+'-01',{month:'short',year:'2-digit'}):date(key,{month:'short',day:'numeric',year:'2-digit'})
   return {value,label,visits:receipts.length}
 })
 $('note').textContent=(entry?entry.visits+(entry.visits===1?' visit. ':' visits. '):'')+(price?'Average per '+units(list[0])+' before discounts, weighted by quantity.':selected?'After discounts, excluding tax.':'Includes tax.')+' Only periods with purchases are shown.'
 const monthly=period==='Monthly'
 if(monthly)$('note').textContent=(selected?'Numbers show visits that included this item. ':'Numbers above points show visits. ')+$('note').textContent
 const w=monthly?Math.max(plot.clientWidth,80+28*(points.length-1)):plot.clientWidth
 plot.style.overflowX=w>plot.clientWidth?'auto':'visible'
 const top=monthly?30:16,h=plot.clientHeight,left=52,right=w-28,bottom=h-30
 const peak=Math.max(1,...points.map(p=>p.value))
 const scale=10**Math.floor(Math.log10(peak/4))
 const step=Math.max(1,Math.ceil(peak/4/scale)*scale)
 let svg='<svg width="'+w+'" height="100%" role="group" aria-label="History"><defs><linearGradient id="shade" x2="0" y2="1"><stop stop-color="#149d78" stop-opacity=".22"/><stop offset="1" stop-color="#149d78" stop-opacity=".015"/></linearGradient></defs>'
 for(let i=0;i<=4;i++){
   const y=bottom-(bottom-top)*i/4
   svg+='<path stroke="#dce7e3" stroke-dasharray="4 4" d="M'+left+' '+y+'H'+right+'"/><text x="'+(left-9)+'" y="'+(y+4)+'" text-anchor="end">$'+Number((step*i/100).toFixed(2))+'</text>'
 }
 const coords=points.map((p,i)=>[left+(right-left)*(points.length===1?.5:i/(points.length-1)),bottom-(bottom-top)*p.value/(4*step)])
 const path='M'+coords.join(' L')
 if(points.length>1)svg+='<path fill="url(#shade)" d="'+path+' V'+bottom+' H'+left+'Z"/><path fill="none" stroke="#098367" stroke-width="3" stroke-linejoin="round" d="'+path+'"/>'
 const stride=Math.max(1,Math.ceil((points.length-1)*(period==='Yearly'?48:95)/(right-left)))
 coords.forEach(([x,y],i)=>{
   const p=points[i]
   if(i===points.length-1||i%stride===0&&i<=points.length-1-stride)
    svg+='<text text-anchor="middle" x="'+Math.min(x,w-(period==='Daily'?40:24))+'" y="'+(bottom+23)+'">'+p.label+'</text>'
   const visits=monthly?' · '+p.visits+(p.visits===1?' visit':' visits'):''
   if(monthly)svg+='<text x="'+x+'" y="'+(y-12)+'" text-anchor="middle" style="font-weight:700;font-size:14px;fill:#07594b;stroke:white;stroke-width:4;paint-order:stroke;pointer-events:none">'+p.visits+'</text>'
   svg+='<g tabindex="0" aria-label="'+p.label+' '+money(p.value)+visits+'"><circle cx="'+x+'" cy="'+y+'" r="5" fill="#098367" stroke="white" stroke-width="2"/><circle cx="'+x+'" cy="'+y+'" r="12" opacity="0"/></g>'
 })
 plot.innerHTML=svg+'</svg><div class="tip" hidden></div>'
 const tip=plot.lastChild
 plot.querySelectorAll('g').forEach((g,i)=>{
   g.onfocus=g.onmouseenter=()=>{
     tip.textContent=g.getAttribute('aria-label');tip.hidden=false
     tip.style.left=Math.max(tip.offsetWidth/2,Math.min(w-tip.offsetWidth/2,coords[i][0]))+'px'
     tip.style.top=Math.max(tip.offsetHeight,coords[i][1]-10)+'px'
   }
   g.onblur=g.onmouseleave=()=>tip.hidden=true
 })
}
new ResizeObserver(renderPlot).observe($('plot'))

function categories(){
 const colors=['#08785e','#f3ae50','#8780d1','#55b9af','#e87d64','#7399ce','#bc7299','#7da452','#ae815d','#446177','#9b9fa9']
 const total=sum(rows,'net')
 let end=0,stops=[]
 const entries=group(rows,r=>r.category).map(([label,a])=>[label,sum(a,'net')]).sort((a,b)=>b[1]-a[1])
 const labels=entries.map(([name,n],i)=>{
  const pct=total?100*n/total:0,c=colors[i%colors.length]
  stops.push(c+' '+end+'% '+(end+pct)+'%')
  end+=pct
  return '<div class="legend"><span style="background:'+c+'"></span>'+name+'<b>'+money(n)+'</b><em>'+pct.toFixed(1)+'%</em></div>'
 })
 $('ring').style.background=total?'conic-gradient('+stops.join(',')+')':'#eee'
 $('ring').innerHTML='<div><b>'+money(total)+'</b>Before tax</div>'
 $('legend').innerHTML=labels.slice(0,4).join('')+(labels.length>4?'<details><summary>Show all '+labels.length+' categories</summary>'+labels.slice(4).join('')+'</details>':'')
}
const table=(head,body)=>'<table><thead><tr>'+head.map(v=>'<th>'+v+'</th>').join('')+'</tr></thead><tbody>'+body+'</tbody></table>'
const tr=cells=>'<tr>'+cells.map(v=>'<td>'+v+'</td>').join('')+'</tr>'
function records(){
 const show=tab==='items'
 $('query').hidden=!show
 for(const id of ['receipts','items']){
   $(id).classList.toggle('active',id===tab)
   $(id).setAttribute('aria-pressed',id===tab)
 }
 if(show){
  const items=matching($('query').value).sort((a,b)=>sum(b.lines,'net')-sum(a.lines,'net'))
  $('table').innerHTML=items.length?table(['Item ↗','Category','Receipts','Quantity','Spent before tax'],items.map(({key,name,lines:a,labels,visits})=>tr([
   '<button data-key="'+escapeHtml(key)+'" title="'+escapeHtml(labels.join(', '))+'">'+escapeHtml(name)+'</button>',distinct(a,r=>r.category).join(', '),visits,
   +sum(a,'qty').toFixed(3)+' '+units(a[0]),money(sum(a,'net'))
  ])).join('')):'<p style="padding:0 22px">No matching items</p>'
 }else{
  $('table').innerHTML=table(['Purchase date','Store','Lines','Tax','Total'],[...bills].reverse().map(([id,a])=>{
   const r=a[0]
   return tr(['<button aria-expanded="false" aria-controls="r'+id+'">＋ '+date(r.date)+'</button>',store(r),a.length,money(r.tax),'<b>'+money(r.total)+'</b>'])+
    '<tr class="detail" id="r'+id+'" hidden><td colspan="5"><div class="scroll">'+
    table(['Item','Quantity','Unit price','Discount','Amount'],a.map(v=>tr([escapeHtml(v.item),v.qty+' '+units(v),money(v.price),money(v.discount),money(v.net)])).join(''))+
    '</div><p>Subtotal '+money(sum(a,'net'))+' &nbsp; + tax '+money(r.tax)+' &nbsp; <b>Total '+money(r.total)+'</b></p></td></tr>'
  }).join(''))
 }
}
$('table').onclick=e=>{
 const b=e.target.closest('button')
 if(!b)return
 if(b.dataset.key){
  choose(b.dataset.key)
  $('product').focus()
  $('title').scrollIntoView({block:'center'})
 }else{
  const detail=$(b.getAttribute('aria-controls'))
  detail.hidden=!detail.hidden
  b.setAttribute('aria-expanded',!detail.hidden)
  b.textContent=(detail.hidden?'＋':'−')+b.textContent.slice(1)
 }
}
for(const id of ['items','receipts'])$(id).onclick=()=>{tab=id;records()}
$('query').oninput=records
refresh()
/* The plain HTML file remains a read-only offline snapshot. Only the
   desktop host supplies the local action bridge. */
if(window.chrome?.webview){
 const host=window.chrome.webview
 const actions=['scan','review','setup','connect']
 let files=[]
 function run(command){
   for(const id of actions)$(id).disabled=true
   if(command.startsWith('edit:')){
     $('scanStatus').textContent='Reading receipt…'
     setQueueOpen(false)
   }
   if(command==='scan')$('scanStatus').textContent='Scanning…'
   host.postMessage(command)
 }
 function drawQueue(){
   const list=$('queue')
   list.replaceChildren()
   for(const entry of files){
     const b=document.createElement('button')
     b.textContent=entry.label
     b.classList.toggle('pending',entry.pending)
     const action=document.createElement('span')
     action.textContent=entry.pending?'Review →':'Edit →'
     b.append(action)
     b.onclick=()=>run('edit:'+entry.id)
     list.append(b)
   }
   if(!files.length)list.textContent='Add a photo to the Receipts folder to get started.'
 }
 function setQueueOpen(open){
   $('queue').hidden=!open
   $('review').setAttribute('aria-expanded',String(open))
   if(open)drawQueue()
   else $('queue').replaceChildren()
 }
 $('review').onclick=()=>setQueueOpen($('queue').hidden)
 for(const id of ['scan','setup','connect'])$(id).onclick=()=>run(id)
 $('export').onclick=e=>{e.preventDefault();run('export')}
 host.addEventListener('message',({data:s})=>{
   if(s.kind!=='tracker')return
   for(const id of [...actions,'monitor','mobileState'])$(id).hidden=false
   for(const id of actions)$(id).disabled=s.busy
   $('queue').querySelectorAll('button').forEach(b=>b.disabled=s.busy)
   $('mobileState').textContent=s.mode
   $('mobileState').classList.toggle('on',s.mode!=='Offline')
   $('scanStatus').textContent=s.status
   $('scanStatus').classList.toggle('attention',s.warning)
   if(s.files){
     files=s.files
     const pending=files.filter(f=>f.pending).length
     $('review').textContent=pending?'Review or edit ('+pending+')':'Review or edit'
     if(!$('queue').hidden)drawQueue()
   }
   if(s.rows){
     const grouping=period
     data.length=0
     for(const r of s.rows)data.push(r)
     data.sort((a,b)=>a.date.localeCompare(b.date)||a.id-b.id)
     options('store',distinct(data,store))
     refresh()
     period=grouping
     renderPlot()
   }
 })
 host.postMessage('ready')
}