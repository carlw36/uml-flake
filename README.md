# uml-flake

`uml <project-dir>` generates a UML class diagram (`.puml` + `.png`) from a
C++ project. Nix handles all dependencies; nothing else to install.

## Get started

```bash
# install (once; pins the current commit — it does NOT auto-update)
nix profile add 'git+https://github.com/carlw36/uml-flake#uml'

# generate a diagram into the current directory
uml /path/to/project

# generate into a chosen output directory
uml /path/to/project /path/to/output

# run without installing (always uses the current commit)
nix run 'git+https://github.com/carlw36/uml-flake#uml' -- /path/to/project

# bring an installed copy up to date (it otherwise stays on its install commit)
nix profile upgrade uml

# show the commit the installed copy is locked to
nix profile list

# uninstall
nix profile remove uml
```

Outputs: `<project>.uml.puml` (PlantUML source) and `<project>.uml.png`.
Every diagram embeds a legend explaining the symbols.

The repository is private: Nix fetches it through git, so your git needs
credentials for GitHub (the `gh auth git-credential` helper installed by the
GitHub CLI, a credential store, or an SSH key).

## What gets parsed

- Headers: from `include/` if it exists, otherwise from the whole tree.
- Sources: all `.cpp/.cc/.cxx` files, because classes are often defined in
  source files rather than headers.
- Pruned directories: `build`, `_build`, `.git`, `node_modules`,
  `_exempelfiler`, `examples`, `third_party`, `vendor`.
- Free functions such as `main()` have no class and do not appear in a class
  diagram; the classes defined in their file do.

The generated diagram mirrors C++ namespaces: a box is drawn around classes
declared inside one, and classes at global scope appear outside every box.

## Toolchain and patches

Built from [hpp2plantuml](https://github.com/thibaultmarin/hpp2plantuml) 0.8.6
(MIT), [robotpy-cppheaderparser](https://github.com/robotpy/robotpy-cppheaderparser)
5.1.2 (BSD-3), plus PlantUML and Graphviz from nixpkgs. Layout uses Graphviz;
without it the package falls back to PlantUML's built-in Smetana engine.

Two fixes are applied to hpp2plantuml (`patches/hpp2plantuml-typedefs.patch`):

1. **Typedef aliases.** Upstream links members to classes only by the type
   name spelled in the header, so `typedef std::shared_ptr<Sprite> SpritePtr;`
   followed by `std::vector<SpritePtr> sprites;` yields no `Engine -> Sprite`
   relation. The parser now collects typedefs and retries unresolved member
   types with each alias replaced by its underlying type; pointer aliases
   (`shared_ptr`, `unique_ptr`, `weak_ptr`, raw pointers) produce an
   aggregation counted like any other member.
2. **Cross-namespace lookup.** A class at global scope inheriting from a
   class inside a namespace (`class PacMan : public Sprite` against
   `demo::Sprite`) previously lost the edge; `find_parent` now falls back to
   a unique base-name match across namespaces.

## Reproducibility

Sources are fetched from GitHub tags with pinned SHA-256 hashes. `flake.lock`
pins the nixpkgs revision. To update PlantUML and the Python stack:

```bash
nix flake update
```

The pinned GitHub hashes in `flake.nix` are stable and need no change.

## Development

```bash
nix build                              # produces ./result/bin/uml
./result/bin/uml /path/to/project      # test locally
```
