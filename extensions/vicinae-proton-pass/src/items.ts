import { parseJson, passCli } from "./pass-cli";

export type ItemType = "Login" | "Alias" | "CreditCard" | "Note" | "Wifi" | "Identity" | "SshKey" | "Custom";

// slot is the field's place in its type's order, so a shortcut keeps its
// meaning when an earlier field of the item is empty.
export type Field = {
	key: string;
	title: string;
	slot: number;
};

// Only what the list shows and searches: titles, the login account, URLs and
// the names of the copyable fields, never a field value, because this is what
// gets cached on disk.
export type Entry = {
	id: string;
	shareId: string;
	vault: string;
	type: ItemType;
	title: string;
	account?: string;
	urls: string[];
	fields: Field[];
};

type FieldContent = { Text?: string; Hidden?: string; Totp?: string };
type CustomField = { name: string; content: FieldContent };

type RawItem = {
	id: string;
	share_id: string;
	alias_email?: string;
	content: {
		title: string;
		note?: string;
		content: Record<string, Record<string, unknown> | null>;
		extra_fields?: CustomField[];
	};
};

type FieldDefinition = Omit<Field, "slot"> & {
	totp?: boolean;
	read: (item: RawItem) => string | undefined;
};

function part(item: RawItem, type: ItemType, name: string): string | undefined {
	const value = item.content.content[type]?.[name];
	return typeof value === "string" && value !== "" ? value : undefined;
}

function address(item: RawItem): string | undefined {
	const lines = [
		part(item, "Identity", "street_address"),
		[part(item, "Identity", "zip_or_postal_code"), part(item, "Identity", "city")].filter(Boolean).join(" "),
		part(item, "Identity", "country_or_region"),
	].filter(Boolean);
	return lines.length > 0 ? lines.join("\n") : undefined;
}

function fullName(item: RawItem): string | undefined {
	const parts = ["first_name", "middle_name", "last_name"].map((name) => part(item, "Identity", name)).filter(Boolean);
	return part(item, "Identity", "full_name") ?? (parts.length > 0 ? parts.join(" ") : undefined);
}

function customFields(item: RawItem): CustomField[] {
	// pass-cli repeats a custom item's section fields in extra_fields.
	const sections = (item.content.content.Custom?.sections ?? []) as { section_fields?: CustomField[] }[];
	const sectionFields = sections.flatMap((section) => section.section_fields ?? []);
	return (sectionFields.length > 0 ? sectionFields : (item.content.extra_fields ?? [])).filter(
		(field) => field.content.Text !== undefined || field.content.Hidden !== undefined,
	);
}

// Per type in a fixed order: primary, secondary, tertiary, then the rest. The
// primary field is always offered, even when empty, so its shortcut never
// silently does nothing.
const DEFINITIONS: Record<Exclude<ItemType, "Custom">, FieldDefinition[]> = {
	Login: [
		{ key: "account", title: "Username or Email", read: (item) => part(item, "Login", "username") ?? part(item, "Login", "email") },
		{ key: "password", title: "Password", read: (item) => part(item, "Login", "password") },
		{ key: "totp", title: "One-Time Code", totp: true, read: (item) => part(item, "Login", "totp_uri") },
	],
	Alias: [{ key: "alias", title: "Alias Address", read: (item) => item.alias_email || undefined }],
	Note: [{ key: "note", title: "Note", read: (item) => item.content.note || undefined }],
	Wifi: [
		{ key: "password", title: "Password", read: (item) => part(item, "Wifi", "password") },
		{ key: "ssid", title: "Network Name", read: (item) => part(item, "Wifi", "ssid") },
	],
	CreditCard: [
		{ key: "number", title: "Card Number", read: (item) => part(item, "CreditCard", "number") },
		{ key: "cvv", title: "Security Code", read: (item) => part(item, "CreditCard", "verification_number") },
		{ key: "expiry", title: "Expiration Date", read: (item) => part(item, "CreditCard", "expiration_date") },
		{ key: "holder", title: "Cardholder Name", read: (item) => part(item, "CreditCard", "cardholder_name") },
		{ key: "pin", title: "PIN", read: (item) => part(item, "CreditCard", "pin") },
	],
	Identity: [
		{ key: "name", title: "Full Name", read: fullName },
		{ key: "email", title: "Email", read: (item) => part(item, "Identity", "email") },
		{ key: "phone", title: "Phone", read: (item) => part(item, "Identity", "phone_number") },
		{ key: "address", title: "Address", read: address },
	],
	SshKey: [{ key: "public", title: "Public Key", read: (item) => part(item, "SshKey", "public_key") }],
};

// A custom field is found again by its position and name, so an item edited
// since the list was cached never copies a different field than the one shown.
function definitionsFor(item: RawItem, type: ItemType): FieldDefinition[] {
	if (type !== "Custom") return DEFINITIONS[type as keyof typeof DEFINITIONS] ?? [];
	return customFields(item).map((field, index) => ({
		key: `custom-${index}-${field.name}`,
		title: field.name || `Field ${index + 1}`,
		read: (current) => {
			const match = customFields(current)[index];
			if (!match || match.name !== field.name) return undefined;
			return match.content.Text || match.content.Hidden || undefined;
		},
	}));
}

function typeOf(item: RawItem): ItemType {
	return (Object.keys(item.content.content)[0] ?? "Custom") as ItemType;
}

function toEntry(item: RawItem, vault: string): Entry {
	const type = typeOf(item);
	const fields = definitionsFor(item, type)
		.map(({ key, title, read }, slot) => ({ key, title, slot, filled: read(item) !== undefined }))
		.filter((field) => field.slot === 0 || field.filled)
		.map(({ key, title, slot }) => ({ key, title, slot }));
	return {
		id: item.id,
		shareId: item.share_id,
		vault,
		type,
		title: item.content.title,
		account:
			type === "Login"
				? (part(item, "Login", "username") ?? part(item, "Login", "email"))
				: type === "Alias"
					? item.alias_email || undefined
					: undefined,
		urls: type === "Login" ? ((item.content.content.Login?.urls ?? []) as string[]).filter(Boolean) : [],
		fields,
	};
}

export async function loadEntries(signal?: AbortSignal): Promise<Entry[]> {
	const vaults = parseJson<{ vaults: { name: string; share_id: string }[] }>(
		await passCli(["vault", "list", "--output", "json"], signal),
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
				], signal),
			);
			signal?.throwIfAborted();
			return listing.items.map((item) => toEntry(item, vault.name));
		}),
	);
	return perVault.flat().sort((a, b) => a.title.localeCompare(b.title));
}

async function readTotp(entry: Entry): Promise<string | undefined> {
	const output = await passCli(["item", "totp", "--share-id", entry.shareId, "--item-id", entry.id, "--output", "json"]);
	return parseJson<{ totp?: string }>(output).totp || undefined;
}

export async function readField(entry: Entry, key: string): Promise<string | undefined> {
	const output = await passCli(["item", "view", "--share-id", entry.shareId, "--item-id", entry.id, "--output", "json"]);
	const item = parseJson<{ item: RawItem }>(output).item;
	const definition = definitionsFor(item, typeOf(item)).find((candidate) => candidate.key === key);
	if (!definition) return undefined;
	if (definition.totp) return definition.read(item) ? readTotp(entry) : undefined;
	return definition.read(item);
}
