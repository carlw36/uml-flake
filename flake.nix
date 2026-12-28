{
  description = "uml: C++ class diagram generator (hpp2plantuml + PlantUML)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAllSystems (pkgs:
        let
          inherit (pkgs) lib;
          py = pkgs.python3Packages;

          # Header parser used by hpp2plantuml (not in nixpkgs, built from source)
          cppheaderparser = py.buildPythonPackage {
            pname = "robotpy-cppheaderparser";
            version = "5.1.2";
            pyproject = true;
            build-system = [ py.setuptools ];

            src = pkgs.fetchFromGitHub {
              owner = "robotpy";
              repo = "robotpy-cppheaderparser";
              rev = "5.1.2";
              hash = "sha256-bCJ2bHhlbfaiw2Cq8fX/qUQqvnico4AhLSWK3Pt27+4=";
            };

            # setup.py derives the version from git or an existing
            # version.py; the GitHub tarball has neither
            postPatch = ''
              echo "__version__ = '5.1.2'" > CppHeaderParser/version.py
            '';

            dependencies = [ py.ply ];
            doCheck = false;
            pythonImportsCheck = [ "CppHeaderParser" ];

            meta = with lib; {
              description = "Python C++ header file parser (RobotPy fork)";
              homepage = "https://github.com/robotpy/robotpy-cppheaderparser";
              license = licenses.bsd3;
            };
          };

          # C++ headers -> PlantUML (.puml)
          hpp2plantuml = py.buildPythonApplication {
            pname = "hpp2plantuml";
            version = "0.8.6";
            pyproject = true;
            build-system = [ py.setuptools ];

            # Resolve member types spelled through a typedef (e.g.
            # typedef std::shared_ptr<Sprite> SpritePtr) so aggregation
            # relationships to the aliased class are generated
            patches = [ ./patches/hpp2plantuml-typedefs.patch ];

            src = pkgs.fetchFromGitHub {
              owner = "thibaultmarin";
              repo = "hpp2plantuml";
              rev = "v0.8.6";
              hash = "sha256-8OmZfXPkRO8lgxTH6eedaiYLn0HGf+T7L+AxoA2amkQ=";
            };

            # setup.py declares argparse (stdlib in py3) and sphinx, which is
            # only used by an optional doc-build command; drop both so the
            # build needs no network and pulls no doc toolchain
            postPatch = ''
              substituteInPlace setup.py \
                --replace-fail "INSTALL_REQUIRES = ['argparse', 'robotpy-cppheaderparser', 'jinja2']" \
                                 "INSTALL_REQUIRES = ['robotpy-cppheaderparser', 'jinja2']" \
                --replace-fail "INSTALL_REQUIRES += ['sphinx', ]" "" \
                --replace-fail "SETUP_REQUIRES = ['sphinx', 'numpydoc']" "SETUP_REQUIRES = []"
            '';

            dependencies = [ cppheaderparser py.jinja2 ];
            pythonImportsCheck = [ "hpp2plantuml" ];

            meta = with lib; {
              description = "Convert C++ header files to PlantUML";
              homepage = "https://github.com/thibaultmarin/hpp2plantuml";
              license = licenses.mit;
            };
          };

          # uml <project-dir> [output-dir]: .puml + .png of the class diagram
          uml = pkgs.writeShellApplication {
            name = "uml";
            runtimeInputs = [ pkgs.plantuml pkgs.graphviz hpp2plantuml ];
            text = ''
              if [ $# -lt 1 ] || [ $# -gt 2 ]; then
                echo "usage: uml <project-dir> [output-dir]" >&2
                exit 1
              fi

              proj=$(realpath "$1")
              outdir=$(realpath -m "''${2:-$PWD}")
              base=$(basename "$proj")
              puml="$outdir/$base.uml.puml"

              if [ ! -d "$proj" ]; then
                echo "error: $proj is not a directory" >&2
                exit 1
              fi

              # Prefer an include/ directory; otherwise scan the tree
              if [ -d "$proj/include" ]; then
                mapfile -t hdrs < <(find "$proj/include" -type f \
                  \( -name '*.h' -o -name '*.hpp' -o -name '*.hh' \) | sort)
              else
                mapfile -t hdrs < <(find "$proj" \
                  \( -type d \( -name build -o -name .git -o -name _build -o -name node_modules -o -name _exempelfiler -o -name examples -o -name third_party -o -name vendor \) -prune \) -o \
                  -type f \( -name '*.h' -o -name '*.hpp' -o -name '*.hh' \) -print | sort)
              fi

              # Class definitions often live in .cpp files as well
              mapfile -t srcs < <(find "$proj" \
                \( -type d \( -name build -o -name .git -o -name _build -o -name node_modules -o -name _exempelfiler -o -name examples -o -name third_party -o -name vendor \) -prune \) -o \
                -type f \( -name '*.cpp' -o -name '*.cc' -o -name '*.cxx' \) -print | sort)

              files=("''${hdrs[@]}" "''${srcs[@]}")

              if [ "''${#files[@]}" -eq 0 ]; then
                echo "error: no C++ sources found in $proj" >&2
                exit 1
              fi

              echo "inputs:"
              printf '  %s\n' "''${files[@]}"

              args=()
              for h in "''${files[@]}"; do args+=( -i "$h" ); done

              mkdir -p "$outdir"
              hpp2plantuml "''${args[@]}" -d -o "$puml"

              # Append a legend so the glyphs can be interpreted without
              # prior PlantUML knowledge; splice it in before @enduml
              leg=$(mktemp)
              cat > "$leg" <<'LEGEND'
legend right
|= Marker |= Meaning |
| <color:green>●</color> | public |
| <color:red>▢</color> | private |
| <color:orange>◆</color> | protected |
| **C** | concrete class |
| **A** | abstract class (has pure virtual methods) |
| /italic/ | pure virtual method |
| {query} | const member function |
| ◇── | aggregation (left class holds right class via members; number = how many) |
| ──▷ | inheritance (hollow triangle points at the base class) |
| box | C++ namespace; classes drawn outside it are in the global namespace |
end legend
LEGEND
              head -n -1 "$puml" > "$puml.new"
              cat "$leg" >> "$puml.new"
              echo "@enduml" >> "$puml.new"
              rm -f "$leg"
              mv "$puml.new" "$puml"

              # Graphviz gives the better layout; fall back to PlantUML's
              # built-in Smetana engine when dot is not on the PATH
              if command -v dot >/dev/null 2>&1; then
                plantuml -tpng "$puml"
              else
                puml_sm="$outdir/$base.uml.smetana.puml"
                sed '/@startuml/a !pragma layout smetana' "$puml" > "$puml_sm"
                plantuml -tpng "$puml_sm"
                puml="$puml_sm"
              fi

              echo "wrote:"
              echo "  $puml"
              echo "  ''${puml%.puml}.png"
            '';
          };
        in
        {
          default = uml;
          uml = uml;
          hpp2plantuml = hpp2plantuml;
        });

      apps = nixpkgs.lib.genAttrs systems (system: {
        default = {
          type = "app";
          program = "${self.packages.${system}.uml}/bin/uml";
        };
      });
    };
}
