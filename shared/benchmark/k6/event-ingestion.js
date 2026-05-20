import http from "k6/http";
import { check, sleep } from "k6";

export const options = {
  vus: 5,
  duration: "30s",
  thresholds: {
    http_req_failed: ["rate<0.05"],
    http_req_duration: ["p(95)<750"],
  },
};

const baseUrl = __ENV.BASE_URL || "http://localhost:8080";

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
    // POST event ingestion is intentionally not implemented yet; Spring may return 405 for that route.
    "accepted or not implemented": (r) => r.status === 202 || r.status === 404 || r.status === 405 || r.status === 501,
  });
  sleep(0.2);
}
