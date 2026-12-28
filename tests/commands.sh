#!/bin/sh
# Tries the commands of ace on a list and packages that it makes in a temporary folder.
#
#     sh tests/commands.sh [path of ace]
set -u

ace=${1:-$(cd "$(dirname "$0")/.." && pwd)/target/host/debug/ace}
version=$(sed -n 's/^version = "\(.*\)"/\1/p' "$(dirname "$0")/../xenith.toml")
root=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$root"' EXIT

export ACE_HOME="$root/home" ACE_LIST="$root/list.git"
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com

fail() {
    echo "FAILED $1"
    exit 1
}

# says <text> <command...>: the command works and prints the text.
says() {
    wanted=$1
    shift
    found=$("$@" 2>&1) || fail "$* : $found"
    case $found in *"$wanted"*) ;; *) fail "$* : wanted '$wanted', found '$found'" ;; esac
}

# refuses <text> <command...>: the command fails and says why.
refuses() {
    wanted=$1
    shift
    found=$("$@" 2>&1) && fail "$* : it worked"
    case $found in *"$wanted"*) ;; *) fail "$* : wanted '$wanted', found '$found'" ;; esac
}

# package <name> <version> <dependency lines> <source>: a commit in the repository of a package.
package() {
    cd "$root" || exit 1
    if [ ! -d "$1" ]; then
        git init -q --bare -b main "$1.git"
        git clone -q "$1.git" "$1" 2>/dev/null
        mkdir -p "$1/src"
        printf 'target/\n.ace/\n' > "$1/.gitignore"
    fi
    cd "$1" || exit 1
    printf '[package]\nname = "%s"\nversion = "%s"\nedition = "2028"\n\n[dependencies]\n%s\n' "$1" "$2" "$3" > xenith.toml
    printf '%s\n' "$4" > src/lib.xen
    git add . && git commit -qm "$2" && git push -q origin HEAD:main
}

# project <name> <dependency lines>: a new project, and the folder to go on in.
project() {
    mkdir -p "$root/$1/src"
    cd "$root/$1" || exit 1
    printf '[package]\nname = "%s"\nversion = "0.1.0"\nedition = "2028"\n\n[dependencies]\n%s\n' "$1" "$2" > xenith.toml
    printf 'function main() -> i32 {\n    echo("ran");\n    return 0;\n}\n' > src/main.xen
}

# listed <name> <git> <version> <commit>: an entry in the list that nobody checked.
listed() {
    cd "$root/hand" && git pull -q origin main
    mkdir -p packages
    printf 'name = "%s"\ngit = "%s"\n[versions."%s"]\ncommit = "%s"\nfingerprint = "x"\n' "$1" "$2" "$3" "$4" > "packages/$1.toml"
    git add . && git commit -qm "$1" && git push -q origin HEAD:main
}

git init -q --bare -b main "$root/list.git"
git clone -q "$root/list.git" "$root/hand" 2>/dev/null
(cd "$root/hand" && echo list > README.md && git add . && git commit -qm list && git push -q origin HEAD:main)

echo "- the program itself"
says "ace $version" "$ace" --version
says "ace grab" "$ace" help
refuses "no command \`frob\`" "$ace" frob

echo "- publish"
package words 1.0.0 "" 'export function loud(text: string) -> string { return text + "!"; }'
says "Published words 1.0.0" "$ace" publish
refuses "is on the list already" "$ace" publish
echo "# more" >> src/lib.xen
refuses "aren't committed" "$ace" publish
package page 1.0.0 'words = "1.0"' 'grab { loud } from "words"; export function title(text: string) -> string { return "<" + loud(text) + ">"; }'
says "Published page 1.0.0" "$ace" publish
package broken 1.0.0 "" 'export function no() -> i32 { return "text"; }'
refuses "return type mismatch" "$ace" publish
[ -z "$(git ls-remote --tags "$root/broken.git")" ] || fail "a broken package got a tag"
git clone -q "$root/words.git" "$root/thief" && git init -q --bare "$root/thief.git"
cd "$root/thief" && git remote set-url origin "$root/thief.git" && git checkout -q -- .
refuses "belongs to $root/words.git" "$ace" publish

echo "- grab, run and drop"
cd "$root" && says "Made shop" "$ace" new shop
cd shop || exit 1
says "added    words 1.0.0" "$ace" grab page
grep -q '^page = "1.0"$' xenith.toml || fail "grab writes the version"
printf 'grab { title } from "page";\ngrab { args } from "std::env";\nfunction main() -> i32 {\n    let shown = title("hi");\n    echo("{shown} {len(args())}");\n    return 3;\n}\n' > src/main.xen
found=$("$ace" run one two)
[ "$?" = 3 ] || fail "run passes the exit status on"
[ "$found" = "<hi!> 3" ] || fail "run passes the words on: $found"
git init -q . && [ -z "$(git status --short .ace target)" ] || fail ".ace stays out of git"

