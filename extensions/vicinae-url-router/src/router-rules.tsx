import { Action, ActionPanel, Alert, Color, confirmAlert, Icon, List, open, showToast, Toast } from "@vicinae/api";
import { useState } from "react";
import { moveRule, readRules, removeRule, ROLE_TITLES, type Role, type Rule, rulesFile, setRuleRole } from "./config";

function load(): { rules: Rule[]; error?: string } {
	try {
		return { rules: readRules() };
	} catch (error) {
		return { rules: [], error: String((error as Error).message ?? error) };
	}
}

export default function RouterRules() {
	const [state, setState] = useState(load);
	const reload = () => setState(load());

	const change = (operation: () => void, done: string) => {
		try {
			operation();
			reload();
			void showToast({ style: Toast.Style.Success, title: done });
		} catch (error) {
			void showToast({ style: Toast.Style.Failure, title: "Could not change the rules", message: String((error as Error).message ?? error) });
		}
	};

	return (
		<List searchBarPlaceholder="Filter rules">
			{state.error && <List.EmptyView icon={Icon.Warning} title="Could not read the rules" description={state.error} />}
			{!state.error && state.rules.length === 0 && (
				<List.EmptyView
					icon={Icon.Link}
					title="No rules yet"
					description="Every link opens in the private browser. Add one with Route This Site."
				/>
			)}
			{state.rules.map((rule, index) => {
				const other: Role = rule.role === "work" ? "private" : "work";
				return (
					<List.Item
						key={`${rule.line}-${rule.pattern}`}
						title={rule.pattern}
						subtitle={rule.regex ? "regular expression" : undefined}
						icon={rule.role === "work" ? Icon.Building : Icon.House}
						keywords={[rule.role]}
						accessories={[
							{ text: `#${index + 1}` },
							{ tag: { value: ROLE_TITLES[rule.role as Role] ?? rule.role, color: rule.role === "work" ? Color.Blue : Color.Green } },
						]}
						actions={
							<ActionPanel title={rule.pattern}>
								<Action
									title={`Open in ${ROLE_TITLES[other]} Instead`}
									icon={Icon.Repeat}
									onAction={() => change(() => setRuleRole(rule, other), `${rule.pattern} now opens in ${ROLE_TITLES[other]}`)}
								/>
								<Action title="Open Rules File" icon={Icon.BlankDocument} onAction={() => open(rulesFile)} />
								<Action
									title="Move Up"
									icon={Icon.ArrowUp}
									shortcut={{ modifiers: ["ctrl", "shift"], key: "arrowUp" }}
									onAction={() => change(() => moveRule(rule, -1), "Moved up")}
								/>
								<Action
									title="Move Down"
									icon={Icon.ArrowDown}
									shortcut={{ modifiers: ["ctrl", "shift"], key: "arrowDown" }}
									onAction={() => change(() => moveRule(rule, 1), "Moved down")}
								/>
								<Action
									title="Remove Rule"
									icon={Icon.Trash}
									style={Action.Style.Destructive}
									shortcut={{ modifiers: ["ctrl"], key: "x" }}
									onAction={async () => {
										const confirmed = await confirmAlert({
											title: `Remove ${rule.pattern}?`,
											message: "Links that matched it open by the next rule, or in Private.",
											primaryAction: { title: "Remove", style: Alert.ActionStyle.Destructive },
										});
										if (confirmed) change(() => removeRule(rule), `Removed ${rule.pattern}`);
									}}
								/>
							</ActionPanel>
						}
					/>
				);
			})}
		</List>
	);
}
