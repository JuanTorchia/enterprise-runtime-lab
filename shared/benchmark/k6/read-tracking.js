import http from "k6/http";
import { check, sleep } from "k6";

export const options = {
  vus: 10,
  duration: "30s",
  summaryTrendStats: ["avg", "min", "med", "max", "p(90)", "p(95)", "p(99)"],
  thresholds: {
    http_req_failed: ["rate<0.01"],
    http_req_duration: ["p(95)<500"],
  },
};

const baseUrl = __ENV.BASE_URL || "http://localhost:8080";
const ids = ["TRK-00000001", "TRK-00000002", "TRK-00000003"];

function hasTrackingId(response, id) {
  if (response.status !== 200) {
    return false;
  }

  const contentType = response.headers["Content-Type"] || response.headers["content-type"] || "";
  if (!contentType.includes("application/json")) {
    return false;
  }

  try {
    return response.json("trackingId") === id;
  } catch {
    return false;
  }
}

export default function () {
  const id = ids[Math.floor(Math.random() * ids.length)];
  const response = http.get(`${baseUrl}/shipments/${id}`);
  check(response, {
    "status is 200": (r) => r.status === 200,
    "has tracking id": (r) => hasTrackingId(r, id),
  });
  sleep(0.1);
}