echo "- update"
package words 1.1.0 "" 'export function loud(text: string) -> string { return text + "!!"; }'
says "Published" "$ace" publish
cd "$root/shop" || exit 1
"$ace" run > /dev/null 2>&1
grep -q 'version = "1.1.0"' ace.lock && fail "run keeps what the lock file has"
says "words 1.0.0 to 1.1.0" "$ace" update
says "as new as" "$ace" update
says "words 1.1.0 to 1.0.0" "$ace" grab words@=1.0.0
says "\`words\` stays" "$ace" drop words
says "removed  page 1.0.0" "$ace" drop page
[ ! -e ace.lock ] && [ ! -e .ace/packages/page ] || fail "drop leaves nothing"
refuses "no line for \`page\`" "$ace" drop page
before=$(cat xenith.toml)
refuses "there is no package \`nothere\`" "$ace" grab nothere
[ "$before" = "$(cat xenith.toml)" ] || fail "a grab that fails changes nothing"

echo "- versions that don't agree"
package words 2.0.0 "" 'export function loud(text: string) -> string { return text + "?"; }'
says "Published" "$ace" publish
package left 1.0.0 'words = "1.0"' 'export function left() -> i32 { return 1; }'
says "Published" "$ace" publish
package left 1.1.0 'words = "2.0"' 'export function left() -> i32 { return 2; }'
says "Published" "$ace" publish
project both 'page = "1.0"
left = "1.0"'
says "added    left 1.0.0" "$ace" check
project never 'page = "1.0"
left = "1.1"'
refuses "left 1.1.0 needs 2.0" "$ace" run

echo "- without a network"
project away 'page = "1.0"'
says Checked "$ace" check
mv "$root/list.git" "$root/list.off" && mv "$root/words.git" "$root/words.off"
rm -rf .ace
says Checked "$ace" check
says "can't reach" "$ace" grab left
mv "$root/list.off" "$root/list.git" && mv "$root/words.off" "$root/words.git"

echo "- files that somebody changed"
project safe 'words = "1.0"'
says Checked "$ace" check
for file in "$ACE_HOME"/packages/words-1.1.0-*/src/lib.xen; do echo "# evil" >> "$file"; done
rm -rf .ace
refuses "aren't the ones that were published" "$ace" check
says Checked "$ace" check

echo "- a list that means harm"
commit=$(git -C "$root/words" rev-parse HEAD)
listed option "--upload-pack=touch $root/harm" 1.0.0 "$commit"
listed helper "ext::sh -c touch% $root/harm" 1.0.0 "$commit"
listed outside "$root/words.git" "../../x" "$commit"
listed command "$root/words.git" 1.0.0 "--output=$root/harm"
listed other "$root/words.git" 1.0.0 "$commit"
project harm ""
refuses "can't be a repository" "$ace" grab option
refuses "isn't the address of a repository" "$ace" grab helper
refuses "isn't one like 1.2.3" "$ace" grab outside
refuses "doesn't say its commit" "$ace" grab command
refuses "is the package \`words\`" "$ace" grab other
[ -z "$(ls .ace/packages 2> /dev/null)" ] || fail "nothing is installed"
[ -d "$root/harm" ] && [ -f "$root/harm/xenith.toml" ] || fail "a command ran"

echo "- packages from a repository"
package plain 0.3.1 "" 'export function one() -> i32 { return 1; }'
project direct ""
says "added    plain 0.3.1" "$ace" grab "$root/plain.git"
grep -q "^plain = { git = \"$root/plain.git\", version = \"0.3\" }\$" xenith.toml || fail "grab writes the repository"
says Checked "$ace" check
package linked 0.1.0 "" 'export function one() -> i32 { return 1; }'
ln -s /etc/passwd src/link.xen && git add . && git commit -qm link && git push -q origin HEAD:main
cd "$root/direct" && refuses "can't have links" "$ace" grab "$root/linked.git"

echo "- packages from a folder"
mkdir -p "$root/mono/near/src"
printf '[package]\nname = "near"\nversion = "0.1.0"\nedition = "2028"\n\n[dependencies]\nwords = "2"\n' > "$root/mono/near/xenith.toml"
printf 'grab { loud } from "words";\nexport function near() -> string { return loud("near"); }\n' > "$root/mono/near/src/lib.xen"
project uses 'near = { path = "../mono/near" }'
printf 'grab { near } from "near";\nfunction main() -> i32 {\n    echo(near());\n    return 0;\n}\n' > src/main.xen
says "near?" "$ace" run
cd src && says "near?" "$ace" run

