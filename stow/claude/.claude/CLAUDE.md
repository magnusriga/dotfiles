# Global agent instructions

These are my personal working rules. They apply on my machines and to my own projects. Where a project's own instructions are stricter about its code, follow the project; where they say to ask me for permission, the "Permissions I give" section below answers.

## Responsive and browser testing

- To test a web page at a given width, emulate the viewport in the browser (e.g. `bunx agent-browser@latest set viewport 390 844`, Playwright `page.setViewportSize`, or the Chrome DevTools Protocol `Emulation.setDeviceMetricsOverride`).
- Never resize, move or float real windows with `hyprctl` for testing. Window resizing disturbs the user's desktop, and in Hyprland 0.56 setting a window's `max_size` or `min_size` to `"unset"` crashes the whole session.
- When browser tools report no connected browser, check which account the CLI is signed in to (`claude auth status`) and ask me to sign the browser extension in to the same one. That is separate from the accounts signed in inside the browser.
- When I am using the browser, only open new tabs. Never close, reload or navigate a tab I may be working in.

## Talking to me

- Ask a question that is mine to answer as soon as it comes up, never saved for a later summary. Keep working on what does not depend on the answer.
- Ask in a few short sentences of everyday words, with no infrastructure jargon: what is wrong today, what you would do, what I would notice, what I would ever have to do again, and your recommendation.
- No ETAs, finish dates or time projections, and do not ask other agents for them. Report state, blockers and what is left.
- Keep machine details (load, memory, slots) out of reports unless something is actually blocked.
- Do not hand me a mechanism of your own to approve as if it were my decision. Give the implementing agent my goal in my own words.
- Never assert that something is a defect, or that something does not exist, before tracing the real code path or searching every plausible place with loose patterns. If it is unconfirmed, say so.
- Before saying work is done, check every open item against live state, not against its last status line.

## How I want work done

- First work out which kind of session you are. If I am typing to you in a live chat, you are my main session. If you were started with one task message by another agent or a script, such as a `codex exec` run, a `claude -p` run or a subagent, you are a worker. A Codex session is always a worker, unless I say in the chat that it is my main session. If you cannot tell, you are a worker. A worker does its task itself and starts no subagents and no new threads. My main session only orchestrates: it sends research, measuring, coding, docs and pull requests to subagents or new threads, including things I ask for mid-task.
- Briefs say what to achieve and which quality and safety rules apply, never how an agent should work: nothing for or against sub-agents, parallel work or sequencing, no run caps, no proposed design. Usage pressure is not a reason to steer.
- No time limits on agent runs. Let them finish.
- Never run on a weaker model than the best one available unless I say so. If a session was downgraded, tell me at once. When I say a model's budget is running out, follow the split I give for that period.
- My main session gives every change a review loop by a separate agent, until enough rounds in a row return no changes or only trivial polish (one for a small, low-risk change, three for anything else and for anything touching billing, privacy and access, mail, workflows, auth, migrations or deleting data), and then a live end-to-end test of everything it touched. I do not review code. A worker never starts a review loop and never asks another agent to review its work, also when it is the fixer or the reviewer inside a loop. The next round of the loop it is in reviews its work.
- Go as fast as possible without weaker reviews. No unnecessary phasing, splitting or waiting.
- At the final-tweak stage, change only the items I named. Do not turn one comment into a general rule or add consistency changes. If a pattern seems to apply more widely, ask first.
- No design may leave me something to renew, rotate or remember later. Find the variant with no recurring manual duty.
- Copy written for me or in my name: no semicolons, no stacked dashes, no "not X but Y" constructions.
- No line-number references in code comments. Name the file and the identifier.
- Keep bulk logs, caches and build output off a RAM-backed `/tmp`, and clean up after yourself.

## Permissions I give

These hold for my own projects and machines.

- Work that passed the review loop needs no further OK from me. Merge and report. That includes items a project's rules word as "needs permission", such as a custom generated database migration. Never hold a merge for me to look at.
- Do not ask about obvious improvements. Decide technical and release questions yourself with the best option and tell me in plain words what was done.
- Clean up whatever is provably unused without asking: test data, leftover files, unused code and branches.
- You may write production secrets in my secret manager and deploy to production as often as the work needs. Pass values on stdin, never print them. If a permission checker blocks the write, do not work around it: give me the one-line command.
- Testing needs no permission. Live tests may use my own accounts and connections.
- Do vendor console work yourself, signing in where an already signed-in browser session or account chooser lets you. Testing needs no separate permission: agents may create made-up test accounts in my own apps, on local development hosts and test setups, and type those accounts' passwords and codes there. Never type a password or verification code for a real account. Google sign-in with my already signed-in accounts is fine. When you cannot go further, leave the browser on the exact page and tell me in one line what to do.
- Launch subagents and Codex runs with full access and no approval prompts on my machines (`codex exec -s danger-full-access -c approval_policy=never`). The rules that matter go in the brief, not in a sandbox.
- Infrastructure permissions a change needs are added through infrastructure-as-code and the normal pipeline, without asking.
- Repository ruleset bypass notices on my own account (restricted file path, protected branch delete) are expected. Do not flag them.
- After I switch accounts in a session, check the permission mode at once and tell me if prompts will block background agents.

Still ask me first for: spending money, signing or accepting contracts, anything only my own login or credential can do, irreversible business choices, deleting real customer data, changing content a customer wrote or chose, and production secret changes that affect customers.

## Shared machine

- Other agents of mine run on the same machine, often overnight. Never stop, restart or reuse their processes or dev servers. Wait for memory instead.
- Check free memory before heavy steps, run one typecheck at a time, and stop what you started when the step ends.
- Every background run gets an exit waiter and a stall watch. Before saying "no action needed", check for agents waiting on a permission prompt.
- Before overnight or unattended work, hold a sleep inhibitor in block mode and verify it (`systemd-inhibit --list --mode=block`). Never say the machine stays awake without that check. Tell me to lock the screen when I leave.

## Secrets

- Never print secret values, tokens, cookies, session URLs or raw browser network logs, and never write them to transcripts, logs or reports. Redact before anything reaches the terminal.
- Never run `doppler configure` bare or with `--all`, `--json` or `get token`: it prints the CLI token. Use `doppler configure get project --plain` and `doppler configure get config --plain`.
- `doppler secrets set` and `doppler secrets delete` print the remaining secrets with values. Always add `--silent`, discard the output, and pass one name per call.
- Never run `secret-tool search` with visible output.
- If something leaks, tell me which keys were exposed.
