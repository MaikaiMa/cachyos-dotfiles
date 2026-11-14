import { execFile } from "node:child_process";

export class NotLoggedInError extends Error {
	constructor() {
		super("pass-cli is not logged in");
	}
}

// pass-cli defaults to the kernel keyring of the login session. A pass-cli
// started with another key store than the agent service forces a logout of the
// CLI, so the plugin always uses the GNOME Keyring store from ADR-0031.
const environment = {
	...process.env,
	PROTON_PASS_LINUX_KEYRING: "dbus",
	PROTON_PASS_NO_UPDATE_CHECK: "1",
};

// JSON.parse quotes part of its input in the error, and this input holds
// secrets, so the original message never reaches a toast or log.
export function parseJson<T>(output: string): T {
	try {
		return JSON.parse(output) as T;
	} catch {
		throw new Error("pass-cli returned unexpected output");
	}
}

export function passCli(args: string[], signal?: AbortSignal): Promise<string> {
	return new Promise((resolve, reject) => {
		execFile(
			"pass-cli",
			args,
			{ env: environment, maxBuffer: 256 * 1024 * 1024, timeout: 60_000, signal },
			(error, stdout, stderr) => {
				if (!error) {
					resolve(stdout);
					return;
				}
				if (signal?.aborted) {
					reject(signal.reason);
					return;
				}
				if (/authenticated client|pass-cli login|no session/i.test(stderr)) {
					reject(new NotLoggedInError());
					return;
				}
				if ((error as NodeJS.ErrnoException).code === "ENOENT") {
					reject(new Error("pass-cli is not installed (AUR: proton-pass-cli-bin)"));
					return;
				}
				reject(new Error(stderr.trim().split("\n").pop() || error.message));
			},
		);
	});
}
