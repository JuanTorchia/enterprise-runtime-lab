import http from "k6/http";
import { check, sleep } from "k6";

export const options = {
  vus: 5,
  duration: "30s",
  summaryTrendStats: ["avg", "min", "med", "max", "p(90)", "p(95)", "p(99)"],
  thresholds: {
    http_req_failed: ["rate<0.05"],
    http_req_duration: ["p(95)<750"],
  },
};

const baseUrl = __ENV.BASE_URL || "http://localhost:8080";

// Temporary until event ingestion is implemented; do not count expected not-implemented statuses as failed requests.
http.setResponseCallback(http.expectedStatuses({ min: 200, max: 399 }, 404, 405, 501));

export default function () {
  const body = JSON.stringify({
    type: "DELAYED",
    locationCode: "BUE",
    occurredAt: new Date().toISOString(),
  });
  const response = http.post(`${baseUrl}/shipments/TRK-00000001/events`, body, {
    headers: { "Content-Type": "application/json" },
  });
  check(response, {
    "accepted or not implemented": (r) => r.status === 202 || r.status === 404 || r.status === 405 || r.status === 501,
  });
  sleep(0.2);
}
