import assert from "node:assert/strict";
import fs from "node:fs";
import vm from "node:vm";

const source = fs.readFileSync(new URL("../Skydimo_LED_Strip.js", import.meta.url), "utf8")
    .replace('import serial from "@SignalRGB/serial";', "")
    .replace('import udp from "@SignalRGB/udp";', "")
    .replaceAll("export function ", "function ")
    .concat("\n;globalThis.plugin = { Initialize, Render, Shutdown };\n");

let now = 10_000;
let connected = true;
let writeResult = false;
let writes = 0;
let disconnects = 0;
let reads = 0;
const watchdogMessages = [];

const context = {
    Date: { now: () => now },
    LightingMode: "Canvas",
    forcedColor: "#000000",
    shutdownColor: "#000000",
    serial: {
        isConnected: () => connected,
        connect: () => { connected = true; return true; },
        disconnect: () => { disconnects++; connected = false; },
        write: () => { writes++; return writeResult; },
        read: () => { reads++; return Array.from(Buffer.from("SK0L27,test")); },
        getPortName: () => "COM5",
    },
    udp: {
        createSocket: () => ({
            write: packet => watchdogMessages.push(String.fromCharCode(...packet)),
            close() {},
        }),
    },
    device: {
        setName() {}, setImageFromUrl() {}, setSize() {}, setFrameRateTarget() {},
        SetLedLimit() {}, SetIsSubdeviceController() {}, createSubdevice() {},
        setSubdeviceName() {}, setSubdeviceSize() {}, setSubdeviceLeds() {},
        setSubdeviceImageUrl() {}, log() {},
        pause() {},
        subdeviceColor: () => [1, 2, 3],
    },
    console: { log() {}, warn() {}, error() {} },
};

vm.createContext(context);
vm.runInContext(source, context);

context.plugin.Initialize();
writes = 0; // Ignore the model query written during initialization.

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

now += 45_000;
context.plugin.Render();
assert.equal(reads, 1, "the firmware heartbeat reads the Moni-A response");
assert.equal(disconnects, 0, "the heartbeat never closes the serial handle");
assert.deepEqual(watchdogMessages, ["SKYDIMO_OK"], "a healthy heartbeat reaches the local watchdog");

console.log("Recovery test passed.");
