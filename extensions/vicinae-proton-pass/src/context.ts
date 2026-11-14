import { BrowserExtension, WindowManagement } from "@vicinae/api";
import type { Entry } from "./items";

export type Context = {
	label: string;
	matches: (entry: Entry) => boolean;
};

const BROWSERS = /zen|firefox|librewolf|chrom|brave/i;
const NOISE = new Set(["the", "and", "app", "desktop", "web", "browser", "mozilla", "zen", "firefox", "new", "tab"]);

function hostOf(url: string): string | undefined {
	try {
		const parsed = new URL(url.includes("://") ? url : `https://${url}`);
		return parsed.hostname.replace(/^www\./, "").toLowerCase() || undefined;
	} catch {
		return undefined;
	}
}

// Suffixes under which unrelated sites live side by side; for these the site
// is the last three labels instead of two.
const SHARED_SUFFIXES = new Set(["co.uk", "org.uk", "ac.uk", "com.au", "co.nz", "github.io", "gitlab.io", "netlify.app", "vercel.app", "pages.dev"]);

// So login.example.com and example.com match each other.
function siteOf(host: string): string {
	const labels = host.split(".");
	const length = SHARED_SUFFIXES.has(labels.slice(-2).join(".")) ? 3 : 2;
	return labels.slice(-length).join(".");
}

async function activeTabHost(): Promise<string | undefined> {
	const tabs = await BrowserExtension.getTabs();
	const active = tabs.filter((tab) => tab.active);
	if (active.length !== 1) return undefined;
	return hostOf(active[0].url);
}

function words(text: string): string[] {
	return text
		.toLowerCase()
		.split(/[^a-z0-9]+/)
		.filter((word) => word.length > 2 && !NOISE.has(word));
}

export async function readContext(): Promise<Context | undefined> {
	const window = await WindowManagement.getActiveWindow().catch(() => undefined);
	if (!window) return undefined;
	const app = `${window.application?.id ?? ""} ${window.application?.name ?? ""}`;

	if (BROWSERS.test(app)) {
		const host = await activeTabHost().catch(() => undefined);
		if (!host) return undefined;
		const site = siteOf(host);
		return {
			label: host,
			matches: (entry) => entry.urls.some((url) => {
				const entryHost = hostOf(url);
				return entryHost !== undefined && siteOf(entryHost) === site;
			}),
		};
	}

	const appName = window.application?.name;
	if (!appName) return undefined;
	const appWords = new Set(words(appName));
	if (appWords.size === 0) return undefined;
	return {
		label: appName,
		matches: (entry) => words(entry.title).some((word) => appWords.has(word)),
	};
}
