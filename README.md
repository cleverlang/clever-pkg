# clever-pkg

The CleverLang package manager, written in CleverLang. It has no Node or Python dependency and
needs no compiler to install.

```sh
curl -fsSL https://pkg.cleverlang.org/install-pkg.sh | sh
```

The installer puts `clever-pkg` in `~/.clever/bin`. Programs you install with it go into
`~/.clever/pkgs/bin`, and both directories go on PATH through `~/.clever/env`.

```sh
clever-pkg search json
clever-pkg add json                 # pin hash + verified caps in clever.toml; store it
clever-pkg fetch                    # every pinned dependency into ~/.clever/store
clever-pkg install install          # build a package's programs into ~/.clever/pkgs/bin (needs clever)
clever-pkg list | uninstall NAME
clever-pkg login | publish [--dry-run] | yank NAME@VER | info NAME | trust | owner
```

Every download is checked twice: against the registry's sha256 of the tarball, and against
the content hash cleverlang's store uses. HTTPS goes through [web](https://pkg.cleverlang.org/pkg/web)
and [https](https://pkg.cleverlang.org/pkg/https): TLS 1.3 with X25519MLKEM768.

The program runs in the kernel sandbox (Seatbelt on macOS; Landlock and seccomp on Linux, which
needs Linux 5.13 or later). It can open files only below one directory and connections only to
ports 443 and 8787, and it cannot start processes. `bin/clever-pkg` is a short `sh` launcher
that picks that directory and does the steps that need a process: building programs for
`install`, and fetching a GitHub Actions OIDC token for `publish`.

Releases: `tools/pack.sh OUT` builds darwin-arm64, linux-x86_64 and linux-arm64 archives,
their `.sha256` files and `install-pkg.sh`.

## License

clever-pkg is licensed under the [Apache License 2.0 with LLVM Exceptions](LICENSE) (`Apache-2.0 WITH LLVM-exception`), like the rest of CleverLang. It covers every version of this repository, including commits made before the license file was added. See [NOTICE](NOTICE).
