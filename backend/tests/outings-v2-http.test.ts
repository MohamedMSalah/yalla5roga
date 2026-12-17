import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { once } from "node:events";
import { test } from "node:test";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth, type DecodedIdToken } from "firebase-admin/auth";
import { io as connect } from "socket.io-client";
import { z } from "zod";
import { withApi, responseAssertion, type OpenApi } from "./support/http-fixture.js";
import { cleanupOutingCatalogPlace, endVotingRound, futureSchedule, seedOutingCatalogPlace, seedOutingGroup } from "./support/outing-v2-fixtures.js";
import { prisma } from "../src/config/database.js";
import { closeDueVotingDeadlines } from "../src/jobs/close-voting-deadline.job.js";
import { bindChatEmitter } from "../src/realtime/chat-emitter.js";
import { attachRealtime } from "../src/realtime/socket-server.js";
import { UnauthorizedError } from "../src/utils/errors.js";

const record = z.record(z.string(), z.unknown());
const recordList = z.array(record);
const uuid = z.uuid();
const methodSchema = z.enum(["get","post","put","patch","delete"]);
type Method = z.infer<typeof methodSchema>;

async function contractClient(base: string) {
  const response = await fetch(base + "/api-docs/openapi.json");
  assert.equal(response.status,200);
  const spec: OpenApi = await response.json();
  return async (method: Method, template: string, params: Record<string,string>, status: number,
    token?: string, body?: unknown, headers?: Record<string,string>, query?: string) => {
    const operation = spec.paths[template]?.[method];
    assert.ok(operation,`Swagger operation ${method} ${template}`);
    const path = template.replace(/\{(\w+)\}/g, (_, key: string) => params[key] ?? "");
    const response = await fetch(base + path + (query ? `?${query}` : ""), {
      method: method.toUpperCase(),
      headers: {
        ...headers, ...(token && { Authorization: `Bearer ${token}` }),
        ...(body !== undefined && { "Content-Type": "application/json" }),
      },
      ...(body !== undefined && { body: JSON.stringify(body) }),
      signal: AbortSignal.timeout(10_000),
    });
    const payload = record.parse(await response.json());
    assert.equal(response.status,status,`${method} ${template}: ${JSON.stringify(payload)}`);
    responseAssertion(spec,operation,status,"application/json",payload);
    return query ? payload : payload.data;
  };
}

