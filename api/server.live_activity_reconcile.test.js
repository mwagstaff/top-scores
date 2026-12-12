const test = require("node:test");
const assert = require("node:assert/strict");

const {
  __private: { liveActivityForegroundReconcileDecision },
} = require("./server");

test("foreground reconcile refreshes a valid local activity without restarting it", () => {
  assert.deepEqual(
    liveActivityForegroundReconcileDecision({
      trigger: "app_foreground",
      reportedActiveCount: 1,
      hasFreshCurrentServerActivity: true,
      hasRecentDispatch: true,
    }),
    {
      isForegroundClient: true,
      shouldSuppressForegroundStart: true,
      shouldPrepareForegroundContent: true,
      requiresActivityRestart: false,
    }
  );
});

test("foreground reconcile preserves a local activity when server state is transiently missing", () => {
  assert.deepEqual(
    liveActivityForegroundReconcileDecision({
      trigger: "app_foreground",
      reportedActiveCount: 1,
      reportedActiveActivityIds: ["activity-1"],
      hasFreshCurrentServerActivity: false,
      hasRecentDispatch: true,
    }),
    {
      isForegroundClient: true,
      shouldSuppressForegroundStart: true,
      shouldPrepareForegroundContent: true,
      requiresActivityRestart: false,
    }
  );
});

test("foreground reconcile restarts only the activity explicitly invalidated by APNs", () => {
  assert.deepEqual(
    liveActivityForegroundReconcileDecision({
      trigger: "app_foreground",
      reportedActiveCount: 1,
      reportedActiveActivityIds: ["activity-1"],
      invalidatedActivityId: "activity-1",
      hasFreshCurrentServerActivity: false,
      hasRecentDispatch: true,
    }),
    {
      isForegroundClient: true,
      shouldSuppressForegroundStart: false,
      shouldPrepareForegroundContent: true,
      requiresActivityRestart: true,
    }
  );
});

test("foreground reconcile does not restart a different local activity", () => {
  assert.equal(
    liveActivityForegroundReconcileDecision({
      trigger: "app_foreground",
      reportedActiveCount: 1,
      reportedActiveActivityIds: ["new-activity"],
      invalidatedActivityId: "old-activity",
    }).requiresActivityRestart,
    false
  );
});

test("non-foreground reconcile preserves the existing server activity behavior", () => {
  assert.deepEqual(
    liveActivityForegroundReconcileDecision({
      trigger: "manual_reconcile",
      reportedActiveCount: null,
      hasFreshCurrentServerActivity: true,
      hasRecentDispatch: true,
    }),
    {
      isForegroundClient: false,
      shouldSuppressForegroundStart: true,
      shouldPrepareForegroundContent: false,
      requiresActivityRestart: false,
    }
  );
});

test("foreground repairs only the same persistently tokenless activity, even with an overlapping start", () => {
  const nowMs = Date.parse("2026-12-08T21:04:00Z");
  const state = { currentActivityId: "local", lastStartAt: "2026-12-08T18:13:07Z" };
  const decide = (changes = {}, ids = ["local"]) => liveActivityForegroundReconcileDecision({
    trigger: "app_foreground", reportedActiveCount: ids.length, reportedActiveActivityIds: ids,
    liveActivity: { ...state, ...changes }, nowMs, hasFreshPendingStart: true,
  });
  assert.equal(decide().requiresActivityRestart, true);
  assert.equal(decide().shouldSuppressForegroundStart, false);
  assert.equal(decide({ currentActivityPushToken: "registered" }).requiresActivityRestart, false);
  assert.equal(decide({ lastStartAt: new Date(nowMs - 119000).toISOString() }).requiresActivityRestart, false);
  assert.equal(decide({}, ["other"]).requiresActivityRestart, false);
  assert.equal(decide({}, ["local", "other"]).requiresActivityRestart, false);
  assert.equal(decide({ lastStartAt: null }).requiresActivityRestart, false);
});

test("background refresh prepares scores without starting or replacing an activity", () => {
  const result = liveActivityForegroundReconcileDecision({
    trigger: "activity_background_refresh", reportedActiveCount: 1,
    reportedActiveActivityIds: ["old"], invalidatedActivityId: "old", hasFreshPendingStart: true,
  });
  assert.equal(result.shouldPrepareForegroundContent, true);
  assert.equal(result.shouldSuppressForegroundStart, true);
  assert.equal(result.requiresActivityRestart, false);
});
