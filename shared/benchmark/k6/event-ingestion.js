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

http.setResponseCallback(http.expectedStatuses({ min: 200, max: 399 }));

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
    "event is accepted": (r) => r.status === 202,
  });
  sleep(0.2);
}