test("V2 outing HTTP and realtime contracts use scoped roster, independent RSVP/GPS, durable ballots and chat", {
  skip: !isolatedDatabase,
  timeout: 60_000,
}, async t => {
  const app = (await import("../src/app.js")).default;
  const firebase = initializeApp({ projectId: "demo-yalla-outings-v2" });
  const identities = ["owner","member","guest","outsider"].map((name, index) => ({
    name, id: `outings-v2-${name}-${randomUUID()}`, phone: `+201${index}${randomInt(10_000_000,99_999_999)}`,
  }));
  const [owner,member,guest,outsider] = identities;
  const actors = new Map(identities.map(actor => [actor.name, actor.id]));
  const clientMessageId = randomUUID();
  t.mock.method(getAuth(firebase), "verifyIdToken", async (token: string): Promise<DecodedIdToken> => {
    const uid = actors.get(token);
    if (!uid) throw new UnauthorizedError();
    const seconds = Math.floor(Date.now() / 1000);
    return {
      uid, sub: uid, aud: "demo-yalla-outings-v2",
      iss: "https://securetoken.google.com/demo-yalla-outings-v2",
      auth_time: seconds, iat: seconds, exp: seconds + 3600,
      firebase: { sign_in_provider: "custom", identities: {} },
    };
  });
  let groupId: string | undefined;
  let place: Awaited<ReturnType<typeof seedOutingCatalogPlace>> | undefined;
  try {
    await prisma.users.createMany({ data: identities });
    const group = await seedOutingGroup(prisma,"Outings V2 HTTP",owner.id,[member.id]);
    groupId = group.id;
    place = await seedOutingCatalogPlace(prisma,"V2 bookmark venue");
    const placeId = place.id;
    await withApi(app, async (base,server) => {
      const check = await contractClient(base);
      const root = "/api/outings";
      await check("get",`${root}/cuser`,{},401);
      const schedule = futureSchedule();
      const create = {
        title: "V2 fixture", group_id: group.id, scheduled_at: schedule.toISOString(),
        vote_deadline_hours: 2, create_request_key: randomUUID(), guest_user_ids: [guest.id],
        initial_vote_options: [
          {label:"Option One",latitude:30,longitude:31},
          {label:"Option Two",latitude:30.01,longitude:31.01},
        ],
      };
      const outing = record.parse(await check("post",root,{},201,"owner",create));
      const id = uuid.parse(outing.id);
      const params = { id, outingId: id };
      assert.equal(record.parse(await check("post",root,{},201,"owner",create)).id,id);
      assert.equal(outing.status,"voting");
      assert.equal(recordList.parse(await check("get",`${root}/cuser`,{},200,"member"))[0]?.id,id);
      await check("get",`${root}/{id}`,params,403,"outsider");
      await check("get",`${root}/{id}`,params,200,"guest");
      const voteOptions = recordList.parse(await check("get",`${root}/{id}/vote-options`,params,200,"owner"));
      assert.equal(voteOptions.length,2);
      const optionIds = voteOptions.map(option => uuid.parse(option.id));
      const attendance = recordList.parse(await check("get",`${root}/{id}/attendance`,params,200,"member"));
      assert.deepEqual(attendance.map(row => [row.user_id,row.status]).sort(), [[owner.id,"going"],[member.id,"no_response"]].sort());
      const readFeed = (token: string) => check("get", `${root}/cuser`, {}, 200, token, undefined, undefined, "include_voting=true");
      const memberFeed = record.parse(record.parse(await readFeed("member")).voting_details);
      const voting = record.parse(record.parse(memberFeed[id]).voting);
      assert.deepEqual(recordList.parse(voting.options).map(row => row.id), optionIds);
      assert.equal(voting.eligible_voter_count, 2);
      assert.deepEqual(record.parse(memberFeed[id]).attendance, attendance);
      const guestFeed = record.parse(record.parse(await readFeed("guest")).voting_details);
      assert.equal(record.parse(guestFeed[id]).attendance, null);
      const outsiderFeed = record.parse(await readFeed("outsider"));
      assert.deepEqual(outsiderFeed.data, []);
      assert.deepEqual(outsiderFeed.voting_details, {});
      await check("put",`${root}/{id}/attendance`,params,403,"guest",{ status:"maybe" });
      await check("put",`${root}/{id}/attendance`,params,200,"member",{ status:"maybe" });
      await check("get",`${root}/{outingId}/messages`,params,403,"guest");
      await check("post",`${root}/{id}/votes`,params,403,"guest",{ option_id:optionIds[0] });
      assert.equal(recordList.parse(await check("get",`${root}/{id}/guests`,params,200,"owner"))[0]?.status,"pending");
      await check("post",`${root}/{id}/guests`,params,201,"owner",{ user_id:outsider.id });
      await check("post",`${root}/{id}/invitations/decline`,params,200,"outsider",{});
      await check("get",`${root}/{id}`,params,403,"outsider");
      await check("delete",`${root}/{id}/guests/{userId}`,{...params,userId:outsider.id},200,"owner");

      const io = attachRealtime(server);
      const socket = connect(base,{transports:["websocket"],reconnection:false,auth:{token:"guest"}});
      try {
        await once(socket,"connect",{ signal: AbortSignal.timeout(10_000) });
        const pendingJoin: unknown = await socket.timeout(5000).emitWithAck("outing:join",{ outingId:id });
        assert.equal(record.parse(pendingJoin).ok,false);
        await check("post",`${root}/{id}/invitations/accept`,params,200,"guest",{});
        await check("post",`${root}/{id}/invitations/accept`,params,200,"guest",{});
        const joined: unknown = await socket.timeout(5000).emitWithAck("outing:join",{ outingId:id });
        assert.equal(record.parse(joined).ok,true);
        const socketMessage = once(socket,"outing:message",{ signal:AbortSignal.timeout(10_000) });
        const sent = record.parse(await check("post",`${root}/{outingId}/messages`,params,201,"owner",{text:"Fixture",clientMessageId}));
        const messageId = uuid.parse(sent.id);
        assert.equal(record.parse((await socketMessage)[0]).id,messageId);
        assert.equal(record.parse(await check("post",`${root}/{outingId}/messages`,params,201,"owner",{text:"Retry",clientMessageId})).id,messageId);
        await check("patch",`${root}/{outingId}/read`,params,200,"guest");
        assert.equal((await prisma.chat_reads.findUniqueOrThrow({
          where:{outing_id_user_id:{outing_id:id,user_id:guest.id}},
        })).last_read_message_id,messageId);
        await check("patch",`${root}/{outingId}/messages/{messageId}`,{...params,messageId},200,"owner",{text:"Fixture edited"});
        await check("delete",`${root}/{outingId}/messages/{messageId}`,{...params,messageId},200,"owner");
        const history = recordList.parse(await check("get",`${root}/{outingId}/messages`,params,200,"guest"));
        assert.equal(history[0]?.text,"");
        const stored = await prisma.chat_messages.findUniqueOrThrow({where:{id:messageId}});
        assert.equal(stored.text,null);
        assert.ok(stored.deleted_at);
        assert.equal(stored.client_message_id,clientMessageId);
      } finally {
        socket.disconnect();
        await io.close();
        bindChatEmitter(null);
      }
    });
    // Socket.IO closes its attached HTTP server. Start a fresh listener for remaining operations.
    await withApi(app, async base => {
      const contract = await contractClient(base);
      const outing = await prisma.outings.findFirstOrThrow({where:{created_by:owner.id}});
      const id = outing.id;
      const root = "/api/outings";
      const check = (method: Method, template: string, status: number, token: string, body?: unknown,
        headers?: Record<string,string>) => contract(method,template,{ id, outingId:id },status,token,body,headers);
      const additional = record.parse(await check("post",`${root}/{id}/vote-options`,201,"owner",
        { place_id:placeId,label:"Untrusted label",address:"Private fixture address",latitude:31,longitude:32 }));
      assert.equal(additional.label,"V2 bookmark venue");
      assert.equal(additional.address,null);
      assert.equal(additional.latitude,30);
      assert.equal(additional.longitude,31);
      await contract("delete",`${root}/{id}/vote-options/{optionId}`,{id,optionId:uuid.parse(additional.id)},200,"owner");
      const candidates = recordList.parse(await check("get",`${root}/{id}/vote-options`,200,"member"));
      const first = uuid.parse(candidates[0]?.id);
      const second = uuid.parse(candidates[1]?.id);
      await check("put",`${root}/{id}/votes`,200,"member",{option_ids:[first,second]});
      await check("put",`${root}/{id}/votes`,409,"member",{round_number:2,option_ids:[first]});
      assert.deepEqual((await prisma.outing_attendance.findMany({ where:{ outing_id:id,user_id:member.id } })).map(row=>row.status),["maybe"]);
      await endVotingRound(prisma,id);
      assert.ok((await closeDueVotingDeadlines()).includes(id));
      const tie = record.parse(await check("get",`${root}/{id}/voting-state`,200,"owner"));
      assert.equal(tie.voting_state,"tie_pending");
      assert.equal(tie.voted_count,1);
      const memberFeed = record.parse(await contract("get", `${root}/cuser`, {}, 200, "member", undefined, undefined, "include_voting=true"));
      const feedTie = record.parse(record.parse(record.parse(memberFeed.voting_details)[id]).voting);
      assert.equal(feedTie.voting_state, tie.voting_state);
      assert.deepEqual(feedTie.tiedOptionIds, tie.tiedOptionIds);
      assert.deepEqual(z.array(uuid).parse(feedTie.my_option_ids).sort(), [first, second].sort());
      assert.equal(feedTie.can_resolve_tie, false);
      await check("post",`${root}/{id}/tie-break`,403,"member",{round_number:1});
      const revote = record.parse(await check("post",`${root}/{id}/voting/revote`,200,"owner",{deadline:new Date(Date.now()+3_600_000).toISOString(),round_number:1}));
      assert.equal(record.parse(revote.current_round).round_number,2);
      assert.equal(revote.voted_count,0);
      await check("post",`${root}/{id}/votes`,201,"member",{round_number:2,option_id:first});
      await endVotingRound(prisma,id,2);
      assert.ok((await closeDueVotingDeadlines()).includes(id));
      const winner = record.parse(await check("get",`${root}/{id}/voting-state`,200,"member"));
      assert.equal(winner.voting_state,"confirmed");
      assert.equal(record.parse(winner.confirmed_location).id,first);
      await check("post",`${root}/{id}/save`,201,"member");
      assert.equal(recordList.parse(await check("get",`${root}/saved`,200,"member"))[0]?.outing_id,id);
      await check("delete",`${root}/{id}/save`,200,"member");
      await contract("post","/api/places/{id}/save",{id:placeId},201,"member");
      const bookmarks = recordList.parse(await check("get","/api/places/saved",200,"member"));
      assert.equal(record.parse(bookmarks[0]?.places).id,placeId);
      await prisma.places.update({where:{id:placeId},data:{publication_status:"archived"}});
      const archived = recordList.parse(await check("get","/api/places/saved",200,"member"));
      assert.equal(archived[0]?.places,null);
      await contract("delete","/api/places/{id}/save",{id:placeId},200,"member");
      await prisma.outings.update({where:{id},data:{scheduled_at:new Date(Date.now()-3000)}});
      const arrival = {latitude:30,longitude:31,accuracy:5,captured_at:new Date().toISOString()};
      await check("put",`${root}/{id}/arrivals/self`,403,"outsider",arrival);
      assert.equal(record.parse(await check("put",`${root}/{id}/arrivals/self`,200,"member",arrival)).arrived,true);
      assert.equal(record.parse(await check("get",`${root}/{id}/arrivals`,200,"owner")).total_confirmed,1);
      assert.equal((await prisma.outing_attendance.findUniqueOrThrow({where:{outing_id_user_id:{outing_id:id,user_id:member.id}}})).status,"maybe");

      const draft = record.parse(await check("post",`${root}/drafts`,201,"owner",{
        title:"V2 draft",group_id:group.id, guest_ids:[guest.id], let_vote:true,
        scheduled_date:"2027-02-01T00:00:00Z",scheduled_hour:18,scheduled_minute:25,vote_deadline_hours:6,
        location_name:"Private spot",location_latitude:30,location_longitude:31,
        selected_places:[{name:"Another venue",latitude:30,longitude:31}],
      },{"Idempotency-Key":id}));
      assert.equal(draft.scheduled_hour,18);
      assert.deepEqual(draft.guest_ids,[guest.id]);
      assert.equal(await prisma.outing_draft_places.count({where:{draft_id:id}}),2);
      assert.equal(recordList.parse(await check("get",`${root}/drafts`,200,"owner"))[0]?.id,id);
      await check("patch",`${root}/drafts/{id}`,200,"owner",{title:"Revised draft"},{"If-Match":z.string().parse(draft.updated_at)});
      await check("patch",`${root}/drafts/{id}`,409,"owner",{title:"Stale draft"},{"If-Match":z.string().parse(draft.updated_at)});
      await check("delete",`${root}/drafts/{id}`,200,"owner");
      await check("post",`${root}/{id}/cancel`,200,"owner");
      await check("get",`${root}/{outingId}/messages`,200,"guest");
      await check("post",`${root}/{outingId}/messages`,201,"owner",{text:"Retry after close",clientMessageId});
      await check("post",`${root}/{outingId}/messages`,409,"owner",{text:"New after close",clientMessageId:randomUUID()});
      await check("delete",`${root}/{id}`,200,"owner");
    });
  } finally {
    if (groupId) {
      await prisma.outing_drafts.deleteMany({where:{group_id:groupId}});
      await prisma.outings.deleteMany({where:{group_id:groupId}});
      await prisma.groups.deleteMany({where:{id:groupId}});
    }
    if (place) await cleanupOutingCatalogPlace(prisma,place);
    await prisma.users.deleteMany({where:{id:{in:identities.map(actor=>actor.id)}}});
    await deleteApp(firebase);
    await prisma.$disconnect();
  }
});
