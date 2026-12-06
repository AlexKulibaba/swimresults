// Development-only parity oracle. Never bundled in the app. Run from repository root.
import {rolldown} from 'rolldown';
import {readFileSync, writeFileSync} from 'node:fs';
const build = await rolldown({input:'src/meet/index.ts',platform:'node'});
const {output:[{code}]} = await build.generate({format:'cjs'});
import {createRequire} from 'node:module';
const module = {exports:{}}; new Function('module','exports','require',code)(module,module.exports,createRequire(import.meta.url));
const api = module.exports;
const cases=[];
for(const file of process.argv.slice(3)) {
  const {meet} = api.openMeet(readFileSync(file));
  const queries=[];
  const add=(name,...args)=>{ const value=api[name](meet,...args); queries.push({name,args,value}); return value; };
  const event=meet.events.find(e=>e.heats.length), swim=meet.swims.find(s=>s.swimTime && s.heatId), swimmer=meet.swimmers.find(s=>s.id===swim?.swimmerId)??meet.swimmers[0];
  const relayEvents = meet.events.filter(e => e.relayCount && e.heats.length);
  if(swimmer) add('searchSwimmers',swimmer.lastName);
  if(event) add('searchEvents',`WK ${event.number}`);
  if(swimmer?.clubs[0]) add('searchClubs',swimmer.clubs[0]);
  for(const clock of ['1900-01-01T00:00',`${meet.summary.firstDay}T12:00`,'2099-01-01T00:00']) {
    add('eventsBySession',clock); add('liveMeetSnapshot',clock);
    if(swimmer?.clubs[0]) {add('clubSchedule',swimmer.clubs[0],clock); add('homePage',{me:null,swimmers:[],clubs:[swimmer.clubs[0]]},clock)} if(event){add('eventHeats',event.id,clock);add('heatDetail',event.id,event.heats[0].id,clock)}
    for (const relay of relayEvents) {
      add('eventHeats', relay.id, clock);
      add('heatDetail', relay.id, relay.heats[0].id, clock);
    }
    if(swimmer){add('swimmerSchedule',swimmer.id,clock); add('homePage',{me:api.swimmerKey(swimmer),swimmers:[],clubs:[]},clock)}
    if(swim){add('swimDetail',swim.swimmerId,swim.eventId,clock); const ref={swimmerId:swim.swimmerId,eventId:swim.eventId};const [other]=add('comparableSwims',ref,clock);if(other)add('compareSwims',ref,{swimmerId:other.swimmer.id,eventId:other.eventId},clock)}
  }
  cases.push({file,meet,queries});
}
writeFileSync(process.argv[2], JSON.stringify(cases));
