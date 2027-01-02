# moodle-mcp

A local MCP server, written in Swift, that gives Claude read-only access to one Moodle site through Moodle's web-service API. It reads your courses' contents, assignments, quizzes, calendar deadlines, forums, notifications, grades and messages. Everything except private messages and your profile fields is limited to the courses you confirm. It ships as a Claude extension, and each of its 16 tools is a permission switch in Claude. The token lives in your login keychain and is never shown to Claude.

It cannot change anything on the site. It cannot start, open or review a quiz attempt, see quiz questions or answers, submit or upload anything, post to a forum, send a message, mark anything as read, or record a view or a completion. The one thing it writes is a file saved into a folder you choose.

Not affiliated with, endorsed by, or connected to Moodle Pty Ltd.

## Tools

| Tool | Effect | What it does |
|---|---|---|
| `moodle_status` | read | Checks that the stored token still works with the Moodle site and reports the site, its release and the person it belongs to. |
| `moodle_choose_folder` | update | Opens the macOS folder panel, where the person picks the folders this server may use. |
| `moodle_list_courses` | read | Lists the allowed courses, from the person's enrolments on the site. |
| `moodle_list_course_contents` | read | Reads the sections and modules of one allowed course, or one section or one module of it. |
| `moodle_download_file` | create | Saves one file of an allowed course into the chosen folder under its own name. |
| `moodle_list_assignments` | read | Lists the assignments of one or every allowed course, or one assignment, with the person's submission and grade. |
| `moodle_list_quizzes` | read | Lists the quizzes of one or every allowed course, or one quiz, with the person's attempts. |
| `moodle_list_events` | read | Lists the calendar action events of the allowed courses, such as deadlines, optionally between two dates. |
| `moodle_list_notifications` | read | Lists the person's notifications that belong to an allowed course. |
| `moodle_list_forums` | read | Lists the forums of one or every allowed course. |
| `moodle_list_forum_discussions` | read | Lists the discussions of one forum. |
| `moodle_list_discussion_posts` | read | Lists the posts of one discussion. |
| `moodle_list_conversations` | read | Lists the person's message conversations. |
| `moodle_get_conversation` | read | Reads the messages of one conversation. |
| `moodle_get_grades` | read | Reads the person's grade items in one allowed course. |
| `moodle_get_profile` | read | Reads the person's city and custom profile fields, or one field. |

Every result names a course, forum, discussion, conversation or file beside its id, and a result that does not hold everything says so in its first lines, with the arguments for the rest. Dates carry the offset of this Mac's time zone.

## Which messages are limited to the courses

Private conversations, one to one and with yourself, belong to no course, so the list of allowed courses cannot apply to them: `moodle_list_conversations` and `moodle_get_conversation` show every one of them, including conversations with people of courses you did not confirm. Group conversations are shown only when they belong to an allowed course. A message can also mention another course by name; the server does not read message text to hide it.

## What it can reach

The server runs inside the macOS App Sandbox, with the entitlements in `Resources/entitlements.plist`.

- It connects to the Moodle site you logged in to, over https, and follows a redirect only within the same host and port. The sandbox cannot narrow a network entitlement to one address; the code does.
- It reads the token from your login keychain, with no dialog, and never writes it except from the `login` and `import-token` commands you run in Terminal.
- Apart from its log and settings, it writes files only into the folder you chose last, through `moodle_download_file`, and never over an existing file. No folder of yours is written into its code or its entitlements: you choose it in the macOS folder panel that `moodle_choose_folder` opens.
- Its settings, `config.json`, live in the sandbox container's own Application Support folder, which needs no entitlement.

A chosen folder is open to the server with everything inside it, so choose the narrowest one that serves. The choice is kept in the sandbox container as a security-scoped bookmark and holds after a restart. Until a folder is chosen, `moodle_download_file` saves nothing and says so. To withdraw every choice, delete `chosen-folders.plist` from `~/Library/Containers/codes.eneko.moodle-mcp/Data/Library/Application Support` and restart Claude.

## Log

Every call is logged to `~/Library/Logs/codes.eneko.mcp/moodle-mcp-<date>.jsonl`, one JSON object a line, readable by your account only and kept for 90 days. A line holds the time, the server and its version, the tool, its effect, the kind of object, the name and id of each course, section, module, assignment, quiz, event, forum, discussion, post, conversation, notification, grade item, profile field or file it touched (names cut to 60 characters), how many there were, the outcome, the kind of error and the duration. It never holds a message, a text, the value of an argument, a URL or the token.

## Install

### Requirements

