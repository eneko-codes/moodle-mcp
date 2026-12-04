<p align="center">
  <img src="extension/icon.png" width="128" height="128" alt="moodle-mcp icon">
</p>

# moodle-mcp

A local MCP server, written in Swift, that gives Claude **read-only** access to one Moodle
site through Moodle's web-service API. It reads your courses' contents, assignments,
quizzes, calendar deadlines, forums, notifications, messages and grades, but only for the
courses you confirm. It ships as a Claude extension. The token lives in your login keychain
and is never shown to Claude.

**It cannot change anything on the site.** It cannot:
- start, open or review a quiz attempt, or see quiz questions or answers;
- submit or upload anything;
- post to a forum or send a message;
- mark anything as read;
- record a view or a completion.

Not affiliated with, endorsed by, or connected to Moodle Pty Ltd.

## Tools

| Tool | What it does |
|---|---|
| `moodle_status` | Checks whether the stored token still works. It never returns the token. |
| `moodle_list_courses` | Lists the allowed courses, the ones confirmed for this server. No tool of this server shows a course outside that list. |
| `moodle_list_course_contents` | Reads the sections and modules of one allowed course, or one section with 'sectionid', or one module with 'cmid'. Reading does not record a view or change completion. |
| `moodle_download_file` | Saves one file of an allowed course to `~/Downloads/moodle-mcp/<course short name>/`. It writes nothing to Moodle and nowhere else on this Mac, and never overwrites: an identical file is reported as already present, and a different one gets a numbered name. |
| `moodle_list_assignments` | Lists the assignments of one or every allowed course, or one assignment with 'assignmentid'. It makes one paced request for each assignment on the page, so a call starts no new one after 100 seconds and says it is partial. It never submits or saves anything. |
| `moodle_list_quizzes` | Lists the quizzes of one or every allowed course, or one quiz with 'quizid'. It never reads questions or answers, and cannot start, open or review an attempt. It makes one paced request for each quiz on the page, so a call starts no new one after 100 seconds and says it is partial. |
| `moodle_list_events` | Lists the calendar action events (deadlines, things to do) of the allowed courses, from now on with no end unless 'from_date' and 'to_date' bound them, both included. One date alone runs to the end, so 'to_date' alone starts at the earliest event; with neither, each call starts at its own now. Moodle gives no total. Reaching a page walks the events before it, at most 1000 per call. |
| `moodle_list_notifications` | Lists your notifications that can be attributed to an allowed course. Reading does not mark them read. 'offset' counts every notification, shown or not. |
| `moodle_list_forums` | Lists the forums of one or every allowed course. |
| `moodle_list_forum_discussions` | Lists the discussions of one forum. It cannot post. Moodle gives no total. |
| `moodle_list_discussion_posts` | Lists the posts of one discussion. It does not mark posts read and cannot reply. |
| `moodle_list_conversations` | Lists your message conversations, except the group conversations of courses outside the allowed list. It cannot send. 'offset' counts every conversation, shown or not. |
| `moodle_get_conversation` | Reads the messages of one conversation, which is searched for among the most recent conversations, as many as 100 seconds allow. It does not mark messages read and cannot send. Moodle gives no total. |
| `moodle_get_grades` | Reads your grade items in one allowed course. |
| `moodle_get_profile` | Reads your city and your custom profile fields (for example the exam venue), or one field with 'shortname'. Nothing else of the profile is read. |

## Install

### Requirements

- macOS 15 or later on Apple silicon.
- Xcode or the Swift 6 toolchain, to build it.
- An Apple Development or Developer ID signing identity. An ad-hoc signature will not do;
  see Signing.
- A Moodle site that has web services and the mobile app service (`moodle_mobile_app`)
  turned on, and your account on it. If the official Moodle app can log in to your site,
  this server can too.

### Build and install

