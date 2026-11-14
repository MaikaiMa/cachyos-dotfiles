import { Action, ActionPanel, BrowserExtension, Icon, List, showHUD, showToast, Toast } from "@vicinae/api";
import { useEffect, useMemo, useState } from "react";
import { addRule, currentRole, overriddenBy, ROLE_TITLES, type Role } from "./config";
import { suggestionsFor, toUrl } from "./suggestions";

async function activeTabUrl(): Promise<string | undefined> {
	const tabs = await BrowserExtension.getTabs();
	const active = tabs.filter((tab) => tab.active);
	return active.length === 1 ? active[0].url : undefined;
}

async function add(role: Role, pattern: string): Promise<void> {
	try {
		const overridden = overriddenBy(role, pattern);
		addRule(role, pattern);
		if (overridden.length > 0) {
			await showToast({
				style: Toast.Style.Success,
				title: `${pattern} now opens in ${ROLE_TITLES[role]}`,
				message: `It now overrides ${overridden.map((rule) => rule.pattern).join(", ")}; reorder in Router Rules if that is not intended.`,
			});
			return;
		}
		await showHUD(`${pattern} now opens in ${ROLE_TITLES[role]}`);
	} catch (error) {
		await showToast({ style: Toast.Style.Failure, title: "Could not save the rule", message: String((error as Error).message ?? error) });
	}
}

export default function RouteSite() {
	const [tabUrl, setTabUrl] = useState<string>();
	const [searchText, setSearchText] = useState("");
	const [role, setRole] = useState<string>();
	const [loading, setLoading] = useState(true);

	useEffect(() => {
		activeTabUrl()
			.then(setTabUrl, () => undefined)
			.finally(() => setLoading(false));
	}, []);

	const typed = searchText.trim() !== "";
	const url = useMemo(
		() => (typed ? toUrl(searchText) : tabUrl ? toUrl(tabUrl) : undefined),
		[typed, searchText, tabUrl],
	);

	useEffect(() => {
		setRole(undefined);
		if (!url) return;
		let current = true;
		currentRole(url.href).then(
			(value) => current && setRole(value),
			(error) => void showToast({ style: Toast.Style.Failure, title: String((error as Error).message ?? error) }),
		);
		return () => {
			current = false;
		};
	}, [url]);

	const suggestions = useMemo(() => (url ? suggestionsFor(url) : []), [url]);

	return (
		<List
			isLoading={loading}
			filtering={false}
			onSearchTextChange={setSearchText}
			searchBarPlaceholder="Address or domain, or leave empty for the active tab"
		>
			{!url ? (
				<List.EmptyView
					icon={Icon.Link}
					title={typed ? "Not an address" : loading ? "Reading the active tab" : "No address"}
					description={
						typed
							? "Type a domain or an http(s) address, such as example.com/path."
							: "Type an address or domain, or open the site in Zen with the Vicinae add-on installed."
					}
				/>
			) : (
				<>
					<List.Section
						title={`${url.host}${url.pathname} now opens in ${role ? (ROLE_TITLES[role as Role] ?? role) : "…"}`}
					>
						{suggestions.map((suggestion) => (
							<List.Item
								key={suggestion.pattern}
								title={suggestion.pattern}
								subtitle={suggestion.description}
								icon={Icon.Plus}
								actions={
									<ActionPanel title={suggestion.pattern}>
										<Action title="Open in Work" icon={Icon.Plus} onAction={() => add("work", suggestion.pattern)} />
										<Action title="Open in Private" icon={Icon.Plus} onAction={() => add("private", suggestion.pattern)} />
									</ActionPanel>
								}
							/>
						))}
					</List.Section>
				</>
			)}
		</List>
	);
}
