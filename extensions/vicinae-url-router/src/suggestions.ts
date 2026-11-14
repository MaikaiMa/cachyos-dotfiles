// Suffixes under which unrelated sites live side by side; for these the site
// is the last three labels instead of two.
const SHARED_SUFFIXES = new Set([
	"co.uk",
	"org.uk",
	"ac.uk",
	"com.au",
	"co.nz",
	"co.jp",
	"com.br",
	"github.io",
	"gitlab.io",
	"netlify.app",
	"vercel.app",
	"pages.dev",
	"web.app",
	"firebaseapp.com",
	"herokuapp.com",
	"azurewebsites.net",
	"onrender.com",
	"fly.dev",
]);

export type Suggestion = {
	pattern: string;
	description: string;
};

export function toUrl(input: string): URL | undefined {
	const text = input.trim();
	if (!text || /\s/.test(text)) return undefined;
	try {
		const url = new URL(/^[a-z][a-z0-9+.-]*:\/\//i.test(text) ? text : `https://${text}`);
		if (url.protocol !== "http:" && url.protocol !== "https:") return undefined;
		if (!url.hostname.includes(".")) return undefined;
		return url;
	} catch {
		return undefined;
	}
}

function isAddress(host: string): boolean {
	return /^\d+(\.\d+){3}$/.test(host) || host.startsWith("[");
}

function siteOf(host: string): string {
	const labels = host.split(".");
	const length = SHARED_SUFFIXES.has(labels.slice(-2).join(".")) ? 3 : 2;
	return labels.slice(-length).join(".");
}

// Narrow to broad: an issue-key project (ABC-123 → ABC-*), the first path
// segment, the host, and the whole site. url.hostname is the punycode form;
// links that arrive with a Unicode host do not match these rules.
export function suggestionsFor(url: URL): Suggestion[] {
	const host = url.hostname.toLowerCase().replace(/^www\./, "").replace(/\.$/, "");
	const segments = url.pathname.split("/").filter(Boolean);
	const suggestions: Suggestion[] = [];

	const keyAt = segments.findIndex((segment) => /^[A-Z][A-Z0-9]+-\d+$/.test(segment));
	if (keyAt !== -1) {
		const project = segments[keyAt].replace(/\d+$/, "");
		const prefix = segments.slice(0, keyAt).join("/");
		suggestions.push({
			pattern: `${host}/${prefix ? `${prefix}/` : ""}${project}*`,
			description: `Project ${project.slice(0, -1)} on this host`,
		});
	}
	if (segments.length > 0) {
		suggestions.push({ pattern: `${host}/${segments[0]}/*`, description: `Everything under /${segments[0]} on this host` });
	}
	suggestions.push({ pattern: host, description: "This host and its subdomains" });
	const site = isAddress(host) ? host : siteOf(host);
	if (site !== host) suggestions.push({ pattern: site, description: "The whole site and all its subdomains" });

	const seen = new Set<string>();
	return suggestions.filter((suggestion) => !seen.has(suggestion.pattern) && seen.add(suggestion.pattern));
}
