import {
	Action,
	ActionPanel,
	Cache,
	Clipboard,
	Icon,
	type Keyboard,
	List,
	open,
	showHUD,
	showToast,
	Toast,
} from "@vicinae/api";
import { useEffect, useMemo, useState } from "react";
import { type Context, readContext } from "./context";
import { type Entry, type ItemType, loadEntries, readField } from "./items";
import { NotLoggedInError } from "./pass-cli";

const cache = new Cache();
const CACHE_KEY = "entries-v3";
for (const stale of ["entries-v1", "entries-v2"]) cache.remove(stale);

const TYPE_ICONS: Record<ItemType, Icon> = {
	Login: Icon.Key,
	Alias: Icon.Envelope,
	CreditCard: Icon.CreditCard,
	Note: Icon.Paragraph,
	Wifi: Icon.Wifi,
	Identity: Icon.Person,
	SshKey: Icon.Terminal,
	Custom: Icon.Box,
};

const TYPE_NAMES: Record<ItemType, string> = {
	Login: "Login",
	Alias: "Alias",
	CreditCard: "Card",
	Note: "Note",
	Wifi: "Wi-Fi",
	Identity: "Identity",
	SshKey: "SSH key",
	Custom: "Custom",
};

const TYPE_FILTERS: { type: ItemType; title: string }[] = [
	{ type: "Login", title: "Logins" },
	{ type: "Alias", title: "Aliases" },
	{ type: "Note", title: "Notes" },
	{ type: "CreditCard", title: "Cards" },
	{ type: "Identity", title: "Identities" },
	{ type: "Wifi", title: "Wi-Fi" },
	{ type: "SshKey", title: "SSH Keys" },
	{ type: "Custom", title: "Custom" },
];

const ALL_TYPES = "all";

// A copy stops the background refresh, because parsing and re-rendering the
// full item list would hold up the copy; a successful copy closes the window,
// otherwise Ctrl+R refreshes.
let refreshing: AbortController | undefined;

type ItemAction = {
	id: string;
	title: string;
	icon: Icon;
	shortcut?: Keyboard.Shortcut;
	label?: string;
	run: () => Promise<void>;
};

function cachedEntries(): Entry[] | undefined {
	const stored = cache.get(CACHE_KEY);
	if (!stored) return undefined;
	try {
		return JSON.parse(stored) as Entry[];
	} catch {
		return undefined;
	}
}

function webAddress(url: string): string {
	return url.includes("://") ? url : `https://${url}`;
}

// Everything is copied concealed, so nothing from Proton Pass reaches the
// clipboard history.
async function copyField(entry: Entry, key: string, title: string): Promise<void> {
	refreshing?.abort();
	try {
		const value = await readField(entry, key);
		if (value === undefined) {
			await showToast({ style: Toast.Style.Failure, title: `${title} is empty` });
			return;
		}
		await Clipboard.copy(value, { concealed: true });
		await showHUD(`${title} copied`);
	} catch (error) {
		await showFailure(error);
	}
}

async function showFailure(error: unknown): Promise<void> {
	await showToast({
		style: Toast.Style.Failure,
		title: error instanceof NotLoggedInError ? "Proton Pass CLI is not logged in" : "Proton Pass failed",
		message: error instanceof NotLoggedInError ? "Run pass-cli login in a terminal" : String((error as Error).message ?? error),
	});
}

const COPY_SHORTCUTS: Keyboard.Shortcut[] = [
	{ modifiers: ["ctrl"], key: "x" },
	{ modifiers: ["ctrl", "shift"], key: "x" },
	{ modifiers: ["ctrl", "alt"], key: "x" },
];

function actionsFor(entry: Entry, refresh: () => void): ItemAction[] {
	const actions: ItemAction[] = [];
	if (entry.urls.length > 0) {
		const url = webAddress(entry.urls[0]);
		actions.push({
			id: "browser",
			title: "Open in Browser",
			icon: Icon.Link,
			label: "Shift+Enter",
			run: () => open(url),
		});
	}
	entry.fields.forEach((field) => {
		actions.push({
			id: `copy-${field.key}`,
			title: `Copy ${field.title}`,
			icon: Icon.CopyClipboard,
			shortcut: COPY_SHORTCUTS[field.slot],
			run: () => copyField(entry, field.key, field.title),
		});
	});
	actions.push({
		id: "refresh",
		title: "Refresh Items",
		icon: Icon.ArrowClockwise,
		shortcut: { modifiers: ["ctrl"], key: "r" },
		run: async () => refresh(),
	});
	return actions;
}

function ActionItem({ action }: { action: ItemAction }) {
	return <Action title={action.title} icon={action.icon} shortcut={action.shortcut} onAction={action.run} />;
}

// Vicinae binds Enter to the first action of a list panel and Shift+Enter to
// the second, hiding the shortcut the second one had. Without a website the
// second slot goes to Refresh, so a copy action keeps its visible shortcut.
function secondSlot(actions: ItemAction[]): ItemAction[] {
	const second = actions.find((action) => action.id === "browser") ?? actions.find((action) => action.id === "refresh");
	return second ? [second, ...actions.filter((action) => action !== second)] : actions;
}

