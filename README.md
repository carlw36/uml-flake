# uml-flake

Nix package that generates a UML class diagram from a C++ project directory:
C++ headers are parsed into PlantUML syntax, then rendered to PNG.

Built from: [hpp2plantuml](https://github.com/thibaultmarin/hpp2plantuml) 0.8.6
(MIT), [robotpy-cppheaderparser](https://github.com/robotpy/robotpy-cppheaderparser)
5.1.2 (BSD-3), and PlantUML plus Graphviz from nixpkgs. Nix is the only
prerequisite; nothing is installed globally.

## Usage

This repository is private, so Nix must fetch it through git rather than the
plain `github:` tarball form. The `git+https://` URL below uses whatever
credentials your git already has (for example the `gh auth git-credential`
helper installed by the GitHub CLI, or a credential store).

```bash
# diagram into the current directory
nix run 'git+https://github.com/carlw36/uml-flake#uml' -- /path/to/project

# optional second argument sets the output directory
nix run 'git+https://github.com/carlw36/uml-flake#uml' -- /path/to/project /path/to/output
```

Outputs are `<project>.uml.puml` (PlantUML source) and `<project>.uml.png`.

With an SSH key registered on GitHub, the SSH form works too:

```bash
nix run 'git+ssh://git@github.com/carlw36/uml-flake#uml' -- /path/to/project
```

To get a short `uml <directory>` command instead:

```bash
nix profile install 'git+https://github.com/carlw36/uml-flake#uml'
uml /path/to/project
```

## How the directory is scanned

1. If the project has an `include/` directory, only the `*.h`, `*.hpp`, `*.hh`
   files inside it are parsed.
2. Otherwise the whole tree is scanned, pruning directories named `build`,
   `_build`, `.git`, and `node_modules`.

## Layout engines

Graphviz is used for the diagram layout. When `dot` is not on the PATH, the
package falls back to PlantUML's built-in Smetana engine and additionally
writes `<project>.uml.smetana.puml` carrying the required pragma.

## Known limitation: unresolved typedefs

hpp2plantuml resolves relationships only by type name spelled in the header.
A class held through a typedef is not linked, e.g.

```cpp
typedef std::shared_ptr<Sprite> SpritePtr;
std::vector<SpritePtr> sprites;   // no Engine -> Sprite line is generated
```

Fix it once in the generated `.puml` by adding the relation by hand:

```
Engine o-- Sprite : sprites, added, removed
```

and re-render with `plantuml -tpng <file>.puml`.

## Reproducibility

All sources are fetched from GitHub tags with pinned SHA-256 hashes; the build
needs no network beyond the initial Nix fetch. `flake.lock` pins the nixpkgs
revision. To update PlantUML and the Python stack:

```bash
nix flake update
```

The two pinned GitHub hashes in `flake.nix` are stable and stay as they are.

## Development

```bash
nix build                              # produces ./result/bin/uml
./result/bin/uml /path/to/project      # test locally
```
