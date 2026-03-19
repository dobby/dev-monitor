import { setInterval } from "node:timers";

console.log("PNPM Workspace Fixture");
console.log("project=dev-monitor-pnpm-repo");
console.log(`started=${new Date().toISOString()}`);

setInterval(() => {
  process.stdout.write("");
}, 1000);
