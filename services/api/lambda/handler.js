'use strict';

const { DynamoDBClient, PutItemCommand, QueryCommand } = require('@aws-sdk/client-dynamodb');
const { marshall, unmarshall } = require('@aws-sdk/util-dynamodb');
const crypto = require('crypto');

// Auth is now Cognito's job — API Gateway's JWT authorizer rejects
// unauthenticated requests before this Lambda ever runs (see
// infra/terraform/modules/auth and modules/api's aws_apigatewayv2_authorizer).
// venueId comes from the authenticated caller's own custom:venueId claim,
// never from the request body — that's what makes per-venue writes safe
// by construction rather than by a check that could be forgotten.
//
// orgId/deviceId aren't part of Cognito's identity model and stay as
// placeholders — device registration is separate, already-tracked future
// work.
const TABLE_NAME = process.env.TABLE_NAME;
const ORG_ID = 'org_demo';
const DEVICE_ID = 'dev_demo';
const FALLBACK_VENUE_ID = 'v_demo';

function venueIdFromEvent(event) {
  const claims = event.requestContext?.authorizer?.jwt?.claims ?? {};
  return claims['custom:venueId'] || FALLBACK_VENUE_ID;
}

const ddb = new DynamoDBClient({});

// One hardcoded roster, standing in for a real shift-claim endpoint.
const STAFF_BY_PIN = {
  '1234': { staffId: 'stf_alex', name: 'Alex' },
  '5678': { staffId: 'stf_jordan', name: 'Jordan' },
};

const CONFIG_RESPONSE = {
  version: 1,
  supportedJurisdictions: ['AZ', 'CA', 'CO', 'GA', 'HI', 'IA', 'MD', 'MT', 'NM', 'OH', 'PR', 'WV'],
  minimumAge: 21,
  requestedElements: ['age_at_least_21', 'portrait', 'given_name', 'family_name'],
  shiftIdleTimeoutMinutes: 600,
  outboxWarnThreshold: 10000,
  flags: { railEnabled: true, mockRailAllowed: true },
};

const jsonResponse = (statusCode, body, extraHeaders = {}) => ({
  statusCode,
  headers: {
    'content-type': 'application/json',
    'access-control-allow-origin': '*',
    ...extraHeaders,
  },
  body: JSON.stringify(body),
});

const errorResponse = (statusCode, code, message, requestId, retryable = false) =>
  jsonResponse(statusCode, {
    error: { code, message, retryable, requestId },
  });

async function handleClaimShift(event, requestId) {
  let payload;
  try {
    payload = JSON.parse(event.body ?? '{}');
  } catch {
    return errorResponse(400, 'malformed_request', 'Body must be JSON.', requestId);
  }

  const staff = STAFF_BY_PIN[payload.pin];
  if (!staff) {
    return errorResponse(401, 'shift_pin_invalid', 'PIN not recognized.', requestId);
  }

  const venueId = venueIdFromEvent(event);
  const shiftId = `sft_${crypto.randomUUID().slice(0, 8)}`;
  const startedAt = new Date().toISOString();

  await ddb.send(
    new PutItemCommand({
      TableName: TABLE_NAME,
      Item: marshall({
        PK: `VENUE#${venueId}`,
        SK: `SHIFT#${startedAt}#${shiftId}`,
        type: 'Shift',
        orgId: ORG_ID,
        venueId,
        deviceId: DEVICE_ID,
        staffId: staff.staffId,
        startedAt,
        endedAt: null,
        endedBy: null,
        eventCount: 0,
        GSI3PK: `STAFF#${staff.staffId}`,
        GSI3SK: `SHIFT#${startedAt}`,
      }),
    }),
  );

  return jsonResponse(200, {
    shiftId,
    staffId: staff.staffId,
    staffName: staff.name,
    venueId,
    startedAt,
  });
}

// The table's TTL attribute has been configured since it was created, but
// nothing ever actually set a value for it — every event has been kept
// forever by accident. Now that events carry real demographic data
// (sex/ageBand/homeCity/homeState), that accident matters more: wire up
// the 90-day operational window the table was designed for. Based on
// receivedAt (this Lambda's own clock), not the client-supplied
// occurredAt, so a backdated/skewed device clock can't extend or shrink
// how long a record is kept.
const RETENTION_SECONDS = 90 * 24 * 60 * 60;