Releases on GitHub carry the source only, with no package, so you build the package yourself. With Xcode or its command line tools installed, run `MCPB_SIGN_IDENTITY="<identity>" ./scripts/pack.sh` from the repository folder, naming your signing identity by its name or its hash (`security find-identity -v -p codesigning` lists them). It builds the release binary for Apple silicon, signs it with that identity and writes `dist/moodle-mcp.mcpb`. Then open `dist/moodle-mcp.mcpb` with Claude Desktop: double-click it, or choose Settings › Extensions › Advanced settings › Install Extension.

### Signing

The token's Keychain item trusts the program that wrote it, and the server reads it with nobody at the keyboard, so no dialog can ask again. The Keychain recognises the program by its designated requirement: the signing identifier and the certificate. Only a certificate-based signature has one, and it stays the same across rebuilds.

So the packaging script signs with the identity in `MCPB_SIGN_IDENTITY` and refuses to run without one. An ad-hoc signature carries no designated requirement: the Keychain would trust only that exact binary, and after every rebuild the server would fail until `import-token` was run again. Moving to another certificate needs one run of `import-token` for the same reason.

`MCPB_BUILD_CHECK=1` makes the script sign ad hoc instead, for a machine with no certificate such as a CI runner. It stages that binary in a temporary folder and writes `dist/moodle-mcp-build-check.mcpb`, leaving your signed binary and bundle alone. That bundle is a build check only, and the script says so: install the one signed with your own identity.

### Set up

#### Log in and choose your courses

Run these in Terminal, with the binary Claude installed:

```bash
BIN="$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.eneko-codes.moodle-mcp/server/moodle-mcp"
"$BIN" login                                 # site (first time only), username, password (not shown)
"$BIN" selftest --discover --category <id>   # lists your courses in that category; confirm to save them
"$BIN" selftest                              # checks the token works with no Keychain dialog
```

- **What login does with your password:** it sends it once, only to the site's
  `login/token.php`, and never stores it. That request is never retried, so a network
  failure means running `login` again.
- **What is saved:** the site address, your username, the course ids and the category, in
  `~/Library/Application Support/moodle-mcp/config.json` (mode `0600`).
- **The category id** is the number in the address of the category page
  (`course/index.php?categoryid=<id>`). Leave out `--category` on later runs: the saved
  one is reused.

Each update is a new version of the extension: open the new `.mcpb` and restart Claude. Your
token, settings and courses are kept.

#### Uninstall

1. Remove the extension in Claude's settings.
2. Delete the token:

   ```bash
   security delete-generic-password -s com.eneko.moodle-mcp -a <your username>
   ```

3. Delete the settings folder, `~/Library/Application Support/moodle-mcp`.
4. Optionally, delete the downloads folder, `~/Downloads/moodle-mcp`.

## Known limits

- **The token is not read-only in itself.** It is a mobile-app token with your own
  permissions on the site, submissions included. This server is what keeps it read-only.
  Another program that got hold of the token could write with it. That includes any program
  signed with your certificate and the same signing identifier, which the Keychain trusts as
  it trusts this server. If you suspect the token has leaked, log out the mobile app
  sessions on the site, if it offers that in your profile, and run `login` again.
- **Moodle records that you connected.** Any web-service call usually updates your
  account's "last access" time. Nothing here marks anything as viewed, read or completed.
- **Internal mail plugins cannot be read.**
- **Times are always Europe/Madrid**, whatever your Mac's time zone.
- **Checked against Moodle 4.5.** The functions and their side effects were checked in the
  `MOODLE_405_STABLE` source. Check them again after the site upgrades.

## Development

```bash
swift build
swift test      # fakes only: no network, no Keychain
```

The tests run against an in-memory transport and token store, with invented courses,
people and tokens. `selftest` is the live check: it calls the real site with your real
token, so run it only when you mean to.

## Licence

MIT. Moodle is a registered trademark of Moodle Pty Ltd; the icon is the Moodle app's own,
used to identify the site this server reads.
