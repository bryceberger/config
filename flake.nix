{
  inputs = {
    # nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.zst";
    nixpkgs.url = "github:nixos/nixpkgs";
    flake-utils.url = "github:numtide/flake-utils";

    iets.url = "github:numtide/iets";
    iets.inputs.nixpkgs.follows = "nixpkgs";

    rust-overlay.url = "github:oxalica/rust-overlay";
    rust-overlay.inputs.nixpkgs.follows = "nixpkgs";

    nur.url = "github:nix-community/NUR";
    nur.inputs.nixpkgs.follows = "nixpkgs";

    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    # look into un-colocating jj repos when merged:
    # https://github.com/helix-editor/helix/pull/12022
    helix.url = "github:helix-editor/helix";
    helix.inputs.nixpkgs.follows = "nixpkgs";
    helix.inputs.rust-overlay.follows = "rust-overlay";

    jj.url = "github:bryceberger/jj/bryce/available-width";
    jj.inputs.nixpkgs.follows = "nixpkgs";
    jj.inputs.flake-utils.follows = "flake-utils";
    jj.inputs.rust-overlay.follows = "rust-overlay";

    nix-hug.url = "github:eordano/nix-hug";
    nix-hug.inputs.nixpkgs.follows = "nixpkgs";

    avalon.url = "github:freriadoc/Avalon";
    avalon.inputs.nixpkgs.follows = "nixpkgs";

    maple-font.url = "github:bryceberger/maple-font/main";
    maple-font.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = {
    nixpkgs,
    home-manager,
    ...
  } @ inputs: let
    system = "x86_64-linux";

    overlays.default = [
      # The local overlay must run after the helix one so that its `helix`
      # override (see overlays.nix) is not clobbered.
      inputs.helix.overlays.default
      (import ./overlays.nix)
      inputs.jj.overlays.default
      inputs.nur.overlays.default
      (_: _: {
        iets = inputs.iets.packages.${system}.default;
        maple-font = inputs.maple-font.packages.${system}.default;
      })
    ];

    overlays.janus = [
      (final: prev: {
        avalon = prev.llama-cpp.overrideAttrs (old: {
          src = inputs.avalon;
          rocmSupport = true;
          rocmGpuTarges = ["gfx1100"];
          doCheck = false;
          npmRoot = "tools/ui";
          npmDepsHash = "sha256-XLtEZsSFdk+2SyfXzBp8HQ2e27PQPpDCn1YjePU1/9w=";
        });
        rocmPackages = prev.rocmPackages.overrideScope (fs: ps: {
          clr = ps.clr.override {
            localGpuTargets = ["gfx1100"];
          };
        });
      })
    ];

    make-pkgs = hostname:
      import nixpkgs {
        inherit system;
        overlays =
          overlays.default
          ++ (
            if hostname != null
            then overlays.${hostname} or []
            else []
          );
        config.allowUnfree = true;
        config.rocmSupport = true;
      };

    registry = {
      # useful to do `nix shell np#hello` and get it from the *local* nixpkgs,
      # instead of downloading the same commit again
      nix.registry.np.flake = nixpkgs;
      nixpkgs.config.allowUnfree = true;
      home.packages = [
        home-manager.packages.${system}.default
      ];
    };
    nixosConfigurations = let
      make_system = hostname: let
        pkgs = make-pkgs hostname;
      in
        nixpkgs.lib.nixosSystem {
          inherit system pkgs;
          specialArgs = {inherit hostname inputs system;};
          modules = [
            ./system/common.nix
            ./system/${hostname}.nix
            ({pkgs, ...}: {
              nix = {
                package = pkgs.nix;
                settings.use-xdg-base-directories = true;
              };
            })
          ];
        };
      make = names:
        builtins.listToAttrs (map (name: {
            inherit name;
            value = make_system name;
          })
          names);
    in
      make ["luna" "janus" "encaladus"];

    homeConfigurations = let
      make_home = args: let
        pkgs = make-pkgs args.hostname;
      in
        home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          extraSpecialArgs = args // {inherit inputs system;};
          modules = [
            ./home/${args.hostname}.nix
            registry
          ];
        };
      make = defaults: names:
        builtins.listToAttrs (map (n: let
            args.name = n.name or defaults.name;
            args.hostname = n.hostname or n;
            args.username = n.username or defaults.username;
            args.email = n.email or defaults.email;
            args.ssh-key = n.ssh-key or defaults.ssh-key;
          in {
            name = n.home-name or "${args.username}@${args.hostname}";
            value = make_home args;
          })
          names);
    in
      make {
        name = "Bryce Berger";
        username = "bryce";
        email = "bryce.z.berger@gmail.com";
        ssh-key = "~/.ssh/id_ed25519.pub";
      } [
        "luna"
        "janus"
        "encaladus"
        {
          hostname = "mimas";
          username = "bryce.berger.local";
          home-name = "bryce.berger.local";
        }
      ];

    both = user: host:
      (make-pkgs host).linkFarm "both" {
        system = nixosConfigurations.${host}.config.system.build.toplevel;
        home = homeConfigurations."${user}@${host}".config.home.activationPackage;
      };
  in {
    inherit nixosConfigurations homeConfigurations;
    pkgs = make-pkgs null;
    packages.${system}.home-manager = home-manager.packages.${system}.default;
    devShells.${system}.default = (make-pkgs null).mkShellNoCC {
      packages = with (make-pkgs null); [
        dix
        just
        rom
        nodejs
        prefetch-npm-deps
      ];
    };

    luna = both "bryce" "luna";
    janus = both "bryce" "janus";
    encaladus = both "bryce" "encaladus";
  };
}
