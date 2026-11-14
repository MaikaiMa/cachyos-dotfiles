import { Action, ActionPanel, Icon, List, showHUD, showToast, Toast } from "@vicinae/api";
import { useMemo, useState } from "react";
import { type BrowserChoice, browserChoices, commandArgs, commandLine } from "./browsers";
import { readBrowsers, ROLE_TITLES, type Role, setBrowser } from "./config";

const ROLES: Role[] = ["private", "work"];

function sameCommand(choice: BrowserChoice, line: string | undefined): boolean {
	if (!line) return false;
	return JSON.stringify(commandArgs(line)) === JSON.stringify(choice.args);
}

export default function ChooseBrowser() {
	const choices = useMemo(browserChoices, []);
	const [current, setCurrent] = useState(readBrowsers);

	const choose = async (role: Role, choice: BrowserChoice) => {
		try {
			setBrowser(role, commandLine(choice.args));
			setCurrent(readBrowsers());
			await showHUD(`${ROLE_TITLES[role]} links now open in ${choice.title} (${choice.subtitle})`);
		} catch (error) {
			await showToast({ style: Toast.Style.Failure, title: "Could not save the browser", message: String((error as Error).message ?? error) });
		}
	};

	return (
		<List searchBarPlaceholder="Filter browsers and profiles">
			{choices.length === 0 && (
				<List.EmptyView icon={Icon.Warning} title="No browsers found" description="No installed application opens https links." />
			)}
			{ROLES.map((role) => (
				<List.Section key={role} title={`${ROLE_TITLES[role]} links`}>
					{choices.map((choice) => {
						const active = sameCommand(choice, current[role]);
						return (
							<List.Item
								key={`${role}-${choice.id}`}
								title={choice.title}
								subtitle={choice.subtitle}
								icon={choice.icon ? { source: choice.icon, fallback: Icon.AppWindow } : Icon.AppWindow}
								keywords={[ROLE_TITLES[role]]}
								accessories={active ? [{ icon: Icon.Checkmark, tooltip: "Current" }] : []}
								actions={
									<ActionPanel title={`${choice.title} ${choice.subtitle ?? ""}`}>
										<Action title={`Use for ${ROLE_TITLES[role]} Links`} icon={Icon.Checkmark} onAction={() => choose(role, choice)} />
									</ActionPanel>
								}
							/>
						);
					})}
				</List.Section>
			))}
		</List>
	);
}