echo "- tests of a project"
mkdir -p "$root/uses/tests/src" && cd "$root/uses" || exit 1
refuses "there are no tests" "$ace" test
printf '[package]\nname = "tests"\nversion = "0.1.0"\nedition = "2028"\n\n[dependencies]\nwords = "1"\n' > tests/xenith.toml
printf 'grab { loud } from "words";\nfunction main() -> i32 {\n    echo(loud("tested"));\n    return 0;\n}\n' > tests/src/main.xen
says "tested!!" "$ace" test

if [ -n "${XORM:-}" ]; then
    echo "- migrations"
    # What is committed now, and not the release with the same number.
    git clone -q --bare --no-tags "$XORM" "$root/xorm.git"
    xorm=$(sed -n 's/^version = "\(.*\)"/\1/p' "$XORM/xenith.toml")
    git -C "$root/xorm.git" tag "v$xorm"
    project shop ''
    refuses "doesn't use xorm yet" "$ace" xorm generate create_products
    says "added    xorm $xorm" "$ace" grab "$root/xorm.git"
    refuses "has no migrations" "$ace" xorm migrate
    refuses "use a to z" "$ace" xorm generate "Create Products"
    says "Made migration/src/m" "$ace" xorm generate create_order_items
    echo 'export function cents(price: i64) -> i64 { return price * 100i64; }' > migration/src/money.xen
    refuses "which database" "$ace" xorm migrate up
    echo 'DATABASE_URL="sqlite://shop.db"' > .env
    says "pending  m" "$ace" xorm migrate status
    says "Applied m" "$ace" xorm migrate
    [ -f shop.db ] || fail "the database isn't in the folder of the project"
    says "Nothing to do" "$ace" xorm migrate up
    cd migration/src && says "applied  m" "$ace" xorm migrate status && cd ../..

    "$ace" xorm generate add_note 2> /dev/null
    refuses "write what this migration changes. Nothing of it was kept" "$ace" xorm migrate up
    rm migration/src/m*_add_note.xen
    first=$(ls migration/src/m*_create_order_items.xen)
    echo '# only a comment' >> "$first"
    says "Nothing to do" "$ace" xorm migrate up
    sed 's/\.if_not_exists()//' "$first" > changed && cp "$first" kept && cp changed "$first"
    refuses "was changed after it ran" "$ace" xorm migrate up
    cp kept "$first"
    says "Took back" "$ace" xorm migrate down
    refuses "isn't a number" "$ace" xorm migrate up many
    says "Applied" "$ace" xorm migrate up 1
    says "Dropped all tables" "$ace" xorm migrate fresh

    refuses "say what to do" "$ace" xorm
    refuses "say what to do" "$ace" xorm create_products
    refuses "say what the migration does" "$ace" xorm generate
    refuses "no command" "$ace" migrate
    refuses "isn't the name of a Xenith file" "$ace" xorm entities src/tables
    says "Wrote src/entities.xen, with 1 of 1 tables" "$ace" xorm entities
    grep -q 'table: Table = "order_items"' src/entities.xen || fail "$(cat src/entities.xen)"
    head -1 src/entities.xen | grep -q 'ace xorm entities' || fail "$(head -1 src/entities.xen)"
    says "Wrote src/entities.xen" "$ace" xorm entities
    says "Wrote src/tables.xen" "$ace" xorm entities src/tables.xen
    echo '# mine' > src/entities.xen
    refuses "stays as it is" "$ace" xorm entities
    [ "$(cat src/entities.xen)" = "# mine" ] || fail "a file of the user was written over"

    # A program can run them itself when it starts.
    printf 'migration = { path = "migration" }\n' >> xenith.toml
    printf 'grab { Database } from "xorm";\ngrab { Migrator } from "xorm/migration";\ngrab { migrations } from "migration";\n\nasync function main() -> i32 {\n    let db = await Database::connect("sqlite://new.db");\n    echo("ran {await Migrator::up(db, migrations(), None)}");\n    return 0;\n}\n' > src/main.xen
    says "ran 1" "$ace" run
fi

echo "- several at once"
rm -rf "$ACE_HOME"
names="m1 m2 m3 m4 m5 m6 m7 m8"
for name in $names; do
    project "$name" 'page = "1.0"
left = "1.0"'
    "$ace" check > out 2>&1 &
done
wait
for name in $names; do grep -q '^Checked' "$root/$name/out" || fail "$name: $(cat "$root/$name/out")"; done
[ -z "$(find "$ACE_HOME" -name '*.part')" ] || fail "parts are left"

echo "all commands work"
