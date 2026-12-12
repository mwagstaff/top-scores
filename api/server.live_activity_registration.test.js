const test = require("node:test");
const assert = require("node:assert/strict");
const redis = require("./redis_client");
const records = [];
redis.saveLiveActivityDebugRecord = async (device, record) => records.push({ device, record });
const { app } = require("./server");

async function report(body) {
  const route = app._router.stack.find(layer => layer.route?.path === "/api/v1/live-activity/registration-diagnostics").route;
  const res = { set() {}, setHeader() {}, status(code) { this.code = code; return this; }, json() {} };
  await route.stack.at(-1).handle({ deviceToken: "device", body }, res);
  return res.code;
}

test("registration evidence identifies the activity without storing supplied tokens", async () => {
  const activityId = "F30060E5-FA86-4908-8D89-2A095147971F";
  assert.equal(await report({ activityId, stage: "observer_restarted", activityPushToken: "secret" }), 200);
  assert.deepEqual(records, [{ device: "device", record: {
    record_type: "client_registration", current_activity_id: activityId, decision_type: "observer_restarted",
  } }]);
});

test("reject arbitrary diagnostic strings and malformed IDs", async () => {
  assert.equal(await report({ stage: "secret" }), 400);
  assert.equal(await report({ stage: "registered", activityId: "secret" }), 400);
  assert.equal(await report({ stage: "refresh_timeout" }), 200);
});
