import { execFile, spawn } from "node:child_process";
import { homedir } from "node:os";
import { join } from "node:path";

export class MissingTokenError extends Error {
	constructor() {
		super("No Raindrop.io token in GNOME Keyring");
	}
}

export class InvalidTokenError extends Error {
	constructor() {
		super("Raindrop.io rejected the token");
	}
}

export class KeyringError extends Error {}

export class RateLimitError extends Error {
	constructor(seconds: number) {
		super(`Raindrop.io limits requests; try again in ${seconds} s`);
	}
}

// Only what the list shows and searches; bookmarks are not secret, but the
// token is never cached.
export type Bookmark = {
	id: number;
	title: string;
	link: string;
	domain: string;
	tags: string[];
	collectionId: number;
	collection: string;
	work: boolean;
};

const API = "https://api.raindrop.io/rest/v1";
const PAGE_SIZE = 50;

// The token lives in GNOME Keyring like the other application tokens
// (ADR-0012), stored with scripts/set-raindrop-token.sh. secret-tool exits 1
// with no output when there is no such item; anything else is the keyring.
export function readToken(): Promise<string> {
	return new Promise((resolve, reject) => {
		execFile("secret-tool", ["lookup", "service", "raindrop.io"], { timeout: 10_000 }, (error, stdout) => {
			const token = stdout.trim();
			if (!error && token) resolve(token);
			else if ((error as NodeJS.ErrnoException | null)?.code === "ENOENT")
				reject(new KeyringError("secret-tool is not installed (pacman: libsecret)"));
			else if (error?.killed) reject(new KeyringError("GNOME Keyring did not answer; is it unlocked?"));
			else reject(new MissingTokenError());
		});
	});
}

async function get<T>(token: string, path: string, signal: AbortSignal): Promise<T> {
	const response = await fetch(`${API}${path}`, { headers: { Authorization: `Bearer ${token}` }, signal });
	if (response.status === 401) throw new InvalidTokenError();
	if (response.status === 429) throw new RateLimitError(Number(response.headers.get("retry-after")) || 60);
	if (!response.ok) throw new Error(`Raindrop.io answered ${response.status} for ${path.split("?")[0]}`);
	return (await response.json()) as T;
}

type RawCollection = { _id: number; title: string; parent?: { $id: number } };
type RawGroup = { title?: string; collections?: number[] };
type RawBookmark = {
	_id: number;
	title?: string;
	link: string;
	domain?: string;
	tags?: string[];
	collection?: { $id: number };
	collectionId?: number;
};

type Collections = { titles: Map<number, string>; isWork: (id: number) => boolean; groupFound: boolean };

// Raindrop's sidebar groups hold root collections; a collection belongs to the
// work group when its root collection is in the group named workGroup.
async function loadCollections(token: string, workGroup: string, signal: AbortSignal): Promise<Collections> {
	const [root, children, user] = await Promise.all([
		get<{ items: RawCollection[] }>(token, "/collections", signal),
		get<{ items: RawCollection[] }>(token, "/collections/childrens", signal),
		get<{ user: { groups?: RawGroup[] } }>(token, "/user", signal),
	]);
	const titles = new Map<number, string>([[-1, "Unsorted"]]);
	const parents = new Map<number, number>();
	for (const collection of [...root.items, ...children.items]) {
		titles.set(collection._id, collection.title);
		if (collection.parent) parents.set(collection._id, collection.parent.$id);
	}
	const wanted = workGroup.trim().toLowerCase();
	const groups = (user.user.groups ?? []).filter((group) => group.title?.trim().toLowerCase() === wanted);
	const workRoots = new Set(groups.flatMap((group) => group.collections ?? []));
	// Walks up from any collection id, also one missing from both lists (a
	// shared collection in the sidebar group), stopping at a cycle.
	const isWork = (id: number): boolean => {
		let current = id;
		for (let depth = 0; depth < 50; depth++) {
			if (workRoots.has(current)) return true;
			const parent = parents.get(current);
			if (parent === undefined) return false;
			current = parent;
		}
		return false;
	};
	return { titles, isWork, groupFound: groups.length > 0 };
}

function domainOf(bookmark: RawBookmark): string {
	if (bookmark.domain) return bookmark.domain.replace(/^www\./, "");
	try {
		return new URL(bookmark.link).hostname.replace(/^www\./, "");
	} catch {
		return "";
	}
}

// Collection 0 is every bookmark outside the trash; pages are fetched until
// a short page, at most 20,000 bookmarks.
export type Loaded = { bookmarks: Bookmark[]; groupFound: boolean };

export async function loadBookmarks(workGroup: string, signal: AbortSignal): Promise<Loaded> {
	const token = await readToken();
	const { titles, isWork, groupFound } = await loadCollections(token, workGroup, signal);
	// Offset paging shifts when a bookmark is added during the refresh, so
	// bookmarks are keyed by id.
	const bookmarks = new Map<number, Bookmark>();
	for (let page = 0; page < 400; page++) {
		const result = await get<{ items: RawBookmark[] }>(
			token,
			`/raindrops/0?perpage=${PAGE_SIZE}&page=${page}&sort=-created`,
			signal,
		);
		for (const raw of result.items) {
			const collectionId = raw.collection?.$id ?? raw.collectionId ?? -1;
			bookmarks.set(raw._id, {
				id: raw._id,
				title: raw.title || raw.link,
				link: raw.link,
				domain: domainOf(raw),
				tags: raw.tags ?? [],
				collectionId,
				collection: titles.get(collectionId) ?? "Unknown collection",
				work: isWork(collectionId),
			});
		}
		if (result.items.length < PAGE_SIZE) break;
	}
	return { bookmarks: [...bookmarks.values()], groupFound };
}

const router = join(homedir(), ".local/bin/url-router");

// url-router decides the browser, or opens in the given role; the launcher
// knows nothing about browsers itself (ADR-0032).
export function openLink(link: string, role: "private" | "work" | undefined, onError: (error: Error) => void): void {
	const args = role ? ["--as", role, link] : [link];
	const child = spawn(router, args, { detached: true, stdio: "ignore" });
	child.on("error", onError);
	child.unref();
}

export function appLink(bookmark: Bookmark): string {
	return `https://app.raindrop.io/my/${bookmark.collectionId}/item/${bookmark.id}/edit`;
}
