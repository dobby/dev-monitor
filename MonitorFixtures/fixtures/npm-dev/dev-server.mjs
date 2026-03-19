import { setInterval } from "node:timers";

console.log("NPM Dev Fixture");
console.log("project=dev-monitor-npm-dev");
console.log(`started=${new Date().toISOString()}`);

setInterval(() => {
  process.stdout.write("");
}, 1000);