function EntryActionPanel({ entry, actions }: { entry: Entry; actions: ItemAction[] }) {
	return (
		<ActionPanel title={entry.title}>
			<Action.Push title="Show Actions" icon={Icon.ChevronRight} target={<ActionsView entry={entry} actions={actions} />} />
			{secondSlot(actions).map((action) => (
				<ActionItem key={action.id} action={action} />
			))}
		</ActionPanel>
	);
}

function shortcutText(action: ItemAction): string | undefined {
	if (action.label) return action.label;
	if (!action.shortcut) return undefined;
	const names: Record<string, string> = { ctrl: "Ctrl", shift: "Shift", alt: "Alt" };
	return [...action.shortcut.modifiers.map((modifier) => names[modifier] ?? modifier), action.shortcut.key.toUpperCase()].join("+");
}

function ActionsView({ entry, actions }: { entry: Entry; actions: ItemAction[] }) {
	return (
		<List navigationTitle={entry.title} searchBarPlaceholder={entry.title}>
			{actions.map((action) => (
				<List.Item
					key={action.id}
					title={action.title}
					icon={action.icon}
					accessories={[{ text: shortcutText(action) }]}
					actions={
						<ActionPanel title={entry.title}>
							<ActionItem action={action} />
							{secondSlot(actions.filter((other) => other !== action)).map((other) => (
								<ActionItem key={other.id} action={other} />
							))}
						</ActionPanel>
					}
				/>
			))}
		</List>
	);
}

function EntryItem({ entry, refresh }: { entry: Entry; refresh: () => void }) {
	const actions = useMemo(() => actionsFor(entry, refresh), [entry, refresh]);
	return (
		<List.Item
			title={entry.title}
			subtitle={entry.account}
			icon={TYPE_ICONS[entry.type] ?? Icon.Box}
			keywords={[entry.account ?? "", entry.vault, ...entry.urls].filter(Boolean)}
			accessories={[
				entry.type === "Login" ? { text: entry.urls[0]?.replace(/^https?:\/\/(www\.)?/, "").split("/")[0] } : { tag: TYPE_NAMES[entry.type] ?? entry.type },
				{ text: entry.vault },
			]}
			actions={<EntryActionPanel entry={entry} actions={actions} />}
		/>
	);
}

export default function QuickAccess() {
	const [entries, setEntries] = useState<Entry[] | undefined>(cachedEntries);
	const [loading, setLoading] = useState(true);
	const [notLoggedIn, setNotLoggedIn] = useState(false);
	const [context, setContext] = useState<Context>();
	const [searchText, setSearchText] = useState("");
	const [generation, setGeneration] = useState(0);
	const refresh = useMemo(() => () => setGeneration((value) => value + 1), []);

	useEffect(() => {
		readContext().then(setContext, () => undefined);
	}, []);

	useEffect(() => {
		let current = true;
		const controller = new AbortController();
		refreshing = controller;
		setLoading(true);
		loadEntries(controller.signal)
			.then((fresh) => {
				if (!current) return;
				setNotLoggedIn(false);
				const serialized = JSON.stringify(fresh);
				if (serialized === cache.get(CACHE_KEY)) return;
				cache.set(CACHE_KEY, serialized);
				setEntries(fresh);
			})
			.catch((error) => {
				if (!current || controller.signal.aborted) return;
				if (error instanceof NotLoggedInError) setNotLoggedIn(true);
				void showFailure(error);
			})
			.finally(() => current && setLoading(false));
		return () => {
			current = false;
			controller.abort();
		};
	}, [generation]);

	const [typeFilter, setTypeFilter] = useState(ALL_TYPES);
	const visible = useMemo(
		() => (entries ?? []).filter((entry) => typeFilter === ALL_TYPES || entry.type === typeFilter),
		[entries, typeFilter],
	);
	const presentTypes = useMemo(() => new Set((entries ?? []).map((entry) => entry.type)), [entries]);

	const suggested = useMemo(
		() => (context && searchText === "" ? visible.filter(context.matches) : []),
		[context, visible, searchText],
	);

	if (notLoggedIn && !entries) {
		return (
			<List>
				<List.EmptyView
					icon={Icon.Lock}
					title="Proton Pass CLI is not logged in"
					description="Run pass-cli login in a terminal, then open this again."
				/>
			</List>
		);
	}

	return (
		<List
			isLoading={loading}
			filtering
			onSearchTextChange={setSearchText}
			searchBarPlaceholder="Search Proton Pass"
			searchBarAccessory={
				<List.Dropdown tooltip="Item type" value={typeFilter} onChange={setTypeFilter}>
					<List.Dropdown.Item title="All Items" value={ALL_TYPES} icon={Icon.Box} />
					{TYPE_FILTERS.filter(({ type }) => presentTypes.has(type)).map(({ type, title }) => (
						<List.Dropdown.Item key={type} title={title} value={type} icon={TYPE_ICONS[type]} />
					))}
				</List.Dropdown>
			}
		>
			{suggested.length > 0 && (
				<List.Section title={`For ${context?.label}`}>
					{suggested.map((entry) => (
						<EntryItem key={`suggested-${entry.shareId}/${entry.id}`} entry={entry} refresh={refresh} />
					))}
				</List.Section>
			)}
			<List.Section title={suggested.length > 0 ? "All Items" : undefined}>
				{visible.map((entry) => (
					<EntryItem key={`${entry.shareId}/${entry.id}`} entry={entry} refresh={refresh} />
				))}
			</List.Section>
		</List>
	);
}