- macOS 15 or later on Apple silicon.
- Xcode or the Swift 6 toolchain, to build it.
- An Apple Development or Developer ID signing identity. An ad-hoc signature will not do; see Signing.
- A Moodle site that has web services and the mobile app service (`moodle_mobile_app`) turned on, and your account on it. If the official Moodle app can log in to your site, this server can too.

### Build and install

Releases on GitHub carry the source only, so you build the package yourself. With Xcode or its command line tools installed, run `MCPB_SIGN_IDENTITY="<identity>" ./scripts/pack.sh` from the repository folder, naming your signing identity by its name or its hash (`security find-identity -v -p codesigning` lists them). It builds the release binary for Apple silicon, signs it with that identity and the entitlements, checks the sandbox and the tools, and writes `dist/moodle-mcp.mcpb`. The extension's icon is taken from the Moodle app on this Mac at packing time, and the package falls back to a neutral drawing, `Resources/icon.png`, where that app is missing. Then open `dist/moodle-mcp.mcpb` with Claude Desktop: double-click it, or choose Settings › Extensions › Advanced settings › Install Extension.

### Signing

The token's Keychain item trusts the program that wrote it, and the server reads it with nobody at the keyboard, so no dialog can ask again. The Keychain recognises the program by its designated requirement: the signing identifier and the certificate. Only a certificate-based signature has one, and it stays the same across rebuilds.

So the packaging script signs with the identity in `MCPB_SIGN_IDENTITY` and refuses to run without one. An ad-hoc signature carries no designated requirement: the Keychain would trust only that exact binary, and after every rebuild the server would fail until `import-token` was run again. Moving to another certificate needs one run of `import-token` for the same reason.

`MCPB_BUILD_CHECK=1` makes the script sign ad hoc instead, for a machine with no certificate. It stages that binary in a temporary folder and writes `dist/moodle-mcp-build-check.mcpb`, leaving your signed binary and bundle alone. That bundle is a build check only: install the one signed with your own identity.

### Set up

Run these in Terminal, with the binary Claude installed:

```bash
BIN="$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.eneko-codes.moodle-mcp/server/moodle-mcp"
"$BIN" login
"$BIN" selftest --discover --category <id>
"$BIN" selftest
```

- `login` asks for the site (first time only), your username and your password, which is not shown. It sends the password once, only to the site's `login/token.php`, and never stores it. That request is never retried, so a network failure means running `login` again.
- `selftest --discover` lists your courses in that category and, once you confirm, saves them as the allowed courses. The category id is the number in the address of the category page (`course/index.php?categoryid=<id>`). Leave out `--category` on later runs: the saved one is reused.
- `selftest` checks that the token works with no Keychain dialog.
- The site address, your username, the course ids and the category are saved in `config.json`, in the sandbox container's Application Support folder, with mode `0600`.

Each new version of the extension is a new `.mcpb`: open it and restart Claude. The token, the settings and the courses are kept.

### Uninstall

1. Remove the extension in Claude's settings.
2. Delete the token with `security delete-generic-password -s com.eneko.moodle-mcp -a <your username>`.
3. Delete the sandbox container, `~/Library/Containers/codes.eneko.moodle-mcp`, which holds `config.json`.

### Development

```bash
swift build --build-tests
swift test
```

The tests run against an in-memory transport and token store, with invented courses, people and tokens: no network, no Keychain. `selftest` is the live check: it calls the real site with your real token, so run it only when you mean to.

## Known limits

- Run against the real site and the real Keychain: nothing. Every tool was exercised against invented answers, and the sandbox was proven on a scratch program, not on this server. Saving into a chosen folder was not run.
- The token is not read-only in itself. It is a mobile-app token with your own permissions on the site, submissions included. This server is what keeps it read-only. Another program that got hold of the token could write with it, including any program signed with your certificate and the same signing identifier, which the Keychain trusts as it trusts this server. If you suspect the token has leaked, log out the mobile app sessions on the site, if it offers that in your profile, and run `login` again.
- The download request carries the token in the address (`webservice/pluginfile.php?token=…`), which Moodle's file script requires, so the site's own access logs can hold it. The server never returns, logs or prints that address.
- `moodle_download_file` checks that a file belongs to a module of the course, but not which component or file area it comes from, so Moodle's own permissions decide whether a given file is served.
- Moodle records that you connected: any web-service call usually updates your account's last access time. Nothing here marks anything as viewed, read or completed.
- Internal mail plugins cannot be read.
- Checked against Moodle 4.5. The functions and their side effects were checked in the `MOODLE_405_STABLE` source. Check them again after the site upgrades.

## Licence

MIT. Moodle is a registered trademark of Moodle Pty Ltd. The icon of the packed extension is the Moodle app's own, taken from the installed app when packing to identify the site this server reads, and is never committed.
