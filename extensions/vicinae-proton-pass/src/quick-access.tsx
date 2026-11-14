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
import { type Entry, type ItemType, loadEntries, readPassword, readTotp } from "./items";
import { NotLoggedInError } from "./pass-cli";

const cache = new Cache();
const CACHE_KEY = "entries-v1";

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

async function copySecret(read: () => Promise<string>, done: string): Promise<void> {
	try {
		await Clipboard.copy(await read(), { concealed: true });
		await showHUD(done);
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

function actionsFor(entry: Entry, refresh: () => void): ItemAction[] {
	const actions: ItemAction[] = [];
	if (entry.type === "Login") {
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
		if (entry.account) {
			const account = entry.account;
			actions.push({
				id: "account",
				title: "Copy Username or Email",
				icon: Icon.Person,
				shortcut: { modifiers: ["ctrl"], key: "u" },
				run: async () => {
					await Clipboard.copy(account);
					await showHUD("Copied");
				},
			});
		}
		if (entry.hasPassword) {
			actions.push({
				id: "password",
				title: "Copy Password",
				icon: Icon.Key,
				shortcut: { modifiers: ["ctrl"], key: "p" },
				run: () => copySecret(() => readPassword(entry), "Password copied"),
			});
		}
		if (entry.hasTotp) {
			actions.push({
				id: "totp",
				title: "Copy One-Time Code",
				icon: Icon.Fingerprint,
				shortcut: { modifiers: ["ctrl"], key: "o" },
				run: () => copySecret(() => readTotp(entry), "One-time code copied"),
			});
		}
	}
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
				entry.type === "Login" ? { text: entry.urls[0]?.replace(/^https?:\/\/(www\.)?/, "").split("/")[0] } : { tag: TYPE_NAMES[entry.type] },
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
		setLoading(true);
		loadEntries()
			.then((fresh) => {
				if (!current) return;
				cache.set(CACHE_KEY, JSON.stringify(fresh));
				setEntries(fresh);
				setNotLoggedIn(false);
			})
			.catch((error) => {
				if (!current) return;
				if (error instanceof NotLoggedInError) setNotLoggedIn(true);
				void showFailure(error);
			})
			.finally(() => current && setLoading(false));
		return () => {
			current = false;
		};
	}, [generation]);

	const suggested = useMemo(
		() => (context && entries && searchText === "" ? entries.filter(context.matches) : []),
		[context, entries, searchText],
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
		>
			{suggested.length > 0 && (
				<List.Section title={`For ${context?.label}`}>
					{suggested.map((entry) => (
						<EntryItem key={`suggested-${entry.shareId}/${entry.id}`} entry={entry} refresh={refresh} />
					))}
				</List.Section>
			)}
			<List.Section title={suggested.length > 0 ? "All Items" : undefined}>
				{(entries ?? []).map((entry) => (
					<EntryItem key={`${entry.shareId}/${entry.id}`} entry={entry} refresh={refresh} />
				))}
			</List.Section>
		</List>
	);
}