async function putEventIdempotent(evt, venueId, requestId) {
  const occurredAt = evt.occurredAt ?? new Date().toISOString();
  const day = occurredAt.slice(0, 10);
  const receivedAt = new Date().toISOString();
  const clockSkewMs = Date.parse(receivedAt) - Date.parse(occurredAt);

  const item = {
    PK: `VENUE#${venueId}#${day}`,
    SK: `EVT#${evt.eventId}`,
    type: 'VerificationEvent',
    orgId: ORG_ID,
    venueId,
    deviceId: DEVICE_ID,
    shiftId: evt.shiftId,
    railResult: evt.railResult,
    ageAtLeast21: evt.ageAtLeast21 ?? null,
    humanDecision: evt.humanDecision ?? null,
    refusalReason: evt.refusalReason ?? null,
    issuingJurisdiction: evt.issuingJurisdiction ?? null,
    sex: evt.sex ?? null,
    ageBand: evt.ageBand ?? null,
    homeCity: evt.homeCity ?? null,
    homeState: evt.homeState ?? null,
    occurredAt,
    receivedAt,
    clockSkewMs,
    readLatencyMs: evt.readLatencyMs ?? null,
    syncedOffline: evt.syncedOffline ?? false,
    ttl: Math.floor(Date.parse(receivedAt) / 1000) + RETENTION_SECONDS,
    GSI1PK: `ORG#${ORG_ID}`,
    GSI1SK: `EVT#${occurredAt}`,
    GSI2PK: `DEVICE#${DEVICE_ID}`,
    GSI2SK: `EVT#${occurredAt}`,
  };

  try {
    await ddb.send(
      new PutItemCommand({
        TableName: TABLE_NAME,
        Item: marshall(item, { removeUndefinedValues: true }),
        ConditionExpression: 'attribute_not_exists(PK)',
      }),
    );
    return { eventId: evt.eventId, status: 'accepted' };
  } catch (err) {
    if (err.name === 'ConditionalCheckFailedException') {
      return { eventId: evt.eventId, status: 'duplicate' };
    }
    console.error('event write failed', requestId, evt.eventId, err);
    return {
      eventId: evt.eventId,
      status: 'rejected',
      error: { code: 'internal', retryable: true },
    };
  }
}

async function handleEvents(event, requestId) {
  let payload;
  try {
    payload = JSON.parse(event.body ?? '{}');
  } catch {
    return errorResponse(400, 'malformed_request', 'Body must be JSON.', requestId);
  }

  const events = Array.isArray(payload.events) ? payload.events : [];
  if (events.length === 0) {
    return errorResponse(400, 'malformed_request', 'events[] is required.', requestId);
  }

  const venueId = venueIdFromEvent(event);
  const results = [];
  for (const evt of events) {
    if (!evt.eventId || !evt.railResult) {
      results.push({
        eventId: evt.eventId ?? null,
        status: 'rejected',
        error: { code: 'malformed_event', retryable: false },
      });
      continue;
    }
    results.push(await putEventIdempotent(evt, venueId, requestId));
  }

  return jsonResponse(200, { results });
}

// Same "venueId always from the caller's own token" rule as the write
// routes — no manager-only gate, this is just a second screen any
// signed-in user can open for their own account. PK = VENUE#{id}#{day}
// is already exactly a day's VerificationEvent partition — Shift items
// use a different PK shape with no date suffix, so this needs no
// FilterExpression to exclude them.
function todayUtc() {
  return new Date().toISOString().slice(0, 10);
}

async function queryVenueDay(venueId, date) {
  const items = [];
  let exclusiveStartKey;
  do {
    const page = await ddb.send(
      new QueryCommand({
        TableName: TABLE_NAME,
        KeyConditionExpression: 'PK = :pk',
        ExpressionAttributeValues: marshall({ ':pk': `VENUE#${venueId}#${date}` }),
        ExclusiveStartKey: exclusiveStartKey,
      }),
    );
    for (const raw of page.Items ?? []) {
      items.push(unmarshall(raw));
    }
    exclusiveStartKey = page.LastEvaluatedKey;
  } while (exclusiveStartKey);
  return items;
}

function increment(counts, key) {
  if (key == null) return;
  counts[key] = (counts[key] ?? 0) + 1;
}

async function handleSummary(event, requestId) {
  const venueId = venueIdFromEvent(event);
  const date = event.queryStringParameters?.date ?? todayUtc();
  const items = await queryVenueDay(venueId, date);

  const byRailResult = {};
  const byHumanDecision = {};
  const byAgeBand = {};
  const bySex = {};
  const byHomeState = {};
  const homeCityCounts = {};

  for (const item of items) {
    increment(byRailResult, item.railResult);
    increment(byHumanDecision, item.humanDecision);
    increment(byAgeBand, item.ageBand);
    increment(bySex, item.sex);
    increment(byHomeState, item.homeState);
    increment(homeCityCounts, item.homeCity);
  }

  const topHomeCities = Object.entries(homeCityCounts)
    .sort((a, b) => b[1] - a[1])
    .slice(0, 5)
    .map(([city, count]) => ({ city, count }));

  return jsonResponse(200, {
    venueId,
    date,
    totalEvents: items.length,
    byRailResult,
    byHumanDecision,
    byAgeBand,
    bySex,
    byHomeState,
    topHomeCities,
  });
}

exports.handler = async (event) => {
  const requestId = event.requestContext?.requestId ?? crypto.randomUUID();
  const method = event.requestContext?.http?.method ?? event.httpMethod;
  const path = event.rawPath ?? event.requestContext?.http?.path ?? '';

  if (method === 'OPTIONS') {
    return jsonResponse(204, {}, {
      'access-control-allow-headers': 'authorization,content-type',
      'access-control-allow-methods': 'GET,POST,OPTIONS',
    });
  }

  try {
    if (method === 'GET' && path === '/v1/config') {
      return jsonResponse(200, CONFIG_RESPONSE);
    }

    if (method === 'POST' && path === '/v1/shifts') {
      return await handleClaimShift(event, requestId);
    }

    if (method === 'POST' && path === '/v1/events') {
      return await handleEvents(event, requestId);
    }

    if (method === 'GET' && path === '/v1/summary') {
      return await handleSummary(event, requestId);
    }

    return errorResponse(404, 'not_found', `No route for ${method} ${path}`, requestId);
  } catch (err) {
    console.error('unhandled error', requestId, err);
    return errorResponse(500, 'internal', 'Unexpected server error.', requestId, true);
  }
};
