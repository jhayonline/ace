# ace

The package manager for [Xenith](https://github.com/jhayonline/xenith), written in Xenith.

```sh
brew install jhayonline/xenith/ace
```

The whole name matters: Homebrew has another program called `ace`.

```sh
ace new shop
cd shop
ace grab toml
ace run
```

| Command | What it does |
|---|---|
| `ace new <name>` | Start a project |
| `ace grab <package>` | Add a package: `orm`, `orm@1.2` or `github.com/ama/orm` |
| `ace drop <package>` | Remove a package |
| `ace update [package]` | Get newer versions that still fit |
| `ace run [words]` | Get what is missing, then run the project |
| `ace build`, `ace check` | The same, then build or only check it |
| `ace test` | Run the project in `tests` |
| `ace publish` | Put this package on the list |

These are for projects that use [xorm](https://github.com/jhayonline/xorm):

| Command | What it does |
|---|---|
| `ace xorm generate create_products` | Start a migration |
| `ace xorm migrate` | Run the migrations that haven't run yet |
| `ace xorm migrate down`, `status`, `fresh` | Take the last one back, list them, or start again |
| `ace xorm entities` | Write a struct for each table of a database |

## Packages in a project

`ace grab` adds a line to `xenith.toml` and changes nothing else in it:

```toml
[dependencies]
toml = "0.1"
web = { git = "https://github.com/ama/web", version = "1.2" }
near = { path = "../near" }
```

| Version | Takes |
|---|---|
| `"1.2"` | 1.2.0 and anything newer before 2.0 |
| `"0.3"` | 0.3.0 and anything newer before 0.4 |
| `"=1.2.3"` | Only 1.2.3 |

A project has one version of each package, the newest that fits everyone who needs it. If
there is none, ace says who wants what.

`ace.lock` has the exact versions. Keep it in git, so that everyone gets the same ones. They
only change with `ace grab`, `ace drop`, `ace update`, or when `xenith.toml` asks for others.

## What keeps it safe

- Every package has a fingerprint, a SHA-256 of its files. If a single byte is different from
  what was published, ace stops.
- Getting a package never runs any of its code.
- What was fetched once stays in `~/.ace`, so a project also builds without a network.

## Publishing a package

A package is a public GitHub repository with `xenith.toml` at the top and `src/lib.xen`, which
has what others can grab. Commit everything, then:

```sh
ace publish
```

This checks the code, runs the tests, makes the tag `v1.0.0` for version 1.0.0, and adds it to
[the list](https://github.com/jhayonline/packages). Without the right to change the list, ace
shows what to put in a pull request. A name belongs to the repository that had it first, and a
version that is out can't change.

## Settings

| Variable | What it is |
|---|---|
| `ACE_HOME` | The folder for what ace fetched, instead of `~/.ace` |
| `ACE_LIST` | Another list of packages, for example one for a company |
| `ACE_XENITH` | The compiler, instead of `xenith` |

## Working on ace

ace needs git and Xenith 0.8.12 or newer.

```sh
./bootstrap.sh            # builds ace without an ace
ace test                  # the versions, the manifest and the resolver
sh tests/commands.sh      # all commands, on a list of its own
XORM=../xorm sh tests/commands.sh   # with `ace xorm`, on a copy of xorm
```
