import { execFile } from "node:child_process";
import { chmodSync, mkdirSync, readFileSync, realpathSync, renameSync, rmSync, statSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

export type Role = "private" | "work";

export const ROLE_TITLES: Record<Role, string> = { private: "Private", work: "Work" };

export type Rule = {
	line: number;
	role: string;
	pattern: string;
	regex: boolean;
};

const configDir = join(process.env.XDG_CONFIG_HOME || join(homedir(), ".config"), "url-router");
export const rulesFile = join(configDir, "rules");
export const browsersFile = join(configDir, "browsers");
const router = join(homedir(), ".local/bin/url-router");

function readLines(file: string): string[] {
	try {
		return readFileSync(file, "utf8").replace(/\r/g, "").split("\n");
	} catch (error) {
		if ((error as NodeJS.ErrnoException).code === "ENOENT") return [];
		throw error;
	}
}

function targetOf(file: string): string {
	try {
		return realpathSync(file);
	} catch {
		return file;
	}
}

// Write to a temporary file and rename it over the real file (through a
// symlink, keeping its mode), so the router never reads a half written file.
function writeLines(file: string, lines: string[]): void {
	mkdirSync(configDir, { recursive: true });
	const target = targetOf(file);
	const text = `${lines.join("\n").replace(/\n+$/, "")}\n`;
	const temporary = `${target}.tmp-${process.pid}`;
	try {
		writeFileSync(temporary, text, "utf8");
		try {
			chmodSync(temporary, statSync(target).mode & 0o777);
		} catch {
			// A new file keeps the default mode.
		}
		renameSync(temporary, target);
	} catch (error) {
		rmSync(temporary, { force: true });
		throw error;
	}
}

function isRuleLine(line: string): boolean {
	const trimmed = line.trim();
	return trimmed !== "" && !trimmed.startsWith("#") && trimmed.split(/\s+/).length >= 2;
}

function parseRule(text: string, line: number): Rule | undefined {
	if (!isRuleLine(text)) return undefined;
	const [rawRole, pattern] = text.trim().split(/\s+/);
	const regex = rawRole.startsWith("re:");
	return { line, role: regex ? rawRole.slice(3) : rawRole, pattern, regex };
}

function sameRule(a: Rule, b: Rule): boolean {
	return a.role === b.role && a.pattern === b.pattern && a.regex === b.regex;
}

export function readRules(): Rule[] {
	return readLines(rulesFile).flatMap((text, line) => parseRule(text, line) ?? []);
}

// The list on screen can be older than the file (a hand edit in between), so
// an edit finds its rule again by content before it touches any line.
function locate(lines: string[], rule: Rule): number {
	const atLine = parseRule(lines[rule.line] ?? "", rule.line);
	if (atLine && sameRule(atLine, rule)) return rule.line;
	const matches = lines.flatMap((text, line) => {
		const parsed = parseRule(text, line);
		return parsed && sameRule(parsed, rule) ? [line] : [];
	});
	if (matches.length !== 1) throw new Error("The rules file changed; reopen Router Rules and try again");
	return matches[0];
}

function ruleText(role: string, pattern: string, regex = false): string {
	const field = regex ? `re:${role}` : role;
	return `${field.padEnd(8)} ${pattern}`;
}

// A new rule goes above every other rule, so it wins; an existing rule with
// the same pattern is replaced instead of kept further down.
export function addRule(role: Role, pattern: string): void {
	const lines = readLines(rulesFile).filter((text) => {
		if (!isRuleLine(text)) return true;
		const [rawRole, existing] = text.trim().split(/\s+/);
		return rawRole.startsWith("re:") || existing !== pattern;
	});
	const firstRule = lines.findIndex(isRuleLine);
	const at = firstRule === -1 ? lines.length : firstRule;
	lines.splice(at, 0, ruleText(role, pattern));
	writeLines(rulesFile, lines);
}

export function removeRule(rule: Rule): void {
	const lines = readLines(rulesFile);
	lines.splice(locate(lines, rule), 1);
	writeLines(rulesFile, lines);
}

export function setRuleRole(rule: Rule, role: string): void {
	const lines = readLines(rulesFile);
	lines[locate(lines, rule)] = ruleText(role, rule.pattern, rule.regex);
	writeLines(rulesFile, lines);
}

export function moveRule(rule: Rule, direction: -1 | 1): void {
	const lines = readLines(rulesFile);
	const at = locate(lines, rule);
	const ruleLines = lines.flatMap((text, line) => (isRuleLine(text) ? [line] : []));
	const other = ruleLines[ruleLines.indexOf(at) + direction];
	if (other === undefined) return;
	[lines[at], lines[other]] = [lines[other], lines[at]];
	writeLines(rulesFile, lines);
}

function hostOf(pattern: string): string {
	return pattern.split("/")[0].toLowerCase().replace(/^www\./, "");
}

// Rules for the same host or a subdomain of it with another role, which a new
// rule on top now overrides.
export function overriddenBy(role: Role, pattern: string): Rule[] {
	const host = hostOf(pattern);
	return readRules().filter((rule) => {
		if (rule.regex || rule.role === role || rule.pattern === pattern) return false;
		const other = hostOf(rule.pattern);
		return (other === host || other.endsWith(`.${host}`)) && (!pattern.includes("/") || rule.pattern.startsWith(pattern.replace(/\*$/, "")));
	});
}

export function readBrowsers(): Partial<Record<Role, string>> {
	const browsers: Partial<Record<Role, string>> = {};
	for (const text of readLines(browsersFile)) {
		const match = /^(private|work)=(.*)$/.exec(text);
		if (match) browsers[match[1] as Role] ??= match[2];
	}
	return browsers;
}

export function setBrowser(role: Role, command: string): void {
	const lines = readLines(browsersFile);
	const at = lines.findIndex((text) => text.startsWith(`${role}=`));
	if (at === -1) lines.push(`${role}=${command}`);
	else lines[at] = `${role}=${command}`;
	writeLines(browsersFile, lines);
}

export function currentRole(url: string): Promise<string> {
	return new Promise((resolve, reject) => {
		execFile(router, ["--role", url], { timeout: 5000 }, (error, stdout) => {
			if (error) reject(new Error("url-router is not installed; run chezmoi apply"));
			else resolve(stdout.trim());
		});
	});
}
