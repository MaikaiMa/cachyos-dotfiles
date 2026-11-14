import { existsSync, readdirSync, readFileSync } from "node:fs";
import { homedir } from "node:os";
import { isAbsolute, join } from "node:path";

export type BrowserChoice = {
	id: string;
	title: string;
	subtitle?: string;
	icon?: string;
	args: string[];
};

const home = homedir();
const dataHome = process.env.XDG_DATA_HOME || join(home, ".local/share");
const configHome = process.env.XDG_CONFIG_HOME || join(home, ".config");
const APPLICATION_DIRS = [
	join(dataHome, "applications"),
	join(dataHome, "flatpak/exports/share/applications"),
	"/var/lib/flatpak/exports/share/applications",
	...(process.env.XDG_DATA_DIRS || "/usr/local/share:/usr/share").split(":").map((dir) => join(dir, "applications")),
];

const FIREFOX_PROFILES: Record<string, string[]> = {
	"zen.desktop": [join(configHome, "zen"), join(home, ".zen")],
	"firefox.desktop": [join(configHome, "mozilla/firefox"), join(home, ".mozilla/firefox")],
	"librewolf.desktop": [join(configHome, "librewolf/librewolf"), join(home, ".librewolf")],
};

const CHROMIUM_PROFILES: Record<string, string> = {
	"chromium.desktop": join(configHome, "chromium"),
	"brave-browser.desktop": join(configHome, "BraveSoftware/Brave-Browser"),
	"google-chrome.desktop": join(configHome, "google-chrome"),
	"vivaldi-stable.desktop": join(configHome, "vivaldi"),
};

type DesktopEntry = { id: string; name: string; icon?: string; exec: string[] };

// Splits an Exec value as the Desktop Entry spec quotes it and drops the
// field codes and Flatpak's @@ markers; the router adds the link itself.
// The spec escapes twice: once as a string value, once inside quotes.
function execArgs(raw: string): string[] {
	const STRING_ESCAPES: Record<string, string> = { s: " ", n: "\n", t: "\t", r: "\r", "\\": "\\" };
	const exec = raw.replace(/\\(.)/g, (whole, char: string) => STRING_ESCAPES[char] ?? whole);
	const args: string[] = [];
	let current = "";
	let quoted = false;
	let started = false;
	for (let index = 0; index < exec.length; index++) {
		const char = exec[index];
		if (quoted && char === "\\" && index + 1 < exec.length) {
			current += exec[++index];
		} else if (char === '"') {
			quoted = !quoted;
			started = true;
		} else if (!quoted && /\s/.test(char)) {
			if (started) args.push(current);
			current = "";
			started = false;
		} else {
			current += char;
			started = true;
		}
	}
	if (started) args.push(current);
	return args.filter((arg) => !/^%[fFuUickdDnNvm]$/.test(arg) && arg !== "@@" && arg !== "@@u").map((arg) => arg.replace(/%%/g, "%"));
}

function readEntry(path: string, id: string): DesktopEntry | undefined {
	const values: Record<string, string> = {};
	let inMain = false;
	for (const line of readFileSync(path, "utf8").split("\n")) {
		if (line.startsWith("[")) inMain = line.trim() === "[Desktop Entry]";
		else if (inMain) {
			const at = line.indexOf("=");
			if (at > 0) values[line.slice(0, at).trim()] ??= line.slice(at + 1).trim();
		}
	}
	if (values.NoDisplay === "true" || values.Hidden === "true") return undefined;
	if (!(values.MimeType ?? "").split(";").includes("x-scheme-handler/https")) return undefined;
	if (!values.Exec || !values.Name) return undefined;
	const exec = execArgs(values.Exec);
	if (exec.length === 0 || /(^|\/)(url-router|xdg-open)$/.test(exec[0])) return undefined;
	return { id, name: values.Name, icon: values.Icon, exec };
}

function desktopEntries(): DesktopEntry[] {
	const seen = new Map<string, DesktopEntry>();
	for (const dir of APPLICATION_DIRS) {
		let files: string[];
		try {
			files = readdirSync(dir);
		} catch {
			continue;
		}
		for (const file of files) {
			if (!file.endsWith(".desktop") || seen.has(file)) continue;
			try {
				const entry = readEntry(join(dir, file), file);
				seen.set(file, entry ?? ({ id: file } as DesktopEntry));
			} catch {
				// An unreadable desktop file is skipped.
			}
		}
	}
	return [...seen.values()].filter((entry) => entry.exec);
}

function firefoxProfiles(dirs: string[]): { name: string; path: string }[] {
	const dir = dirs.find((candidate) => existsSync(join(candidate, "profiles.ini")));
	if (!dir) return [];
	const profiles: { name: string; path: string }[] = [];
	let section: Record<string, string> | undefined;
	const flush = () => {
		if (section?.Name && section.Path) {
			const path = section.IsRelative === "0" || isAbsolute(section.Path) ? section.Path : join(dir, section.Path);
			profiles.push({ name: section.Name, path });
		}
	};
	for (const line of readFileSync(join(dir, "profiles.ini"), "utf8").split("\n")) {
		if (line.startsWith("[")) {
			flush();
			section = /^\[Profile\d+\]/.test(line) ? {} : undefined;
		} else if (section) {
			const at = line.indexOf("=");
			if (at > 0) section[line.slice(0, at).trim()] = line.slice(at + 1).trim();
		}
	}
	flush();
	return profiles;
}

function chromiumProfiles(dir: string): { name: string; directory: string }[] {
	try {
		const state = JSON.parse(readFileSync(join(dir, "Local State"), "utf8")) as {
			profile?: { info_cache?: Record<string, { name?: string }> };
		};
		return Object.entries(state.profile?.info_cache ?? {}).map(([directory, info]) => ({
			directory,
			name: info.name || directory,
		}));
	} catch {
		return [];
	}
}

export function browserChoices(): BrowserChoice[] {
	const choices: BrowserChoice[] = [];
	for (const entry of desktopEntries().sort((a, b) => a.name.localeCompare(b.name))) {
		choices.push({ id: entry.id, title: entry.name, subtitle: "Default profile", icon: entry.icon, args: entry.exec });
		const firefox = FIREFOX_PROFILES[entry.id];
		if (firefox) {
			for (const profile of firefoxProfiles(firefox)) {
				choices.push({
					id: `${entry.id}#${profile.path}`,
					title: entry.name,
					subtitle: `Profile ${profile.name}`,
					icon: entry.icon,
					args: [...entry.exec, "-profile", profile.path],
				});
			}
		}
		const chromium = CHROMIUM_PROFILES[entry.id];
		if (chromium) {
			for (const profile of chromiumProfiles(chromium)) {
				choices.push({
					id: `${entry.id}#${profile.directory}`,
					title: entry.name,
					subtitle: `Profile ${profile.name}`,
					icon: entry.icon,
					args: [...entry.exec, `--profile-directory=${profile.directory}`],
				});
			}
		}
	}
	return choices;
}

// The router splits on tabs when a line has one, so arguments with spaces
// survive; otherwise the readable space-separated form is written.
export function commandLine(args: string[]): string {
	return args.some((arg) => /\s/.test(arg)) ? args.join("\t") : args.join(" ");
}

export function commandArgs(line: string): string[] {
	return (line.includes("\t") ? line.split("\t") : line.trim().split(/\s+/)).filter(Boolean);
}
