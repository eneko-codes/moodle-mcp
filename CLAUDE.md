# CLAUDE.md

## Data rule: read-only, always

This server reads one Moodle site and never writes to it. Nothing reachable from this code may start, open, review or save a quiz attempt, see quiz questions or answers, submit or upload, post to a forum, send a message, mark anything as read, record a view (`*_view_*` logs the visit and can tick an activity complete) or change completion or the user profile.

- `WebServiceFunction` is the allow-list and `MoodleClient` takes only its cases. `ForbiddenFunctions` is a second, independent deny check run on the exact name about to be sent. Adding a function means checking Moodle's documentation for side effects first and keeping `FunctionAllowListTests` green. There is no generic call tool and there must never be one.
- `CourseScope` is the course allow-list from `config.json`. Every tool that takes a course id validates it, and every answer that can mention another course is filtered. Private conversations (one to one, and with oneself) belong to no course, so the allow-list cannot apply to them; the README says so, and `moodle_list_conversations` and `moodle_get_conversation` show them.
- The only place any tool writes is the folder the person chose last (`ChosenFolders.destination`, read on each call), through `moodle_download_file`: the file goes straight there under its own name, with a number added when that name is taken. The download streams into a hidden, exclusively created `.moodle-mcp-<UUID>.part` file and is renamed into place with `renamex_np(RENAME_EXCL)`, so it never overwrites. It fetches only `pluginfile.php` URLs of this site whose context is a module of the given course.
- Side effects were checked in the source, not assumed. Every allow-listed function's body in `MOODLE_405_STABLE` (and the API it delegates to: `core_message\api`, `message_popup\api`, `core_calendar\local\api`) was searched for `->trigger(`, `mark_*`, `*_viewed`, completion updates and `insert/update/delete_record`: none. `get_course_contents` only reads completion state. Re-check when Moodle is upgraded past 4.5 or a function is added.

Tests run against fakes: `FakeTransport`, `ScriptedTransport`, `FakeTokenStore`, `FakeKeychain` (behind `KeychainItems`) and the synthetic fixtures under `Tests/MoodleMCPCoreTests/Fixtures`, whose names, ids and tokens are invented. Never the real site, never the real Keychain item. Fixtures recorded from the real site must have every personal value replaced and every token removed before they are committed.

Talking to the real site is the owner's call. Ask in chat as an explicit choice, saying exactly what will run and which functions it calls. Only read functions exist, but every call uses the owner's token and is logged by the site's server.

## The token

A generic password in the login keychain, service `com.eneko.moodle-mcp`, account from `config.json`. `RepositoryContentTests` pins the service name: changing it makes the stored token unreadable and every user log in again. The site URL is in `config.json` too: there is no default site in the code. The token must be readable with nobody at the keyboard, so:

- `KeychainTokenStore.readToken` forbids dialogs (`kSecUseAuthenticationUIFail` and `SecKeychainSetUserInteractionAllowed(false)`, both deprecated, both still what the file-based keychain consults). A read the access list does not allow fails with `TOKEN_NEEDS_TRUST` instead of hanging.
- `writeToken` deletes and re-adds the item, so the program that writes it becomes its trusted application. `login` and `import-token` therefore live in this same binary.
- The binary must be signed with a real identity: `scripts/pack.sh` refuses ad hoc unless `MCPB_BUILD_CHECK=1` asks for a build check, whose bundle is never for use. The access list keys on the designated requirement, which survives rebuilds; an ad-hoc cdhash would not.
- The token goes in the POST body of web-service calls. A file download must carry it as the `token` query parameter of `webservice/pluginfile.php`: that URL is built inside `MoodleClient.downloadFile` and never leaves it, so it reaches no result, no error and no log line. `DownloadSecrecyTests` fails a transport error that quotes the URL, and `Redaction` scrubs `token=` parameters and the literal token from every outgoing text, and drops `token`, `privatetoken` and `userprivateaccesskey` at every depth.
- The login request is never retried, so the password is sent once.

## What this is

A Swift 6 stdio server for Moodle's REST web-service API (`POST /webservice/rest/server.php?moodlewsrestformat=json`, form-encoded, lists as `name[0]=…`). The token comes from `login/token.php` with `service=moodle_mobile_app`. Moodle's own answers are read through `JSON` (`JSON.swift`), not `Value`, and every answer is built field by field from `Out`: nothing Moodle sends reaches an answer unless a tool names it.

## Tools

- One tool per thing the site holds: `moodle_list_<things>` for a listing, `moodle_get_<thing>` for one conversation's messages, the grade book or the profile, and `moodle_status`, `moodle_choose_folder` and `moodle_download_file` for the three that are neither.
- Every tool returns an `Answer`: its text and the objects it touched, so a tool cannot leave them out. A course, forum, discussion, conversation or file is named beside its id in every result.
- Sizes, ranges and time limits are constants in `ToolCatalog`, and the schemas quote them by interpolation. The README and the manifest are static text: the README's tool table repeats the first paragraph of each description, and `MetadataTests` holds it to the catalogue.
- `Rows.page` renders every listing: notices, then the page's position, the rows it never shows (other courses), and each long text clipped to `clipWidth`, all before the JSON. `Rows.one` windows the long texts of one item. Both render through `ToolStandard.fitting`. Every text comes twice (plain and `_html`), and the limits count both.
- A call runs inside `Deadline` (`callTimeLimit`). Tools that make one request per item stop starting new ones after `workBudget` and add `Notice.partial`. `BoundsTests` holds all of it: a new listing gets an entry in its `listings`, and a new id argument one in `singles`.
- Dates are the Mac's own time zone (`ClockZone`), with the offset in `iso`. Tests install one zone with `ClockZone.use`.

Course filtering where Moodle's answer does not say the course:

- `moodle_list_forum_discussions`: the forum must be one `mod_forum_get_forums_by_courses` lists for an allowed course, checked before asking.
- `moodle_list_discussion_posts`: Moodle's answer carries `courseid`; outside the list, refused.
- `moodle_list_conversations` and `moodle_get_conversation`: group conversations (type 2) are kept only when `subname` is the full name of an allowed course that no other enrolled course shares; individual and self conversations belong to no course and are kept. `moodle_get_conversation` opens only an id the list shows, searched among the most recent for as long as `workBudget` allows.
- `moodle_list_notifications`: attributed by `customdata` (`courseid`, `cmid`) or the context URL (`course/view.php?id=`, `course=`/`courseid=`, a module page of an allowed course); anything else is hidden and only counted.

## Surface not used

- Every Moodle write function, view logger and mark-as-read.
- `admin/tool/mobile/launch.php`: it opens a browser flow, and some sites' proxies block it. `login/token.php` is the route to a token.
- `privatetoken` from `login/token.php`: dropped, never stored.
- `core_message_get_conversation` (single conversation), `core_course_get_categories` and every other read not in `WebServiceFunction`.
- `NSAttributedString` HTML import for `HTMLText`: it runs WebKit and may fetch remote resources named in the markup.
- The data-protection keychain and `LAContext`: the item lives in the file-based login keychain, which they do not govern.

## Settings and entitlements

- `config.json` lives in the sandbox container's own Application Support folder (`FileManager`'s `applicationSupportDirectory`), so no entitlement is needed for it. `login`, `import-token` and `selftest` run in the same sandbox as the server and share that folder.
- `moodle-mcp selftest`, `login` and `import-token` are interactive and run by the owner.
