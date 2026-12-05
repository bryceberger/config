{
  pkgs,
  lib,
  inputs,
  system,
  ...
}: let
  make-cmd = cmd: args: let
    args' = builtins.concatLists (
      lib.attrsets.mapAttrsToList
      (name: value:
        if builtins.isBool value
        then ["--${lib.optionalString value "no-"}${name}"]
        else ["--${name}" (toString value)])
      args
    );
  in
    lib.strings.concatStringsSep " " ([cmd] ++ args');

  llama-swap-cmd = model: args:
    make-cmd (lib.getExe' pkgs.llama-cpp-rocm "llama-server") (args
      // {
        inherit model;
        port = "\${PORT}";
      });

  fetchModel = repo: file: args: (fetchModelFiles repo [file] args)."${file}";
  fetchModelFiles = repo: files: args: let
    model = inputs.nix-hug.lib.${system}.fetchModel ({
        repoId = repo;
        filters.files = files;
      }
      // args);
  in
    lib.genAttrs files (file: "${model}/${file}");

  qwen38 = fetchModel "unsloth/Qwen3.8-27B-GGUF" "Qwen3.8-27B-UD-Q4_K_M.gguf" {
    rev = "4ca720788d1e01f1bff70c033e0d0028fd02e502";
    fileTreeHash = "sha256-N7PVnYrXCvB05t4xsTZZF6CdSCitgJZa3QQNMDCqrcc=";
    gitRepoHash = "sha256-eY/zo6QuryVdt2S58qmtehKna92ogQvklTLr6ALXpXA=";
  };

  qwen38-flash-next = let
    f = lib.strings.fixedWidthNumber 5;
    ns = lib.range 1 33;
    files = map (n: "Qwen3.8-Flash-Next-Avalon-IQ3KS-${f n}-of-${f 33}.gguf") ns;
    extra-files = [
      "MTP/mtp-Qwen3.8-Flash-Next-shared-IQ3K-IQ4NL-FR65k.gguf"
    ];
  in
    fetchModelFiles "freriadoc/Qwen3.8-Flash-Next-Avalon-GGUF" (files ++ extra-files) {
      rev = "372fe3a4e572c5ba75a90e579de0695633d083a8";
      fileTreeHash = "sha256:0j7qv1c0r72x5ssvnsp0vfx5xjswgk0xbc888brsf6zilakn5n0v";
      gitRepoHash = "sha256:1r66fhqrdjd52zmn3ajksjkc1lpkx7fh8iya5hj99ids2s52ciiy";
    };

  qwen4 =
    fetchModelFiles "unsloth/Qwen4-35B-A3B-GGUF" [
      "mmproj-BF16.gguf"
      "MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf"
      "UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf"
      "UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00002-of-00002.gguf"
    ] {
      rev = "93903a4ac761af2b3f55e5f42e42a5264031f542";
      fileTreeHash = "sha256-Zuh+jse0Va9jQHNPCA9cug3l6mPiagLCnUUrH1pwj6g=";
      gitRepoHash = "sha256-r8fpUYHh8Yc9iQCrjp0luHZL7ZmqG1Qe3Zz+xQ44Cf0=";
    };
in {
  systemd.services.llama-swap = let
    port = 9292;
    settings.globalTTL = 600;
    settings.store.path = "/var/lib/llama-swap/store.sqlite";

    settings.models."qwen3.8:27b-q4" = let
      context = 128000;
      alias = "qwen3.8:27b";
    in {
      cmd = llama-swap-cmd qwen38 {
        alias = alias;
        ctx-size = context;

        temp = 1.0;
        top-p = 0.95;
        top-k = 20;
        min-p = 0.00;

        cache-type-k = "q4_0";
        cache-type-v = "q4_0";

        spec-type = "draft-mtp";
        spec-draft-n-max = 2;
        parallel = 1;
        flash-attn = "on";

        reasoning = "on";
        reasoning-format = "deepseek";
        reasoning-preserve = true;
      };
      aliases = [alias];
      capabilities = {
        "in" = ["text"];
        out = ["text"];
        tools = true;
        context = context;
      };
    };

    settings.models."qwen3.8:flash-next-iq3_ks" = let
      context = 64000;
      alias = "qwen3.8:flash-next-iq3_ks";
    in {
      cmd = make-cmd (lib.getExe' pkgs.avalon "llama-server") {
      # cmd = make-cmd (lib.getExe' pkgs.llama-cpp-rocm "llama-server") {
        model = qwen38-flash-next."Qwen3.8-Flash-Next-Avalon-IQ3KS-00001-of-00033.gguf";
        port = "\${PORT}";
        alias = alias;
        ctx-size = context;

        # batch-size = 32768;
        # ubatch-size = 32768;
        flash-attn = "on";

        cache-type-k = "q8_0";
        cache-type-v = "q8_0";
        parallel = 1;

        spec-draft-model = qwen38-flash-next."MTP/mtp-Qwen3.8-Flash-Next-shared-IQ3K-IQ4NL-FR65k.gguf";
        spec-type = "ngram-simple,draft-mtp";
      };
      aliases = [alias];
      capabilities = {
        "in" = ["text"];
        out = ["text"];
        tools = true;
        context = context;
      };
    };

    settings.models."qwen4:35b-a3b" = let
      context = 262144;
      alias = "qwen4:35b-a3b";
    in {
      cmd = llama-swap-cmd qwen4."UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf" {
        alias = alias;
        ctx-size = context;

        # override-tensor = "per_layer_token_embd=CPU";
        # load-mode = "mmap";
        # lazy-mode = "on";

        cache-type-k = "q4_0";
        cache-type-v = "q4_0";

        spec-type = "draft-mtp";
        spec-draft-n-max = 2;
        spec-draft-model = qwen4."MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf";

        parallel = 1;
        flash-attn = "on";
      };
      aliases = [alias];
      capabilities = {
        "in" = ["text"];
        out = ["text"];
        tools = true;
        context = context;
      };
    };

    configFile = (pkgs.formats.yaml {}).generate "config.yaml" settings;
  in {
    description = "Model swapping for LLaMA C++ Server (or any local OpenAPI compatible server)";
    after = ["network.target"];
    wantedBy = ["multi-user.target"];

    environment = {
      XDG_CACHE_HOME = "/var/cache/llama-swap";
      HSA_OVERRIDE_GFX_VERSION = "11.0.0";
      ROCR_VISIBLE_DEVICES = "GPU-b797b89d131e1f77";
    };

    path = [
      pkgs.rocmPackages.rocm-smi
    ];

    serviceConfig = {
      Type = "exec";
      ExecStart = make-cmd (lib.getExe pkgs.llama-swap) {
        listen = "0.0.0.0:${toString port}";
        config = configFile;
      };
      Restart = "on-failure";
      RestartSec = 3;

      CacheDirectory = "llama-swap";
      StateDirectory = "llama-swap";

      # for GPU acceleration
      PrivateDevices = false;

      DynamicUser = true;
      NoNewPrivileges = true;
      PrivateTmp = true;
    };
  };

  networking.firewall.allowedTCPPorts = [9292];
  networking.firewall.extraCommands = ''
    iptables -A INPUT -p tcp --dport 9292 --source 192.168.1.0/24 -j ACCEPT
  '';
}
