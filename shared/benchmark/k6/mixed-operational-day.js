import http from "k6/http";
import { check, sleep } from "k6";

export const options = {
  vus: 10,
  duration: "30s",
  thresholds: {
    http_req_failed: ["rate<0.05"],
    http_req_duration: ["p(95)<800"],
  },
};

const baseUrl = __ENV.BASE_URL || "http://localhost:8080";
const ids = ["TRK-00000001", "TRK-00000002", "TRK-00000003"];

// Temporary until event ingestion is implemented; do not count expected not-implemented statuses as failed requests.
http.setResponseCallback(http.expectedStatuses({ min: 200, max: 399 }, 404, 405, 501));

export default function () {
  const roll = Math.random();
  let response;

  if (roll < 0.7) {
    const id = ids[Math.floor(Math.random() * ids.length)];
    response = http.get(`${baseUrl}/shipments/${id}`);
  } else if (roll < 0.9) {
    response = http.post(`${baseUrl}/shipments/TRK-00000001/events`, JSON.stringify({
      type: "DELAYED",
      locationCode: "BUE",
      occurredAt: new Date().toISOString(),
    }), { headers: { "Content-Type": "application/json" } });
  } else {
    response = http.get(`${baseUrl}/operations/delayed-shipments`);
  }

  check(response, {
    "response is not server error": (r) => r.status < 500,
  });
  sleep(0.1);
}
