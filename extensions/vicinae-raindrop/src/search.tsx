import {
	Action,
	ActionPanel,
	Cache,
	Clipboard,
	closeMainWindow,
	getPreferenceValues,
	Icon,
	List,
	showHUD,
	showToast,
	Toast,
} from "@vicinae/api";
import { useEffect, useMemo, useState } from "react";
import { appLink, type Bookmark, InvalidTokenError, loadBookmarks, MissingTokenError, openLink } from "./raindrop";

const SETUP = "Create a test token under app.raindrop.io → Settings → Integrations, then run ./scripts/set-raindrop-token.sh in the dotfiles repository.";

const cache = new Cache();
const CACHE_KEY = "bookmarks-v2";
cache.remove("bookmarks-v1");
const FETCHED_KEY = "fetched-at";
// Raindrop.io allows 120 requests a minute and a refresh costs one per 50
// bookmarks, so opening again within this window uses the cache; Ctrl+R
// always refreshes.
const FRESH_FOR_MS = 5 * 60 * 1000;

type Scope = "private" | "work" | "all";
type Settings = { defaultScope?: Scope; workGroup?: string };

const SCOPES: { value: Scope; title: string; icon: Icon }[] = [
	{ value: "private", title: "Private", icon: Icon.House },
	{ value: "work", title: "Work", icon: Icon.Building },
	{ value: "all", title: "All Bookmarks", icon: Icon.Link },
];

// An action stops the background refresh, because parsing and re-rendering
// every bookmark would hold the action up.
let refreshing: AbortController | undefined;

function cachedBookmarks(): Bookmark[] | undefined {
	const stored = cache.get(CACHE_KEY);
	if (!stored) return undefined;
	try {
		return JSON.parse(stored) as Bookmark[];
	} catch {
		return undefined;
	}
}

async function open(link: string, role?: "private" | "work"): Promise<void> {
	refreshing?.abort();
	openLink(link, role, (error) => {
		void showToast({
			style: Toast.Style.Failure,
			title: "url-router could not start",
			message: `${error.message}; run chezmoi apply`,
		});
	});
	await closeMainWindow();
}

async function copy(text: string, what: string): Promise<void> {
	refreshing?.abort();
	await Clipboard.copy(text);
	await showHUD(`${what} copied`);
}

// Vicinae's own filtering is not exposed, so the hint for hidden work
// bookmarks counts with a plain match: every typed word somewhere in the
// bookmark.
function matches(bookmark: Bookmark, search: string): boolean {
	const haystack = [bookmark.title, bookmark.domain, bookmark.collection, bookmark.link, ...bookmark.tags]
		.join(" ")
		.toLowerCase();
	return search
		.toLowerCase()
		.split(/\s+/)
		.filter(Boolean)
		.every((word) => haystack.includes(word));
}

function BookmarkItem({ bookmark, refresh }: { bookmark: Bookmark; refresh: () => void }) {
	// A bookmark in the work group opens in Work; the router decides for the
	// rest. Shift+Enter always opens in Private.
	const openWork = (
		<Action
			title="Open in Work"
			icon={Icon.Building}
			shortcut={{ modifiers: ["alt"], key: "return" }}
			onAction={() => open(bookmark.link, "work")}
		/>
	);
	return (
		<List.Item
			title={bookmark.title}
			subtitle={bookmark.domain}
			icon={bookmark.work ? Icon.Building : Icon.Link}
			keywords={[bookmark.domain, bookmark.collection, ...bookmark.tags, bookmark.link]}
			accessories={[
				...bookmark.tags.slice(0, 2).map((tag) => ({ tag: `#${tag}` })),
				{ text: bookmark.collection },
			]}
			actions={
				<ActionPanel title={bookmark.title}>
					{bookmark.work ? openWork : <Action title="Open" icon={Icon.Link} onAction={() => open(bookmark.link)} />}
					<Action title="Open in Private" icon={Icon.House} onAction={() => open(bookmark.link, "private")} />
					{!bookmark.work && openWork}
					<Action
						title="Copy URL"
						icon={Icon.CopyClipboard}
						shortcut={{ modifiers: ["ctrl"], key: "x" }}
						onAction={() => copy(bookmark.link, "URL")}
					/>
					<Action
						title="Copy Title"
						icon={Icon.CopyClipboard}
						shortcut={{ modifiers: ["ctrl", "shift"], key: "x" }}
						onAction={() => copy(bookmark.title, "Title")}
					/>
					<Action title="Open in Raindrop" icon={Icon.AppWindow} onAction={() => open(appLink(bookmark))} />
					<Action
						title="Refresh Bookmarks"
						icon={Icon.ArrowClockwise}
						shortcut={{ modifiers: ["ctrl"], key: "r" }}
						onAction={refresh}
					/>
				</ActionPanel>
			}
		/>
	);
}

type Problem = "token" | "invalid" | undefined;

