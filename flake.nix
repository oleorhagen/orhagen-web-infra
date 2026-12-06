{
  description = "Tools for managing the orhagen-web homelab (Talos, Kubernetes, Flux)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      # The laptop can't reach 10.10.10.0/24, so the Talos and Kubernetes APIs
      # are forwarded through pm1. Safe to run repeatedly.
      talos-tunnel = pkgs.writeShellScriptBin "talos-tunnel" ''
        if ${pkgs.procps}/bin/pgrep -f 'ssh .*-L 50000:10.10.10.7:50000' >/dev/null; then
          echo "tunnel already running"
        else
          ssh -f -N -o ExitOnForwardFailure=yes \
            -L 50000:10.10.10.7:50000 \
            -L 6443:10.10.10.7:6443 \
            root@100.115.148.42 && echo "tunnel up"
        fi
      '';
    in
    {
      devShells.${system}.default = pkgs.mkShell {
        # terraform comes from the system install (it's unfree in nixpkgs).
        packages = with pkgs; [
          talosctl # keep in step with talos_version in talos.tf
          kubectl
          fluxcd
          k9s
          sops
          age
          jq
          talos-tunnel
        ];

        shellHook = ''
          export TALOSCONFIG="$HOME/.talos/config"
          export KUBECONFIG="$HOME/.kube/talos.yaml"
          echo "homelab shell: talosctl $(talosctl version --client --short 2>/dev/null | tail -1), run 'talos-tunnel' if the APIs don't answer"
        '';
      };
    };
}
