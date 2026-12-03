const test = require("node:test");
const assert = require("node:assert/strict");
const apn = require("@parse/node-apn");
const { sendLiveActivityPush, shutdown } = require("./apns_client");

test("only a remote start asks ActivityKit for a per-activity update token", async (t) => {
  const payloads = [];
  t.mock.method(apn, "Provider", function () {
    return {
      async send(notification) {
        payloads.push(notification.rawPayload.aps);
        return { sent: ["test-token"], failed: [] };
      },
      shutdown() {},
    };
  });
  t.after(shutdown);

  for (const event of ["start", "update", "end"]) {
    await sendLiveActivityPush({
      token: "test-token",
      event,
      contentState: {},
      attributesType: "TopScoresLiveActivityAttributes",
      attributes: {},
    });
  }

  const [start, update, end] = payloads;
  assert.equal(start["input-push-token"], 1);
  assert.equal(Object.hasOwn(update, "input-push-token"), false);
  assert.equal(Object.hasOwn(end, "input-push-token"), false);
});