export default function Search() {
	const settings = getPreferenceValues<Settings>();
	const workGroup = settings.workGroup?.trim() || "Werk";
	const [bookmarks, setBookmarks] = useState<Bookmark[] | undefined>(cachedBookmarks);
	const [loading, setLoading] = useState(true);
	const [problem, setProblem] = useState<Problem>();
	const [filter, setFilter] = useState(`scope:${settings.defaultScope ?? "private"}`);
	const [searchText, setSearchText] = useState("");
	const [generation, setGeneration] = useState(0);
	const refresh = useMemo(() => () => setGeneration((value) => value + 1), []);

	useEffect(() => {
		// The work flags depend on the work group, so a cache from another group
		// name is refreshed at once.
		const fetched = cache.get(FETCHED_KEY)?.split(" ") ?? [];
		const fresh = Date.now() - Number(fetched[0] ?? 0) < FRESH_FOR_MS && fetched.slice(1).join(" ") === workGroup;
		if (generation === 0 && bookmarks && fresh) {
			setLoading(false);
			return;
		}
		let current = true;
		const controller = new AbortController();
		refreshing = controller;
		setLoading(true);
		loadBookmarks(workGroup, controller.signal)
			.then(({ bookmarks: loaded, groupFound }) => {
				if (!current) return;
				setProblem(undefined);
				cache.set(FETCHED_KEY, `${Date.now()} ${workGroup}`);
				if (!groupFound)
					void showToast({
						style: Toast.Style.Failure,
						title: `No Raindrop.io group named ${workGroup}`,
						message: "Every bookmark counts as private; set Work group in the extension preferences.",
					});
				const serialized = JSON.stringify(loaded);
				if (serialized === cache.get(CACHE_KEY)) return;
				cache.set(CACHE_KEY, serialized);
				setBookmarks(loaded);
			})
			.catch((error) => {
				if (!current || controller.signal.aborted) return;
				if (error instanceof MissingTokenError || error instanceof InvalidTokenError) {
					setProblem(error instanceof MissingTokenError ? "token" : "invalid");
					void showToast({ style: Toast.Style.Failure, title: error.message, message: SETUP });
				} else
					void showToast({
						style: Toast.Style.Failure,
						title: "Could not refresh Raindrop",
						message: String((error as Error).message ?? error),
					});
			})
			.finally(() => current && setLoading(false));
		return () => {
			current = false;
			controller.abort();
		};
	}, [generation]);

	const collections = useMemo(() => {
		const found = new Map<number, { title: string; work: boolean }>();
		for (const bookmark of bookmarks ?? []) found.set(bookmark.collectionId, { title: bookmark.collection, work: bookmark.work });
		return [...found.entries()].sort((a, b) => a[1].title.localeCompare(b[1].title));
	}, [bookmarks]);

	const inFilter = (bookmark: Bookmark): boolean => {
		if (filter === "scope:all") return true;
		if (filter === "scope:private") return !bookmark.work;
		if (filter === "scope:work") return bookmark.work;
		return `collection:${bookmark.collectionId}` === filter;
	};
	const visible = useMemo(() => (bookmarks ?? []).filter(inFilter), [bookmarks, filter]);

	const hiddenWork = useMemo(
		() =>
			filter === "scope:private" && searchText.trim() !== ""
				? (bookmarks ?? []).filter((bookmark) => bookmark.work && matches(bookmark, searchText)).length
				: 0,
		[bookmarks, filter, searchText],
	);

	if (problem && !bookmarks) {
		return (
			<List>
				<List.EmptyView
					icon={Icon.Key}
					title={problem === "token" ? "No Raindrop.io token yet" : "Raindrop.io rejected the token"}
					description={SETUP}
				/>
			</List>
		);
	}

	return (
		<List
			isLoading={loading}
			filtering
			onSearchTextChange={setSearchText}
			searchBarPlaceholder="Search bookmarks"
			searchBarAccessory={
				<List.Dropdown tooltip="Scope or collection" value={filter} onChange={setFilter}>
					{SCOPES.map((scope) => (
						<List.Dropdown.Item key={scope.value} title={scope.title} value={`scope:${scope.value}`} icon={scope.icon} />
					))}
					{[false, true].map((work) => (
						<List.Dropdown.Section key={String(work)} title={work ? "Work collections" : "Private collections"}>
							{collections
								.filter(([, collection]) => collection.work === work)
								.map(([id, collection]) => (
									<List.Dropdown.Item key={id} title={collection.title} value={`collection:${id}`} icon={Icon.Folder} />
								))}
						</List.Dropdown.Section>
					))}
				</List.Dropdown>
			}
		>
			<List.Section>
				{visible.map((bookmark) => (
					<BookmarkItem key={bookmark.id} bookmark={bookmark} refresh={refresh} />
				))}
			</List.Section>
			{hiddenWork > 0 && (
				<List.Section title="Hidden">
					<List.Item
						title={`${hiddenWork} ${hiddenWork === 1 ? "match" : "matches"} in Work`}
						subtitle="Show work bookmarks"
						icon={Icon.Building}
						keywords={[searchText]}
						actions={
							<ActionPanel>
								<Action title="Show Work Bookmarks" icon={Icon.Building} onAction={() => setFilter("scope:work")} />
							</ActionPanel>
						}
					/>
				</List.Section>
			)}
		</List>
	);
}
