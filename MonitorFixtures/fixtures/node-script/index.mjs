import { setInterval } from "node:timers";

console.log("Node Script Fixture");
console.log("project=dev-monitor-node-script");
console.log(`started=${new Date().toISOString()}`);

setInterval(() => {
  process.stdout.write("");
}, 1000);
