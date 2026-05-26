import http from "k6/http";
import { check, sleep } from "k6";

export const options = {
  vus: Number(__ENV.VUS || "10"),
  duration: __ENV.DURATION || "30s",
  summaryTrendStats: ["avg", "min", "med", "max", "p(90)", "p(95)", "p(99)"],
  thresholds: {
    checks: ["rate==1"],
    http_req_failed: ["rate<0.05"],
    http_req_duration: ["p(95)<1000"],
  },
};

const baseUrl = __ENV.BASE_URL || "http://localhost:8080";
const operationsLimit = __ENV.OPERATIONS_LIMIT || "100";
const ids = Array.from({ length: 100 }, (_, index) => `TRK-${String(index + 1).padStart(8, "0")}`);
const locations = ["BUE", "SCL", "LIM", "MVD", "GRU", "BOG", "UIO", "ASU"];
const eventTypes = ["DEPARTED", "ARRIVED", "DELAYED", "CUSTOMS_HOLD", "DELIVERED"];

http.setResponseCallback(http.expectedStatuses({ min: 200, max: 399 }));

export default function () {
  const roll = Math.random();
  const id = ids[Math.floor(Math.random() * ids.length)];
  let response;
  let expectedStatus = (status) => status >= 200 && status < 400;

  if (roll < 0.7) {
    response = http.get(`${baseUrl}/shipments/${id}`);
  } else if (roll < 0.8) {
    response = http.get(`${baseUrl}/operations/delayed-shipments?limit=${operationsLimit}&offset=0`);
  } else if (roll < 0.85) {
    response = http.get(`${baseUrl}/operations/route-delay-summary`);
  } else if (roll < 0.9) {
    response = http.get(`${baseUrl}/operations/customer-volume-summary`);
  } else {
    const body = JSON.stringify({
      type: eventTypes[Math.floor(Math.random() * eventTypes.length)],
      locationCode: locations[Math.floor(Math.random() * locations.length)],
      occurredAt: new Date().toISOString(),
    });
    response = http.post(`${baseUrl}/shipments/${id}/events`, body, {
      headers: { "Content-Type": "application/json" },
    });
    expectedStatus = (status) => status === 202;
  }

  check(response, {
    "response status matches operation": (r) => expectedStatus(r.status),
  });
  sleep(0.1);
}
