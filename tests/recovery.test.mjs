import assert from "node:assert/strict";
import fs from "node:fs";
import vm from "node:vm";

const source = fs.readFileSync(new URL("../Skydimo_LED_Strip.js", import.meta.url), "utf8")
    .replace('import serial from "@SignalRGB/serial";', "")
    .replaceAll("export function ", "function ")
    .concat("\n;globalThis.plugin = { Initialize, Render, Shutdown };\n");

let now = 10_000;
let connected = false;
let portAvailable = false;
let connects = 0;
let writeResult = false;
let writes = 0;
let disconnects = 0;
const zones = [];

const context = {
    Date: { now: () => now },
    LightingMode: "Canvas",
    forcedColor: "#000000",
    shutdownColor: "#000000",
    serial: {
        isConnected: () => connected,
        connect: () => { connects++; connected = portAvailable; return connected; },
        disconnect: () => { disconnects++; connected = false; },
        write: () => { writes++; return writeResult; },
    },
    device: {
        setName() {}, setImageFromUrl() {}, setSize() {}, setFrameRateTarget() {},
        SetLedLimit() {}, SetIsSubdeviceController() {}, createSubdevice: zone => zones.push(zone),
        setSubdeviceName() {}, setSubdeviceSize() {}, setSubdeviceLeds() {},
        setSubdeviceImageUrl() {}, log() {},
        subdeviceColor: () => [1, 2, 3],
    },
    console: { log() {}, warn() {}, error() {} },
};

vm.createContext(context);
vm.runInContext(source, context);

context.plugin.Initialize();
assert.deepEqual(zones, ["CH1", "CH2", "CH3", "CH4"]);
now += 34_999;
context.plugin.Render();
assert.equal(connects, 0, "the plugin leaves COM alone during startup discovery");
assert.equal(writes, 0);

now++;
context.plugin.Render();
assert.equal(connects, 1, "the plugin tries to open COM when the grace period ends");
portAvailable = true;
context.plugin.Render();
assert.equal(connects, 1, "a failed open is rate-limited");
now += 2_000;
context.plugin.Render();
context.plugin.Render();
context.plugin.Render();
assert.equal(writes, 3, "three failed writes trigger the backoff");
assert.equal(disconnects, 0, "render recovery must not close the native serial handle");

context.plugin.Render();
assert.equal(writes, 3, "writes remain paused during the backoff");

now += 2_000;
writeResult = true;
context.plugin.Render();
assert.equal(writes, 4, "output resumes after the backoff without a USB reconnect");
assert.equal(disconnects, 0, "successful recovery still leaves the handle open");

connected = false;
context.plugin.Render();
assert.equal(connects, 3, "a closed port can reopen without another startup delay");
assert.equal(writes, 5);
assert.equal(disconnects, 0, "recovery leaves serial cleanup to Shutdown");

console.log("Recovery test passed.");
