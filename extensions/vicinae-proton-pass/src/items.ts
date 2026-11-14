import { parseJson, passCli } from "./pass-cli";

export type ItemType = "Login" | "Alias" | "CreditCard" | "Note" | "Wifi" | "Identity" | "SshKey" | "Custom";

// Only what the list shows and searches: never a password, code, note or
// card field, because this is what gets cached on disk.
export type Entry = {
	id: string;
	shareId: string;
	vault: string;
	type: ItemType;
	title: string;
	account?: string;
	urls: string[];
	hasPassword: boolean;
	hasTotp: boolean;
};

type RawItem = {
	id: string;
	share_id: string;
	alias_email?: string;
	content: {
		title: string;
		content: Record<string, unknown>;
	};
};

type RawLogin = {
	email?: string;
	username?: string;
	password?: string;
	urls?: string[];
	totp_uri?: string;
};

function toEntry(item: RawItem, vault: string): Entry {
	const type = (Object.keys(item.content.content)[0] ?? "Custom") as ItemType;
	const entry: Entry = {
		id: item.id,
		shareId: item.share_id,
		vault,
		type,
		title: item.content.title,
		urls: [],
		hasPassword: false,
		hasTotp: false,
	};
	if (type === "Login") {
		const login = (item.content.content.Login ?? {}) as RawLogin;
		entry.account = login.username || login.email || undefined;
		entry.urls = (login.urls ?? []).filter(Boolean);
		entry.hasPassword = Boolean(login.password);
		entry.hasTotp = Boolean(login.totp_uri);
	} else if (type === "Alias") {
		entry.account = item.alias_email || undefined;
	}
	return entry;
}

export async function loadEntries(): Promise<Entry[]> {
	const vaults = parseJson<{ vaults: { name: string; share_id: string }[] }>(
		await passCli(["vault", "list", "--output", "json"]),
	);
	const perVault = await Promise.all(
		vaults.vaults.map(async (vault) => {
			const listing = parseJson<{ items: RawItem[] }>(
				await passCli([
					"item",
					"list",
					"--share-id",
					vault.share_id,
					"--filter-state",
					"active",
					"--show-secrets",
					"--output",
					"json",
				]),
			);
			return listing.items.map((item) => toEntry(item, vault.name));
		}),
	);
	return perVault.flat().sort((a, b) => a.title.localeCompare(b.title));
}

export async function readPassword(entry: Entry): Promise<string> {
	const output = await passCli(["item", "view", "--share-id", entry.shareId, "--item-id", entry.id, "--field", "password"]);
	return output.replace(/\r?\n$/, "");
}

export async function readTotp(entry: Entry): Promise<string> {
	const output = await passCli(["item", "totp", "--share-id", entry.shareId, "--item-id", entry.id, "--output", "json"]);
	const code = parseJson<{ totp?: string }>(output).totp;
	if (!code) throw new Error("This item has no one-time code");
	return code;
}
