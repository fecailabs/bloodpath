# bloodpath

BloodHound attack path query toolkit with a curated Cypher collection, renderer and offline validator (Lua).

bloodpath ships a registry of curated BloodHound Cypher queries, renders their `{{DOMAIN}}` and `{{USER}}` placeholders offline, validates query syntax without a database, exports the registry, and can execute a rendered query through an external `cypher-shell` binary when one is available.

## Features

- 14 curated queries across five categories: attack path, delegation, ACL, hygiene and inventory.
- Offline rendering of `{{DOMAIN}}` and `{{USER}}` placeholders, tested for exact substitution.
- Offline validator covering placeholder balance, string quoting, bracket balance and clause keywords, with exit code 1 on any problem.
- Registry listing with category filters and a `show` mode that highlights placeholders.
- Registry export as tab separated text or machine readable JSON, verified by a tiny JSON decoder in the test suite.
- Optional execution through any `cypher-shell` binary you point it at via `--shell`.

## Honest note on execution

bloodpath does **not** bundle a database and no Neo4j instance is available or contacted by this repository's tests. Everything except the `run` mode works fully offline on plain text. The `run` mode shells out to an external `cypher-shell` binary that you must install yourself, and it only produces useful results against a Neo4j database loaded with BloodHound collection data. That execution path is covered by tests through a fake shell binary, not against a live database; correctness of the curated queries against a real BloodHound import has not been verified from this repository.

## Install

```bash
git clone https://github.com/fecailabs/bloodpath && cd bloodpath
lua5.4 bin/bloodpath -h
```

Requires Lua 5.4. Nothing else.

## Usage

```bash
lua5.4 bin/bloodpath list
lua5.4 bin/bloodpath list --category acl
lua5.4 bin/bloodpath show -q kerberoastable-path
lua5.4 bin/bloodpath render -q kerberoastable-path -d corp.local
lua5.4 bin/bloodpath render -q localadmin-reachability -d corp.local -u jane.doe
lua5.4 bin/bloodpath validate
lua5.4 bin/bloodpath export -o registry.txt
lua5.4 bin/bloodpath export -o registry.json --json
lua5.4 bin/bloodpath run -q kerberoastable-path -d corp.local --shell /usr/local/bin/cypher-shell --uri neo4j://dc01.corp.local:7687 --dbuser neo4j --dbpass 's3cret'
```

## Modes and options

| Mode | Purpose |
| --- | --- |
| `list [-c CATEGORY]` | print the registry, optionally filtered by category |
| `show -q NAME` | print a query with `{{DOMAIN}}` and `{{USER}}` placeholders highlighted |
| `render -q NAME -d DOMAIN [-u USER]` | substitute placeholders and print the final Cypher |
| `validate` | offline sanity check over the whole registry, exit 1 on any problem |
| `export -o FILE [--json]` | dump the registry as text, or JSON with `--json`; `-o -` writes to stdout |
| `run -q NAME -d DOMAIN [-u USER]` | render, then execute through cypher-shell |

| Option | Meaning |
| --- | --- |
| `-q, --query NAME` | registry query name |
| `-d, --domain VALUE` | value substituted for `{{DOMAIN}}` |
| `-u, --user VALUE` | value substituted for `{{USER}}`, accepted only by queries that declare it |
| `-c, --category NAME` | category filter for `list` |
| `-o, --output FILE` | export target file, `-` means stdout |
| `--json` | export machine readable JSON instead of text |
| `--shell PATH` | path to the external cypher-shell binary |
| `--uri URI` | Neo4j address, default `neo4j://localhost:7687` |
| `--dbuser NAME` | cypher-shell user |
| `--dbpass PASS` | cypher-shell password |
| `-h, --help` | help text |
| `--version` | print version |

Exit codes: `0` success, `1` validate found problems, `2` usage error or unknown query, `3` cypher-shell binary not found. `run` passes the cypher-shell exit code through.

## Query catalogue

| Query | Category | Description |
| --- | --- | --- |
| kerberoastable-path | attackpath | shortest paths from Kerberoastable users to Domain Admins |
| asrep-path | attackpath | shortest paths from AS-REP roastable users to Domain Admins |
| localadmin-reachability | attackpath | hosts reachable as local admin for a given user (uses `{{USER}}`) |
| unconstrained-delegation | delegation | hosts with unconstrained delegation enabled |
| trusted-delegation | delegation | accounts with constrained delegation targets |
| genericall-to-da | acl | nodes holding GenericAll over the Domain Admins group or its members |
| dcsync-rights | acl | holders of GetChanges, GetChangesAll or AllExtendedRights on the domain |
| gpo-abuse | acl | GPOs with write style ACLs linked to OUs that contain users |
| nopreauth-computers | hygiene | computers that do not require Kerberos pre-authentication |
| passnotreq-users | hygiene | enabled accounts where the password is not required |
| password-last-set | hygiene | staleness report of password last set timestamps, oldest first |
| spn-accounts | inventory | inventory of accounts holding service principal names |
| sqladmin-mapping | inventory | users with SQL admin rights mapped to hosts |
| da-sessions | inventory | hosts where Domain Admin members hold sessions |

Every query declares `{{DOMAIN}}`; only `localadmin-reachability` declares `{{USER}}`. `render` fails with exit code 2 when a declared placeholder has no value, and refuses a `-u` value on queries that do not declare it.

## Validation rules

`validate` is a pure text pass, no database connection is made. Per query it checks:

- every `{{...}}` placeholder is closed, has uppercase-only names, and no stray closers exist;
- single and double quoted strings are terminated, honouring backslash escapes;
- parentheses, square brackets and braces are balanced outside strings;
- clause keywords are present: `MATCH` or `CALL` as the source clause, an explicit `WITH` (a `STARTS WITH` filter does not count), and `RETURN`.

## JSON export shape

`export --json` emits one compact document, keys sorted:

```json
{"queries":[{"category":"...","cypher":"...","description":"...","name":"...","placeholders":["DOMAIN"]}],"tool":"bloodpath","version":"0.1.0"}
```

## Development

```bash
luac5.4 -p lib/*.lua tests/*.lua
lua5.4 tests/runtests.lua
```

The runner executes every `tests/*test.lua` file and exits non-zero if any fail: `jsontest`, `registrytest`, `rendertest`, `validatetest`, `clitest`, `exporttest`. CI runs the same syntax check and the runner.

## Scope

bloodpath is for authorised security testing and research. Only use it against systems you own or are explicitly permitted to assess.

## License

MIT, see [LICENSE](LICENSE).
