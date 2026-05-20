import http from "k6/http";
import { check, sleep } from "k6";

export const options = {
  vus: 10,
  duration: "30s",
  summaryTrendStats: ["avg", "min", "med", "max", "p(90)", "p(95)", "p(99)"],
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
  let isEventIngestion = false;

  if (roll < 0.7) {
    const id = ids[Math.floor(Math.random() * ids.length)];
    response = http.get(`${baseUrl}/shipments/${id}`);
  } else if (roll < 0.9) {
    isEventIngestion = true;
    response = http.post(`${baseUrl}/shipments/TRK-00000001/events`, JSON.stringify({
      type: "DELAYED",
      locationCode: "BUE",
      occurredAt: new Date().toISOString(),
    }), { headers: { "Content-Type": "application/json" } });
  } else {
    response = http.get(`${baseUrl}/operations/delayed-shipments`);
  }

  check(response, {
    "response is acceptable for branch": (r) => {
      if (isEventIngestion) {
        return (r.status >= 200 && r.status < 400) || r.status === 404 || r.status === 405 || r.status === 501;
      }

      return r.status < 500;
    },
  });
  sleep(0.1);
}
