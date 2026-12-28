# csv-columns

Read the manual:
[tuatara-editor.github.io/tuatara-csv-columns](https://tuatara-editor.github.io/tuatara-csv-columns/).

The columns of every record of a CSV or TSV file, rearranged as awk's `print`
does. One of the Tuatara project's packages, not part of the editor.

`C-c r a` in a CSV buffer asks for the columns you want, such as
`$1,$3,$2"text"`, and rewrites the file to hold them. Columns are numbered as
the setting `*column-number-start*` says, from 1 by default. A record is
rearranged whole, line breaks inside its quoted fields kept. The manual says
what a column can be, how it is written and how large files are handled.

<picture>
  <source media="(prefers-color-scheme: light)" srcset="media/csv-columns-light.gif">
  <img alt="A bird count in a CSV file with its columns rearranged by an answer like $4,$5,$2,$1, then joined to text, each change undone in one step." src="media/csv-columns.gif">
</picture>

## What it needs

- Tuatara 0.90.75 or later.
- Nothing else.

## Installing it, step by step

1. **Trust the key that signs the package.** The package is signed, and Tuatara
   takes it only when the key is in your keyring. This is done once for all
   Tuatara-Editor packages. In a terminal, on the machine or in the container
   where Tuatara runs, fetch the key and look at it:

   ```sh
   curl -fsS https://github.com/YardQuit.gpg -o ~/yardquit.asc
   gpg --show-keys ~/yardquit.asc
   ```

   The fingerprint it shows must be this one, which gpg prints without the
   spaces:

   ```text
   9938 B239 826B 8623 8AF8 FCD8 174D 492D DF3F 6B9D
   ```

   If it is another, stop. If it is this one, import the key:

   ```sh
   gpg --import ~/yardquit.asc
   ```

   If Tuatara has already refused the package for want of the key, run
   `M-x package-update` after the import.
2. **Open your init file**: in Tuatara press `C-x C-f`, type
   `~/.config/tuatara/init.lisp` and press `RET`.
3. **Add this line** to it:

   ```lisp
   (load-package "csv-columns" :source "https://github.com/Tuatara-Editor/tuatara-csv-columns")
   ```

4. **Save** with `C-x C-s`, **quit** with `C-x C-c`, and **start Tuatara
   again**. Answer `y` when it asks whether to load csv-columns; it asks once.
5. **Check it**: open a CSV file and press `C-c r a`.

## On a machine without internet

Tuatara compiles the package itself, so only fetching it needs the internet.
On a machine with internet:

```sh
git clone https://github.com/Tuatara-Editor/tuatara-csv-columns
git -C tuatara-csv-columns verify-commit HEAD
```

The second command checks who signed the last commit. It needs the key from the
installing steps in the keyring of this machine too. Copy `~/yardquit.asc` along
with the directory, to check it on the other machine the same way.

Copy the directory to the other machine, for instance to
`~/tuatara-packages/tuatara-csv-columns`, and name it in the init file:

```lisp
(load-package "csv-columns" :source "~/tuatara-packages/tuatara-csv-columns")
```

Carrying over the compiled files as well, so the other machine skips the
compiling, is in Tuatara's manual, under Packages, "On a machine without
internet".

## Credits

- awk: columns rearranged as its `print` writes them.
- csvdt, by the same author: the same $* and $NF.

## Licence

GPL-3.0-or-later; see `LICENSE` at the top of this repository.

## Working on it

```sh
tools/test.sh
```

runs its tests against a Tuatara source tree: `../tuatara` beside this
repository, or `../../tuatara` beside the directory it is in, unless
`TUATARA_SOURCE` names another. How a package is laid out and which of
Tuatara's names it may use are in Tuatara's
[HACKING.org](https://github.com/Tuatara-Editor/tuatara/blob/main/HACKING.org);
bug reports, ideas and how changes are made in
[CONTRIBUTING.md](CONTRIBUTING.md). The manual's source is in `doc/manual/`;
`tools/manual-html.sh` in a Tuatara tree, given this repository's directory,
makes its pages.
