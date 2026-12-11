## Verification
- For any change that affects visuals, gameplay, or generated geometry, verify in Roblox Studio (via the Studio MCP / render harness) before reporting done. Offline sims, lint, and type checks are not sufficient on their own. Open Studio yourself without waiting to be asked; if Rojo is not serving or Studio is minimized/not drawing, say so explicitly and state what was NOT verified.
## Git & releases
- Commit on the current branch unless I ask for a new one. Do not create branches unprompted.
- Stage only the files you changed for this task; other sessions may have uncommitted edits in the same tree.
- When I ask you to ship, do the whole thing yourself (merge PRs, tag, publish, verify) instead of handing steps back to me.
## Scope
- Do only what was asked. If you think an adjacent code change is needed (e.g. editing script logic while documenting env vars), propose it and explain why before making it.
- If a request names a specific file or location (e.g. 'at the start of init.sh'), put the change exactly there.
- When I ask to see test cases or examples, build them rather than replying with a design proposal.
## Shell on Windows
- Do not pass multi-line scripts or patches through shell heredocs (apostrophes break them); write the script to a file and run it.
- Keep line endings consistent (no CRLF introduced) when generating patches for `git apply` / partial staging.
- Limit parallel test runs; do not saturate the CPU on my machine.